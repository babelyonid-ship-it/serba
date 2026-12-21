# frozen_string_literal: true

module MergeRequests
  # Publishes MergeRequests::AfterCreateCloudEvent for a newly-created merge request from
  # the create-time mergeability check: that check is what syncs code-owner approval
  # rules against the built diff, and consumers need both.
  class AfterCreateEventPublisher
    # Only bounds the leak when the mergeability check never runs at all. Generous on
    # purpose: if the check chain backs up, firing late beats never firing.
    TTL = 1.hour

    # Stored when the creating request had no IP. Also the value stored before the IP was.
    NO_CLIENT_IP = '1'

    def initialize(merge_request)
      @merge_request = merge_request
    end

    # Call before the mergeability check is scheduled: the check can reach
    # #publish_deferred within a few hundred milliseconds, well before the rest of the
    # after-create work finishes, and would otherwise find nothing to publish.
    def defer_to_mergeability_check(client_ip: nil)
      Gitlab::Redis::SharedState.with do |redis|
        redis.set(redis_key, client_ip.presence || NO_CLIENT_IP, ex: TTL.to_i, nx: true)
      end
    end

    def publish_deferred
      # The flag is set moments before `prepared_at`, so anything older than the TTL
      # cannot hold one. Nil means the check beat the rest of the create.
      return if merge_request.prepared_at&.before?(TTL.ago)

      stored = consume
      return unless stored

      with_ip_address_state(stored == NO_CLIENT_IP ? nil : stored) do
        Gitlab::EventStore.publish(
          AfterCreateCloudEvent.build(merge_request: merge_request, current_user: merge_request.author)
        )
      end
    end

    private

    attr_reader :merge_request

    def consume
      Gitlab::Redis::SharedState.with do |redis|
        Gitlab::Redis::Compat.getdel(redis, redis_key)
      end
    end

    # @note The check can run in another user's request, whose IP must not reach the subscribers.
    def with_ip_address_state(client_ip)
      previous_ip = Gitlab::IpAddressState.current
      Gitlab::IpAddressState.set_address(client_ip)

      yield
    ensure
      Gitlab::IpAddressState.set_address(previous_ip)
    end

    def redis_key
      "merge_requests:pending_after_create_publish:#{merge_request.id}"
    end
  end
end

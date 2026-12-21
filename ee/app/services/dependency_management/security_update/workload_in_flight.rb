# frozen_string_literal: true

module DependencyManagement
  module SecurityUpdate
    # One workload per branch at a time, so two scheduler runs seconds apart cannot both start one
    # before its merge request opens. Each project also keeps a set of its claimed branches, so the
    # scheduler can count workloads still in flight against the open merge request limit. A branch whose
    # workload failed backs off, so later runs do not start the same workload again at once.
    module WorkloadInFlight
      KEY_PREFIX = 'dependency_management:workload_in_flight'
      BACK_OFF_KEY_PREFIX = 'dependency_management:workload_back_off'
      # Above a workload job's default one-hour timeout plus the time it can wait for a runner.
      PERIOD = 3.hours
      BACK_OFF_PERIOD = RefreshCooldown::PERIOD

      # @param project [Project]
      # @param source_ref [String] the branch the workload writes to
      # @return [Boolean] true, claiming the branch, when no workload holds it
      #
      # @note False when Redis is unreachable: without the claim, every run could start another workload.
      def self.claim(project, source_ref)
        ::Gitlab::Redis::SharedState.with do |redis|
          next false unless redis.set(key_for(project, source_ref), 1, ex: PERIOD.to_i, nx: true)

          redis.zadd(set_key_for(project), PERIOD.from_now.to_i, source_ref)
          redis.expire(set_key_for(project), PERIOD.to_i)
          true
        end
      rescue ::Redis::BaseError, ::RedisClient::Error => e
        ::Gitlab::ErrorTracking.track_exception(e, project_id: project.id)

        false
      end

      # @param project [Project]
      # @param source_ref [String]
      # @return [void]
      def self.release(project, source_ref)
        ::Gitlab::Redis::SharedState.with do |redis|
          redis.del(key_for(project, source_ref))
          redis.zrem(set_key_for(project), source_ref)
        end

        nil
      rescue ::Redis::BaseError, ::RedisClient::Error => e
        ::Gitlab::ErrorTracking.track_exception(e, project_id: project.id)

        nil
      end

      def self.back_off(project, source_ref)
        ::Gitlab::Redis::SharedState.with do |redis|
          redis.set(back_off_key_for(project, source_ref), 1, ex: BACK_OFF_PERIOD.to_i)
        end

        nil
      rescue ::Redis::BaseError, ::RedisClient::Error => e
        ::Gitlab::ErrorTracking.track_exception(e, project_id: project.id)

        nil
      end

      # @note False when Redis is unreachable, which is safe because no claim can be taken then either.
      def self.backed_off?(project, source_ref)
        ::Gitlab::Redis::SharedState.with { |redis| redis.exists(back_off_key_for(project, source_ref)) > 0 }
      rescue ::Redis::BaseError, ::RedisClient::Error => e
        ::Gitlab::ErrorTracking.track_exception(e, project_id: project.id)

        false
      end

      # @param project [Project]
      # @return [Array<String>] the branches of the project's unexpired claims
      # @note Empty when Redis is unreachable, which is safe because no claim can be taken then either.
      def self.source_refs(project)
        ::Gitlab::Redis::SharedState.with do |redis|
          redis.zremrangebyscore(set_key_for(project), '-inf', Time.current.to_i)
          redis.zrange(set_key_for(project), 0, -1)
        end
      rescue ::Redis::BaseError, ::RedisClient::Error => e
        ::Gitlab::ErrorTracking.track_exception(e, project_id: project.id)

        []
      end

      # @param project [Project]
      # @param source_ref [String]
      # @return [String]
      def self.key_for(project, source_ref)
        "#{KEY_PREFIX}:#{project.id}:#{source_ref}"
      end

      # @param project [Project]
      # @return [String]
      def self.set_key_for(project)
        "#{KEY_PREFIX}:#{project.id}"
      end
      private_class_method :set_key_for

      def self.back_off_key_for(project, source_ref)
        "#{BACK_OFF_KEY_PREFIX}:#{project.id}:#{source_ref}"
      end
      private_class_method :back_off_key_for
    end
  end
end

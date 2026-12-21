# frozen_string_literal: true

module DependencyManagement
  module SecurityUpdate
    # When the scheduler first found each open batch merge request with no findings left, so that only a later run
    # closes it. A lost mark only delays a close by one run.
    module EmptiedBatchMarks
      KEY_PREFIX = 'dependency_management:emptied_batches'
      # A project whose default-branch pipelines are further apart marks its batch again, as after a lost mark.
      TTL = 30.days

      class << self
        # @note Empty on a Redis error, as a missing mark only delays a close.
        def first_found(project)
          marks = ::Gitlab::Redis::SharedState.with do |redis|
            redis.zrange(key_for(project), 0, -1, with_scores: true)
          end

          marks.to_h { |id, score| [id.to_i, Time.zone.at(score)] }
        rescue ::Redis::BaseError, ::RedisClient::Error => e
          track(e, project)

          {}
        end

        # @note Writes exactly the marks given, so a merge request left out loses its mark.
        def replace(project, first_found_by_id)
          key = key_for(project)

          ::Gitlab::Redis::SharedState.with do |redis|
            redis.multi do |multi|
              multi.del(key)
              next if first_found_by_id.empty?

              multi.zadd(key, first_found_by_id.map { |id, time| [time.to_i, id] })
              multi.expire(key, TTL.to_i)
            end
          end

          nil
        rescue ::Redis::BaseError, ::RedisClient::Error => e
          track(e, project)

          nil
        end

        private

        def key_for(project)
          "#{KEY_PREFIX}:#{project.id}"
        end

        def track(error, project)
          ::Gitlab::ErrorTracking.track_exception(error, project_id: project.id)
        end
      end
    end
  end
end

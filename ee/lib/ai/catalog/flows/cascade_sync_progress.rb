# frozen_string_literal: true

module Ai
  module Catalog
    module Flows
      # Where a foundational flows cascade sync got to, so its next run can carry on from there. A sync is kept for
      # each group and user, like the worker's deduplication.
      #
      # Every place that queues a sync starts a new generation. A run resumes only from a cursor saved in the current
      # generation, so a change made while a sync runs leads to a walk from the first project under the new settings.
      class CascadeSyncProgress
        include Gitlab::Utils::StrongMemoize

        # Renewed after every batch, so it only runs out when a sync stops making progress.
        TTL = 1.day

        def initialize(group_id, user_id)
          @group_id = group_id
          @user_id = user_id
        end

        # @note A random value rather than a counter, so a generation started after the key expired can't match a
        #   cursor saved before.
        def start_new_generation
          Gitlab::Redis::SharedState.with { |redis| redis.set(generation_key, SecureRandom.uuid, ex: TTL.to_i) }

          nil
        end

        # @note Returns `{ current_id:, depth: }` to resume from, or nil to start from the first project.
        def saved_cursor
          current_generation = generation
          saved = cursor_store.cursor
          return if saved.empty? || saved['generation'] != current_generation

          { current_id: saved['current_id'], depth: saved['depth'] }
        end

        def commit(cursor)
          cursor_store.commit({ generation: generation, current_id: cursor[:current_id], depth: cursor[:depth] })
          Gitlab::Redis::SharedState.with { |redis| redis.expire(generation_key, TTL.to_i) } if generation

          nil
        end

        def generation_changed?
          Gitlab::Redis::SharedState.with { |redis| redis.get(generation_key) } != generation
        end

        # @note Kept apart from the cursor, so a run that resumes still syncs the group again once a rate limit resets.
        #   A due time still in the future is kept, because the rate-limit retry scheduled with it fires then.
        def defer_group_sync(delay)
          Gitlab::Redis::SharedState.with do |redis|
            next if redis.get(group_sync_due_key).to_i > Time.current.to_i

            redis.set(group_sync_due_key, (Time.current + delay).to_i, ex: TTL.to_i)
          end

          nil
        end

        def group_sync_due?
          due_at = Gitlab::Redis::SharedState.with { |redis| redis.get(group_sync_due_key) }

          due_at.present? && Time.current.to_i >= due_at.to_i
        end

        def clear_deferred_group_sync
          Gitlab::Redis::SharedState.with { |redis| redis.del(group_sync_due_key) }

          nil
        end

        def finish
          cursor_store.delete

          nil
        end

        private

        attr_reader :group_id, :user_id

        # @note Read once per run, so a generation started during the run applies from the next run.
        def generation
          Gitlab::Redis::SharedState.with { |redis| redis.get(generation_key) }
        end
        strong_memoize_attr :generation

        def cursor_store
          Gitlab::Redis::CursorStore.new("#{key_prefix}:cursor", ttl: TTL)
        end
        strong_memoize_attr :cursor_store

        def generation_key
          "#{key_prefix}:generation"
        end

        def group_sync_due_key
          "#{key_prefix}:group_sync_due_at"
        end

        def key_prefix
          "ai_catalog_cascade_sync_foundational_flows:#{group_id}:#{user_id || 'none'}"
        end
      end
    end
  end
end

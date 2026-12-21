# frozen_string_literal: true

module Security
  module DependencyFirewall
    class StagedHashWriteBuffer
      def initialize(buffer_key:)
        @buffer_key = buffer_key
      end

      def stage!
        Gitlab::Redis::SharedState.with do |redis|
          redis.eval(self.class::LUA_STAGE_SCRIPT, keys: [buffer_key, staged_key])
        end
      end

      def staged_size
        Gitlab::Redis::SharedState.with { |redis| redis.hlen(staged_key) }
      end

      def live_size
        Gitlab::Redis::SharedState.with { |redis| redis.hlen(buffer_key) }
      end

      def remove_staged(entries)
        return if entries.empty?

        argv = entries.flat_map { |entry| removal_arguments(entry) }

        Gitlab::Redis::SharedState.with do |redis|
          redis.eval(self.class::LUA_REMOVE_STAGED_SCRIPT, keys: [staged_key], argv: argv)
        end
      end

      private

      def removal_arguments(_entry)
        raise Gitlab::AbstractMethodError
      end

      # @note Hash tag co-locates this with staged_key; RedisClusterValidator does not check EVAL.
      def buffer_key
        "{#{@buffer_key}#{::Analytics::DatabaseWriteBuffer::BUFFER_KEY_POSTFIX}}"
      end

      def staged_key
        "#{buffer_key}:staged"
      end
    end
  end
end

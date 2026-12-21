# frozen_string_literal: true

module Security
  module DependencyFirewall
    class NamespaceMonitorStatWriteBuffer < StagedHashWriteBuffer
      SEPARATOR = ':'

      LUA_STAGE_SCRIPT = <<~LUA
        local live, staged = KEYS[1], KEYS[2]
        local entries = redis.call('HGETALL', live)
        for i = 1, #entries, 2 do
          redis.call('HINCRBY', staged, entries[i], entries[i + 1])
        end
        redis.call('DEL', live)
      LUA

      LUA_REMOVE_STAGED_SCRIPT = <<~LUA
        local staged = KEYS[1]
        for i = 1, #ARGV, 2 do
          if redis.call('HINCRBY', staged, ARGV[i], -tonumber(ARGV[i + 1])) <= 0 then
            redis.call('HDEL', staged, ARGV[i])
          end
        end
      LUA

      Entry = Struct.new(:namespace_id, :category, :events_count, keyword_init: true)

      def add(attributes)
        Gitlab::Redis::SharedState.with do |redis|
          redis.hincrby(buffer_key, field_for(attributes.fetch(:namespace_id), attributes.fetch(:category)), 1)
        end

        nil
      end

      def staged_batch(limit)
        Gitlab::Redis::SharedState.with do |redis|
          fields = redis.hkeys(staged_key).first(limit)

          next [] if fields.empty?

          counts = redis.hmget(staged_key, *fields)

          fields.zip(counts).filter_map { |field, count| entry_for(field, count) }
        end
      end

      private

      def removal_arguments(entry)
        [field_for(entry.namespace_id, entry.category), entry.events_count]
      end

      def field_for(namespace_id, category)
        [namespace_id, category].join(SEPARATOR)
      end

      def entry_for(field, count)
        count = count.to_i

        return if count <= 0

        namespace_id, category = field.split(SEPARATOR).map(&:to_i)

        Entry.new(namespace_id: namespace_id, category: category, events_count: count)
      end
    end
  end
end

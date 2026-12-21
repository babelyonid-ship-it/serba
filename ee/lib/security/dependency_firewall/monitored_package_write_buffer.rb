# frozen_string_literal: true

module Security
  module DependencyFirewall
    class MonitoredPackageWriteBuffer < StagedHashWriteBuffer
      SEPARATOR = ':'
      ABSENT = 0

      LUA_VALUE_PATTERN = "local pattern = '(%d+):(%d+):(%d+):(%d+):(%d+)'"

      LUA_MERGE_FUNCTION = <<~LUA.freeze
        #{LUA_VALUE_PATTERN}

        local function merge(key, field, first, last, severity, count, namespace)
          local current = redis.call('HGET', key, field)
          if current then
            local cfirst, clast, cseverity, ccount, cnamespace = string.match(current, pattern)
            first = math.min(first, tonumber(cfirst))
            severity = math.max(severity, tonumber(cseverity))
            count = count + tonumber(ccount)
            if tonumber(clast) > last then
              last = tonumber(clast)
              namespace = cnamespace
            end
          end
          redis.call('HSET', key, field, first .. ':' .. last .. ':' .. severity .. ':' .. count .. ':' .. namespace)
        end
      LUA

      LUA_ADD_SCRIPT = <<~LUA.freeze
        #{LUA_MERGE_FUNCTION}
        merge(KEYS[1], ARGV[1], tonumber(ARGV[2]), tonumber(ARGV[3]), tonumber(ARGV[4]), tonumber(ARGV[5]), ARGV[6])
      LUA

      LUA_STAGE_SCRIPT = <<~LUA.freeze
        #{LUA_MERGE_FUNCTION}
        local live, staged = KEYS[1], KEYS[2]
        local entries = redis.call('HGETALL', live)
        for i = 1, #entries, 2 do
          local first, last, severity, count, namespace = string.match(entries[i + 1], pattern)
          merge(staged, entries[i], tonumber(first), tonumber(last), tonumber(severity), tonumber(count), namespace)
        end
        redis.call('DEL', live)
      LUA

      LUA_REMOVE_STAGED_SCRIPT = <<~LUA.freeze
        local staged = KEYS[1]
        #{LUA_VALUE_PATTERN}
        for i = 1, #ARGV, 2 do
          local field, read = ARGV[i], ARGV[i + 1]
          local current = redis.call('HGET', staged, field)
          if current == read then
            redis.call('HDEL', staged, field)
          elseif current then
            local first, last, severity, count, namespace = string.match(current, pattern)
            local _, _, _, flushed = string.match(read, pattern)
            local left = tonumber(count) - tonumber(flushed)
            if left > 0 then
              redis.call('HSET', staged, field, first .. ':' .. last .. ':' .. severity .. ':' .. left .. ':' .. namespace)
            else
              redis.call('HDEL', staged, field)
            end
          end
        end
      LUA

      Entry = Struct.new(:project_id, :namespace_id, :category, :identifier, :severity, :first_seen_at,
        :last_seen_at, :events_count, :raw_field, :raw_value, keyword_init: true) do
        def to_row
          to_h.except(:raw_field, :raw_value)
        end
      end

      def add(attributes)
        seen_at = whole_number(attributes.fetch(:seen_at).to_i)
        severity = attributes[:severity]
        argv = [
          field_for(attributes), seen_at, seen_at, severity.nil? ? ABSENT : whole_number(severity), 1,
          whole_number(attributes.fetch(:namespace_id))
        ]

        Gitlab::Redis::SharedState.with do |redis|
          redis.eval(LUA_ADD_SCRIPT, keys: [buffer_key], argv: argv)
        end

        nil
      end

      def staged_batch(limit, cursor = '0')
        Gitlab::Redis::SharedState.with do |redis|
          next_cursor, pairs = redis.hscan(staged_key, cursor, count: limit)

          [pairs.uniq(&:first).map { |field, value| entry_for(field, value) }, next_cursor]
        end
      end

      private

      def removal_arguments(entry)
        [entry.raw_field, entry.raw_value]
      end

      def field_for(attributes)
        [
          whole_number(attributes.fetch(:project_id)), whole_number(attributes.fetch(:category)),
          attributes.fetch(:identifier)
        ].join(SEPARATOR)
      end

      def whole_number(value)
        return value if value.is_a?(Integer) && value >= 0

        raise ArgumentError, "expected a non-negative integer, got #{value.inspect}"
      end

      def entry_for(field, value)
        project_id, category, identifier = field.split(SEPARATOR, 3)
        first, last, severity, count, namespace_id = value.split(SEPARATOR).map(&:to_i)

        Entry.new(
          project_id: project_id.to_i,
          namespace_id: namespace_id,
          category: category.to_i,
          identifier: identifier,
          severity: severity == ABSENT ? nil : severity,
          first_seen_at: Time.zone.at(first).utc,
          last_seen_at: Time.zone.at(last).utc,
          events_count: count,
          raw_field: field,
          raw_value: value
        )
      end
    end
  end
end

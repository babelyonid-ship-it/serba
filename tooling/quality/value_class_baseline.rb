# frozen_string_literal: true

module Quality
  # Compares a value class report against the committed baseline. The baseline records what every
  # seeded column covered when it was taken, so a class gone from a column that used to cover it is
  # a regression, while a column the baseline has never seen is only new.
  class ValueClassBaseline
    Entry = Struct.new(:key, :state, :covered, :missing, keyword_init: true) do
      def seeded?
        state == 'seeded'
      end
    end

    Change = Struct.new(:key, :classes, keyword_init: true) do
      def summary
        "#{key}: #{classes.sort.join(', ')}"
      end
    end

    NO_CLASSES = '-'

    # A column whose seeded value comes from the environment rather than from the fixture flips its
    # class on a differently configured runner, which no merge request can fix.
    ENVIRONMENT_DERIVED = Set['application_settings.dns_rebinding_protection_enabled'].freeze

    class << self
      def parse(text)
        text.each_line.with_object({}) do |line, entries|
          key, _type, state, covered, missing = line.split
          next unless key && state && covered && missing

          entries[key] = Entry.new(key: key, state: state, covered: class_set(covered),
            missing: class_set(missing))
        end
      end

      private

      def class_set(field)
        field == NO_CLASSES ? Set.new : field.split(',').to_set
      end
    end

    def initialize(baseline:, current:)
      @baseline = self.class.parse(baseline)
      @current = self.class.parse(current)
    end

    def regressions
      paired.filter_map do |key, (before, now)|
        # Intersected rather than subtracted: a class the schema puts out of reach leaves both sets,
        # and only a class still listed as missing has actually been lost.
        lost = before.covered & now.missing
        Change.new(key: key, classes: lost) unless lost.empty?
      end
    end

    def covered_since
      paired.filter_map do |key, (before, now)|
        closed = before.missing & now.covered
        Change.new(key: key, classes: closed) unless closed.empty?
      end
    end

    def unlisted
      # The report also carries every column of every empty table, and those belong to the
      # coverage report rather than to this check.
      @current.each_value.select { |entry| entry.seeded? && !@baseline.key?(entry.key) }.map(&:key)
    end

    def absent
      @baseline.keys - @current.keys
    end

    def exempt
      @exempt ||= @baseline.each_key.select { |key| @current.key?(key) && ENVIRONMENT_DERIVED.include?(key) }
    end

    def measured?
      !@current.empty?
    end

    def recorded?
      !@baseline.empty?
    end

    def baseline_size
      @baseline.size
    end

    def current_size
      @current.size
    end

    def stale?
      !(unlisted.empty? && absent.empty? && covered_since.empty?)
    end

    private

    def paired
      @paired ||= @baseline.filter_map do |key, before|
        now = @current[key]
        [key, [before, now]] if now && ENVIRONMENT_DERIVED.exclude?(key)
      end.to_h
    end
  end
end

# frozen_string_literal: true

module DependencyManagement
  module SecurityUpdate
    # Converts one package's PMDB affected packages into security-advisories entries for the updater.
    class AdvisoryConverter
      # Dependabot's PEP 440 version pattern. It fails the whole job on any other PyPI version.
      PEP_440_VERSION = /
        \A\s*v?(?:\d+!)?\d+(?:\.\d+)*
        (?:[-_.]?(?:a|b|c|rc|alpha|beta|pre|preview)[-_.]?\d*)?
        (?:-\d+|[-_.]?(?:post|rev|r)[-_.]?\d*)?
        (?:[-_.]?dev[-_.]?\d*)?
        (?:\+[a-z0-9]+(?:[-_.][a-z0-9]+)*)?\s*\z
      /ix
      CONSTRAINT_OPERATOR = /\A[<>=!~]+\s*/
      # The gem's constraint pattern is unanchored, so it reads "!=1.5" as "=1.5" and "~>1.0" as ">1.0".
      UNSUPPORTED_OPERATOR = /[!~^]/
      # The gem's lexer for these prints a line and calls exit on unbalanced brackets.
      BRACKET_DIALECTS = %w[maven nuget].freeze
      private_constant :PEP_440_VERSION, :CONSTRAINT_OPERATOR, :UNSUPPORTED_OPERATOR, :BRACKET_DIALECTS

      # @note An interval with no upper bound has no fixed version, so it is left out and the rest of its row is
      #   sent. A row with nothing else to send is left out, and the other rows are sent. Each row is its own
      #   advisory, so an open-ended row does not hold back the fix of another row.
      # @note When any row cannot be sent, the package gets none and the block gets those rows. With a partial
      #   set, Dependabot proposes the lowest version outside it, which can be inside the advisory it did not see.
      # @note Patched and unaffected versions stay empty, so Dependabot judges a version by the affected range alone.
      def self.entries(rows, dependency_name:)
        converted = rows.map { |row| [row, affected_versions(row.affected_range, row.purl_type)] }
        unsendable = converted.filter_map { |row, affected| row if affected.nil? }

        if unsendable.any?
          yield unsendable if block_given?
          return []
        end

        converted.filter_map do |_row, affected|
          next if affected == :unfixed

          {
            'dependency-name' => dependency_name,
            'affected-versions' => affected,
            'patched-versions' => [],
            'unaffected-versions' => []
          }
        end
      end

      # @note Returns one Dependabot requirement per bounded interval, :unfixed for a row with none,
      #   or nil for a row that cannot be sent.
      def self.affected_versions(range, purl_type)
        dialect = ::Enums::Sbom.semver_dialects_purl_type(purl_type)
        return unless parsable?(range, dialect)

        # An interval that holds no version emits "[]" or "=".
        intervals = parse(dialect, range)&.intervals&.reject(&:empty?)
        return if intervals.blank?

        emitted = intervals.index_with { |interval| emit(interval, dialect) }
        # An interval that covers every version prints nothing, and the rest are checked before any is left out.
        return unless emitted.values.reject(&:blank?).all? { |string| accepted?(string, dialect) }

        fixed = fixed_intervals(intervals)
        return :unfixed if fixed.empty?

        fixed.map { |interval| emitted[interval] }
      end
      private_class_method :affected_versions

      # @note A bounded interval that reaches an open-ended one, directly or through other bounded intervals, has
      #   no fixed version either, since the next version up is still affected.
      def self.fixed_intervals(intervals)
        open_ended, bounded = intervals.partition { |interval| interval.end_cut.is_a?(SemverDialects::AboveAll) }
        open_start = open_ended.map(&:start_cut).min
        return bounded unless open_start

        loop do
          reaching = bounded.select { |interval| interval.start_cut < open_start && interval.end_cut >= open_start }
          break if reaching.empty?

          open_start = reaching.map(&:start_cut).min
        end

        bounded.select { |interval| interval.end_cut < open_start }
      end
      private_class_method :fixed_intervals

      # @note Whether the gem reads the range as written, without exiting.
      def self.parsable?(range, dialect)
        return false if range.match?(UNSUPPORTED_OPERATOR)
        return true unless BRACKET_DIALECTS.include?(dialect)

        depth = 0
        range.each_char do |char|
          depth += 1 if '(['.include?(char)
          depth -= 1 if ')]'.include?(char)
          break unless depth.between?(0, 1)
        end

        depth == 0
      end
      private_class_method :parsable?

      def self.parse(dialect, range)
        SemverDialects::IntervalSetParser.parse(dialect, range)
      rescue SemverDialects::Error
        nil
      end
      private_class_method :parse

      def self.emit(interval, dialect)
        # Dependabot's Maven class takes intervals. Its NuGet native runner rejects them, so NuGet gets operators.
        if dialect == 'maven'
          exclusive_lower = !interval.start_cut.is_a?(SemverDialects::BelowAll) &&
            interval.bit_set?(SemverDialects::IntervalType::LEFT_OPEN)

          # The gem writes "[" for an exclusive lower bound.
          return exclusive_lower ? interval.to_maven_s.sub(/\A\[/, '(') : interval.to_maven_s
        end

        notation = case dialect
                   when 'pypi' then interval.to_pypi_s
                   when 'packagist' then interval.to_packagist_s
                   else interval.to_npm_s
                   end

        # The gem joins two bounds with a space, which Dependabot rejects outside PyPI.
        notation.split(' ').join(', ')
      end
      private_class_method :emit

      def self.accepted?(string, dialect)
        return true unless dialect == 'pypi'

        string.split(',').all? { |part| PEP_440_VERSION.match?(part.strip.sub(CONSTRAINT_OPERATOR, '')) }
      end
      private_class_method :accepted?
    end
  end
end

# frozen_string_literal: true

module DependencyManagement
  module SecurityUpdate
    # Renders a batch merge request's description from plain structs.
    module BatchDescription
      NUMERIC_VERSION = /\A\d+(\.\d+)*\z/

      def self.render(lockfile_path:, rows:, updated_files:)
        ApplicationController.render(
          template: 'dependency_management/security_update/merge_request_batch_description',
          formats: :md,
          locals: { lockfile_path: lockfile_path, rows: spell_kept_dependencies(rows), updated_files: updated_files }
        )
      end

      # @note The updater names a dependency its retry updated, so a name that matches no updated row is not printed.
      #   The updater and the SBOM can spell a name in different cases, so the Status cell takes the spelling of the
      #   Package cell it names.
      def self.spell_kept_dependencies(rows)
        packages = rows.select(&:updated?).map(&:package)

        rows.map do |row|
          next row if row.kept_dependency.blank? || packages.include?(row.kept_dependency)

          wanted = OutputParser.comparable_name(row.kept_dependency)
          package = packages.find { |name| OutputParser.comparable_name(name) == wanted }
          Row.new(**row.to_h, kept_dependency: package)
        end
      end

      private_class_method :spell_kept_dependencies

      Vulnerability = Struct.new(:severity, :url, keyword_init: true)
      ClosedEarlier = Struct.new(:version, :merge_request_reference, :closed_at, keyword_init: true)

      # The template escapes package, from, to and kept_dependency, and prints a fixed sentence in place of the reason.
      # Severity, url and merge_request_reference get no Markdown escaping, so fill them from Rails records only.
      # closed_version is set when the update goes to the very version a maintainer closed.
      Row = Struct.new(:package, :from, :to, :vulnerabilities, :failure_reason, :failure_stage, :kept_dependency,
        :closed_earlier, :closed_version, keyword_init: true) do
        def updated?
          to.present? && failure_reason.blank?
        end

        def closed_version_explained?
          closed_version.present? && closed_version.version.present? && closed_version.closed_at.present? &&
            closed_version.merge_request_reference.present?
        end

        # The closed-earlier sentence needs the earlier version, when it was closed and where.
        def reproposal?
          closed_earlier.present? && closed_earlier.version.present? && closed_earlier.closed_at.present? &&
            closed_earlier.merge_request_reference.present?
        end

        def update_type
          return unless to && NUMERIC_VERSION.match?(from.to_s) && NUMERIC_VERSION.match?(to.to_s)

          old_parts = from.split('.').map(&:to_i)
          new_parts = to.split('.').map(&:to_i)
          return 'major' if new_parts[0] != old_parts[0]
          return 'minor' if new_parts[1].to_i != old_parts[1].to_i

          'patch'
        end
      end
    end
  end
end

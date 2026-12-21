# frozen_string_literal: true

module Ai
  module Catalog
    class FoundationalFlow
      module BlSecurity
        class KnownFindings
          include ::Gitlab::Loggable

          ACTIVE_STATES = %w[detected confirmed].freeze
          MAX_FINDINGS = 200
          # Rows read before the merge request's target file filter is applied.
          MAX_SCANNED = 1_000
          MAX_EXCERPT_LENGTH = 500
          MAX_ESCAPED_BYTES = 80.kilobytes

          def initialize(project:, user:, target_files:)
            @project = project
            @user = user
            @target_files = target_files&.split(/[\s,;]+/)&.compact_blank&.map { |path| normalize(path) }
          end

          def call
            ::Gitlab::SafeRequestStore.fetch([:bl_security_known_findings, project.id, user&.id, target_files]) do
              build
            end
          end

          private

          attr_reader :project, :user, :target_files

          def build
            return unless project.licensed_feature_available?(:vulnerability_finding_signatures)
            return log_skipped('no_user') unless user
            return log_skipped('no_read_access') unless Ability.allowed?(user, :read_vulnerability, project)

            budget = MAX_ESCAPED_BYTES - escaped_target_files_size
            return log_truncated('size_cap') if budget <= 0

            json = reads.map { |read| ::Gitlab::Json.dump(entry(read)) }
            size = 2
            kept = json.take_while { |entry| (size += escaped_entry_size(entry)) - 1 <= budget }
            log_truncated('size_cap', dropped: json.size - kept.size) if kept.size < json.size
            "[#{kept.join(',')}]" if kept.any?
          rescue StandardError => e
            ::Gitlab::ErrorTracking.track_exception(e, project_id: project.id)
            nil
          end

          def escaped_entry_size(entry)
            # The comma, less the 6 bytes of surrounding quotes.
            ::Gitlab::Json.dump(::Gitlab::Json.dump(entry)).bytesize - 5
          end

          def escaped_target_files_size
            return 0 if target_files.blank?

            ::Gitlab::Json.dump(::Gitlab::Json.dump(target_files)).bytesize
          end

          def reads
            tracked_context = ::Security::ProjectTrackedContext.find_default_branch_context(project)
            return [] unless tracked_context

            scanner_id = project.vulnerability_scanners.with_external_id(Definition::SCANNER_EXTERNAL_ID).pick(:id)
            return [] unless scanner_id

            # At exactly MAX_FINDINGS the dismissed query still runs, so finding_cap logs dropped dismissed ones.
            matched = read_states(tracked_context, scanner_id, ACTIVE_STATES)
            matched += read_states(tracked_context, scanner_id, %w[dismissed]) if matched.size <= MAX_FINDINGS
            log_truncated('finding_cap', dropped_at_least: matched.size - MAX_FINDINGS) if matched.size > MAX_FINDINGS
            kept = matched.first(MAX_FINDINGS)
            ActiveRecord::Associations::Preloader.new(
              records: kept, associations: { vulnerability_occurrence: [:signatures, :identifiers] }).call
            kept.select(&:vulnerability_occurrence)
          end

          def read_states(tracked_context, scanner_id, states)
            relation = ::Security::VulnerabilityReadsFinder.new(project, {
              scanner_id: scanner_id,
              state: states,
              security_project_tracked_context_id: tracked_context.id
            }).execute.order_id_desc

            # Only a target file filter needs the wider scan; one extra row shows the cap cut something.
            limit = (target_files.blank? ? MAX_FINDINGS : MAX_SCANNED) + 1
            rows = relation.limit(limit).to_a
            rows = trim_scan_sentinel(rows, states) if target_files.present?
            rows = rows.select(&:vulnerability_occurrence_id)
            return rows if target_files.blank?

            filter_by_target_files(rows)
          end

          def filter_by_target_files(rows)
            return [] if rows.empty?

            locations = ::Vulnerabilities::Finding.id_in(rows.map(&:vulnerability_occurrence_id))
              .limit(MAX_SCANNED).pluck(:id, :location).to_h

            rows.select do |read|
              location = locations[read.vulnerability_occurrence_id]
              location && in_scope?(location['file'])
            end
          end

          def trim_scan_sentinel(rows, states)
            log_truncated('scan_cap', states: states, scanned: MAX_SCANNED) if rows.size > MAX_SCANNED
            rows.first(MAX_SCANNED)
          end

          def in_scope?(file)
            file = normalize(file)
            target_files.any? { |path| file == path || (path.end_with?('/') && file.start_with?(path)) }
          end

          def normalize(path)
            path.to_s.delete_prefix('./').delete_prefix('/')
          end

          def log_skipped(reason)
            ::Gitlab::AppJsonLogger.info(build_structured_payload_labkit(
              Labkit::Fields::LOG_MESSAGE => 'Business logic security scan known_findings skipped',
              Labkit::Fields::GL_PROJECT_ID => project.id, Labkit::Fields::ADDITIONAL_DETAILS => reason))
            nil
          end

          def log_truncated(reason, **counts)
            ::Gitlab::AppJsonLogger.info(build_structured_payload_labkit(
              Labkit::Fields::LOG_MESSAGE => 'Business logic security scan known_findings truncated',
              Labkit::Fields::GL_PROJECT_ID => project.id, Labkit::Fields::ADDITIONAL_DETAILS => reason, **counts))
            nil
          end

          def entry(read)
            finding = read.vulnerability_occurrence
            metadata = finding.metadata
            signature = finding.signatures.select(&:algorithm_scope_offset?).max_by(&:id)
            cwe = finding.identifiers.find(&:cwe?)&.external_id.to_s[/\d+/]

            # signature_sha is the raw stored digest, not FindingSignature#signature_hex (which hashes another value).
            {
              file: finding.file,
              start_line: finding.location['start_line'],
              cwe: cwe,
              title: finding.name,
              severity: read.severity,
              state: read.state,
              id: metadata['id']
            }.tap do |hash|
              # Dismissed findings are matched by signature_sha, so their code is not sent.
              unless read.state == 'dismissed'
                hash[:code_excerpt] = metadata['raw_source_code_extract']&.slice(0, MAX_EXCERPT_LENGTH)
              end

              hash[:signature_sha] = signature.signature_sha.unpack1('H*') if signature
            end
          end
        end
      end
    end
  end
end

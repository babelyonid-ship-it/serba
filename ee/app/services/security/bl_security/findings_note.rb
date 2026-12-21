# frozen_string_literal: true

module Security
  module BlSecurity
    # Reads one stored Business Logic Security scan and formats the findings it reported for the first
    # time as a merge request note.
    #
    # @note A finding is new when no compared scan stored its UUID: scans stored before this one in its
    #   pipeline and in BLSA workload pipelines at the merge request's recent head commits, and the latest
    #   BLSA scan of its target branch.
    class FindingsNote
      include ::Gitlab::Utils::StrongMemoize

      SCANNER_EXTERNAL_ID = ::Ai::Catalog::FoundationalFlow::BlSecurity::Definition::SCANNER_EXTERNAL_ID

      MAX_PIPELINES = 100
      MAX_LISTED_FINDINGS = 50

      # @note Hidden in the note body, so a retried scan finds its note.
      def self.marker(security_scan)
        "<!-- blsa-scan:#{security_scan.id} -->"
      end

      def initialize(security_scan, merge_request)
        @security_scan = security_scan
        @merge_request = merge_request
      end

      def new_findings
        scan_findings.ordered.reject { |finding| reported_uuids.include?(finding.uuid) }
      end
      strong_memoize_attr :new_findings

      def to_s
        [heading, findings_list, closing, self.class.marker(security_scan)].join("\n\n")
      end

      private

      attr_reader :security_scan, :merge_request

      delegate :project, to: :security_scan, private: true

      def scan_findings
        security_scan.findings.by_partition_number(security_scan.findings_partition_number)
      end

      # @note Only this scan's own UUIDs are looked up, so no limit can drop one already reported. The
      #   partition numbers of the compared scans keep the read off the other partitions.
      # rubocop:disable CodeReuse/ActiveRecord, Database/AvoidUsingPluckWithoutLimit -- bounded by the compared scans and this scan's findings
      def reported_uuids
        ::Security::Finding
          .by_scan(comparison_scans.select(:id))
          .by_partition_number(comparison_scans.distinct.pluck(:findings_partition_number))
          .by_scanners(scanner)
          .by_uuid(scan_findings.select(:uuid))
          .pluck(:uuid)
          .to_set
      end
      # rubocop:enable CodeReuse/ActiveRecord, Database/AvoidUsingPluckWithoutLimit
      strong_memoize_attr :reported_uuids

      # @note The target branch scan counts even when it was stored after this one: it is the only one of
      #   that branch compared. This scan itself never counts.
      def comparison_scans
        ::Security::Scan.by_pipeline_ids(comparison_pipeline_ids).id_before(security_scan.id)
          .or(::Security::Scan.by_pipeline_ids(target_branch_pipeline_ids))
          .excluding(security_scan)
      end

      def comparison_pipeline_ids
        [security_scan.pipeline_id] + recent_head_workload_pipeline_ids + target_branch_pipeline_ids
      end
      strong_memoize_attr :comparison_pipeline_ids

      # rubocop:disable CodeReuse/ActiveRecord -- recent partitions only, like Ci::Pipeline.recent_ids_for_sha_and_source
      # @note No pipeline id bound: scans are compared by scan id, so a pipeline of a later push whose scan
      #   was stored first still counts. Scan id order is creation order, not the order findings were saved:
      #   two scans stored at about the same time can both list the same findings.
      def recent_head_workload_pipeline_ids
        project.all_pipelines.in_partition(::Ci::Partition.recent_ids).with_pipeline_source(:duo_workflow)
          .for_sha(merge_request.recent_diff_head_shas).order_id_desc.limit(MAX_PIPELINES).pluck(:id)
      end
      # rubocop:enable CodeReuse/ActiveRecord

      def target_branch_pipeline_ids
        ::Security::AgenticAnalyzer.latest_branch_scan_pipelines_for(project, merge_request.target_branch,
          analyzers: [::Ai::Catalog::FoundationalFlow::BL_SECURITY_FLOW_REFERENCE]).map(&:id)
      end
      strong_memoize_attr :target_branch_pipeline_ids

      def scanner
        project.vulnerability_scanners.with_external_id(SCANNER_EXTERNAL_ID).first
      end
      strong_memoize_attr :scanner

      def heading
        count = new_findings.size
        format(
          ns_('BlSecurity|Business logic security scan found **%{count} new finding** in this merge request.',
            'BlSecurity|Business logic security scan found **%{count} new findings** in this merge request.',
            count),
          count: count
        )
      end

      # @note The most severe come first, so a scan past the cap keeps them in the note.
      def findings_list
        list = new_findings.first(MAX_LISTED_FINDINGS).map { |finding| finding_line(finding) }.join("\n")
        more = new_findings.size - MAX_LISTED_FINDINGS
        return list unless more > 0

        more_text = format(ns_('BlSecurity|%{count} more finding is not listed.',
          'BlSecurity|%{count} more findings are not listed.', more), count: more)

        "#{list}\n\n#{more_text}"
      end

      def finding_line(finding)
        line = "- **#{finding.severity.to_s.titleize}** #{code_span(finding.finding_data['name'])}"
        location = location_text(finding.finding_data['location'])

        location ? "#{line} (#{code_span(location)})" : line
      end

      def location_text(location)
        file = location&.dig('file')
        return if file.blank?

        [file, location['start_line']].compact_blank.join(':')
      end

      # @note One line in a code span, so report text cannot mention anyone or run a quick action.
      def code_span(text)
        "`#{text.to_s.squish.delete('`')}`"
      end

      def closing
        s_('BlSecurity|Fix the reported code and re-run the scan on the merge request.')
      end
    end
  end
end

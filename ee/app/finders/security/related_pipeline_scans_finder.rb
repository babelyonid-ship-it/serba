# frozen_string_literal: true

# Security::RelatedPipelineScansFinder
#
# Returns the security scans that the Security scan section of the merge request
# Reports tab aggregates for a head pipeline: scans of the related pipelines on the
# same commit (for example a branch pipeline) and of the agentic analyzer pipelines.
# Only the scan types that the section lists are returned.
#
# Arguments:
#   pipeline - the merge request head pipeline
module Security
  class RelatedPipelineScansFinder
    # Keep in sync with SECURITY_SCAN_TO_REPORT_TYPE in
    # app/assets/javascripts/vue_merge_request_widget/constants.js, without cluster image scanning.
    SCAN_TYPES = %i[
      sast
      dast
      secret_detection
      api_fuzzing
      coverage_fuzzing
      dependency_scanning
      container_scanning
    ].freeze

    def initialize(pipeline)
      @pipeline = pipeline
    end

    def execute
      ::Security::Scan.by_pipeline_ids(pipeline_ids).by_scan_types(SCAN_TYPES)
    end

    # @note Checks the related pipelines first and looks up the agentic pipelines only when they have no scan.
    def exists?
      scans_in?(related_pipeline_ids) || scans_in?(agentic_pipeline_ids)
    end

    private

    attr_reader :pipeline

    def pipeline_ids
      related_pipeline_ids | agentic_pipeline_ids
    end

    def related_pipeline_ids
      # rubocop: disable CodeReuse/Finder -- the cached lookup is shared with EnabledScansResolver
      ::Security::RelatedPipelinesFinder.cached_ci_and_security_orchestration_pipeline_ids(pipeline)
      # rubocop: enable CodeReuse/Finder
    end

    def agentic_pipeline_ids
      ::Security::AgenticAnalyzer.scan_pipeline_ids_for_pipeline(pipeline)
    end

    def scans_in?(ids)
      ::Security::Scan.by_pipeline_ids(ids).by_scan_types(SCAN_TYPES).exists?
    end
  end
end

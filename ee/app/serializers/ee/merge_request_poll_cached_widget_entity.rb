# frozen_string_literal: true

module EE
  module MergeRequestPollCachedWidgetEntity
    extend ActiveSupport::Concern

    prepended do
      expose :api_status_checks_path do |merge_request|
        presenter(merge_request).api_status_checks_path
      end

      # The Reports tab ignores the value while the head pipeline is active.
      expose :has_related_pipeline_security_reports do |mr|
        next false unless ::Feature.enabled?(:related_pipeline_security_reports_count, mr.project)

        pipeline = mr.diff_head_pipeline

        next false if pipeline.nil? || pipeline.active?
        next false unless Ability.allowed?(request.current_user, :read_security_resource, mr.project)

        ::Security::RelatedPipelineScansFinder.new(pipeline).exists?
      end
    end
  end
end

# frozen_string_literal: true

module Ci
  class DisableAutoDevopsService < ::BaseService
    def execute
      return false unless implicitly_enabled_and_first_pipeline_failure?

      disable_auto_devops
    end

    private

    def implicitly_enabled_and_first_pipeline_failure?
      project.has_auto_devops_implicitly_enabled? &&
        first_pipeline_failure?
    end

    # @note `limit(1)` because only the first pipeline matters and an unbounded `.count` is expensive.
    #   See https://gitlab.com/gitlab-org/gitlab-foss/merge_requests/21172#note_99037378
    def first_pipeline_failure?
      auto_devops_pipelines.success.limit(1).count == 0 &&
        auto_devops_pipelines.failed.limit(1).count.nonzero?
    end

    def disable_auto_devops
      project.auto_devops_attributes = { enabled: false }
      project.save!
    end

    def auto_devops_pipelines
      @auto_devops_pipelines ||= ProjectPipelines.new(project).auto_devops_pipelines
    end
  end
end

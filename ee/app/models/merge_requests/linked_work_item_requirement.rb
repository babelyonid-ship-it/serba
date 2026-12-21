# frozen_string_literal: true

module MergeRequests
  class LinkedWorkItemRequirement
    def initialize(project)
      @project = project
    end

    def available?
      project.licensed_feature_available?(:work_item_association_enforcement) &&
        ::Feature.enabled?(:require_linked_work_item_to_merge, project)
    end

    def enforced?
      project.project_setting.prevent_merge_without_work_item && available?
    end

    private

    attr_reader :project
  end
end

# frozen_string_literal: true

module Projects
  class DropVisibilityLevelService
    def initialize(project)
      @project = project
    end

    def execute
      if project.group && project.group.visibility_level < project.visibility_level
        project.visibility_level = project.group.visibility_level
      end

      return unless Gitlab::CurrentSettings.restricted_visibility_levels.include?(project.visibility_level)

      project.visibility_level = Gitlab::VisibilityLevel::PRIVATE
    end

    private

    attr_reader :project
  end
end

# frozen_string_literal: true

module Projects
  class GroupTemplateAvailability
    def initialize(group)
      @group = group
    end

    def group_project_template_available?
      group.licensed_feature_available?(:group_project_templates)
    end

    def built_in_project_templates_enabled_available?
      group.licensed_feature_available?(:built_in_project_templates_enabled)
    end

    def allow_built_in_project_templates?
      return true unless built_in_project_templates_enabled_available?

      group.built_in_project_templates_enabled
    end

    private

    attr_reader :group
  end
end

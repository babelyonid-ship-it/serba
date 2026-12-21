# frozen_string_literal: true

module ComplianceManagement
  module Frameworks
    def compliance_pipeline_configuration_available?
      return true unless params.key?(:pipeline_configuration_full_path)

      # Compare to the stored value: clearing an existing path, legacy blank rows included, also needs the ability.
      # Sending back the stored blank value (Terraform always sends the field) writes nothing, so it is allowed.
      path = params[:pipeline_configuration_full_path]
      stored_path = framework.pipeline_configuration_full_path_in_database
      return true if path.blank? && (stored_path.nil? || path == stored_path)

      Ability.allowed?(current_user, :update_compliance_pipeline_configuration, framework)
    end

    # @note Allowed for Owners of the project's root group or of the framework's namespace. A CSP framework belongs
    #   to the CSP group while project Owners could already remove it, and a personal namespace never grants it.
    def can_unassign_framework?(user, framework, project)
      return true if framework.pipeline_configuration_full_path.blank?

      group = project.root_ancestor
      return true unless group.licensed_feature_available?(:evaluate_group_level_compliance_pipeline)

      Ability.allowed?(user, :update_compliance_pipeline_configuration, group) ||
        Ability.allowed?(user, :update_compliance_pipeline_configuration, framework)
    end

    def project_framework_same_namespace?(project, framework)
      project.root_ancestor&.id == framework.namespace_id ||
        framework_belongs_to_csp(framework)
    end

    private

    def framework_belongs_to_csp(framework)
      framework.namespace_id == csp_namespace_id(framework)
    end

    def csp_namespace_id(framework)
      ::Security::PolicySetting.in_organization(
        framework.namespace.organization
      )&.csp_namespace_id
    end
  end
end

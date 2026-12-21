# frozen_string_literal: true

module EE
  module Projects
    module Security
      module ConfigurationController
        extend ActiveSupport::Concern
        extend ::Gitlab::Utils::Override

        prepended do
          include ::Security::DismissesNavIndicator

          before_action only: [:show] do
            push_force_frontend_feature_flag(:vulnerability_archival, ::Vulnerabilities::Archival.enabled_for?(project))
            push_force_frontend_feature_flag(:vulnerabilities_across_contexts, ::Security::VAC.enabled?(project))
            push_licensed_feature(:security_attributes, project.root_ancestor)
            push_licensed_feature(:security_scan_profiles, project.root_ancestor)
            push_frontend_feature_flag(:triage_and_remediation_profiles_ui, project.root_ancestor)
            push_frontend_feature_flag(:triage_and_remediation_profile_authoring, project.root_ancestor)
            push_frontend_feature_flag(:vulnerability_context_profile_trigger, project.root_ancestor)
            push_frontend_feature_flag(:dependency_management_batch_updates_settings, project.root_ancestor)
          end

          before_action only: [:show] do
            dismiss_security_nav_indicator(:configuration, project)
          end

          feature_category :security_testing_configuration, [:show]

          urgency :low, [:show]
        end
      end
    end
  end
end

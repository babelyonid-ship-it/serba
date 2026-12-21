# frozen_string_literal: true

module Mutations
  module Ai
    module DomainSettings
      class NamespaceUpdate < Base
        graphql_name 'AiDomainSettingsNamespaceUpdate'
        description 'Adds or removes domains from an AI domain list: the network access allowlist or denylist ' \
          'for flows running in a sandboxed environment, or the GitLab Duo web search denylist.'
        authorize :update_ai_domain_settings
        authorize_granular_token permissions: :update_ai_domain_settings,
          boundary_argument: :namespace_id, boundary_type: :group

        argument :namespace_id, ::Types::GlobalIDType[::Namespace],
          required: true,
          description: 'Global ID of the root namespace to update.'

        def resolve(namespace_id:, action:, domain_setting_type:, domains:)
          namespace = authorized_find!(id: namespace_id)

          # Self-managed and Dedicated use the instance list, so a group list would never apply.
          if web_search?(domain_setting_type) && !::Gitlab::Saas.feature_available?(:gitlab_com_subscriptions)
            raise_resource_not_available_error!
          end

          domains = normalize_domains(domains, domain_setting_type)

          validation_error = validate_domains(action, domains)
          return validation_error if validation_error

          ::Ai::NamespaceSetting.insert_missing_for(namespace)

          update_domain_list(namespace.ai_settings, action, domain_setting_type, domains) do
            audit_web_search_change(namespace) if web_search?(domain_setting_type)
          end
        end

        private

        def audit_web_search_change(namespace)
          ::Namespaces::AiNamespaceSettingChangesAuditor.new(current_user, namespace.ai_settings, namespace).execute
        end
      end
    end
  end
end

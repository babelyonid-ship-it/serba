# frozen_string_literal: true

module Mutations
  module Ai
    module DomainSettings
      class InstanceUpdate < Base
        graphql_name 'AiDomainSettingsInstanceUpdate'
        description 'Adds or removes domains from an AI domain list: the network access allowlist or denylist ' \
          'for flows running in a sandboxed environment, or the GitLab Duo web search denylist.'

        authorize_granular_token permissions: :update_ai_domain_settings,
          boundary: :instance, boundary_type: :instance

        def resolve(action:, domain_setting_type:, domains:)
          return raise_resource_not_available_error! unless current_user&.can_admin_all_resources?

          if web_search?(domain_setting_type) && !Ability.allowed?(current_user, :update_duo_core_setting)
            return raise_resource_not_available_error!
          end

          domains = normalize_domains(domains, domain_setting_type)

          validation_error = validate_domains(action, domains)
          return validation_error if validation_error

          ai_settings = ::Ai::Setting.for_organization(::Current.organization)

          update_domain_list(ai_settings, action, domain_setting_type, domains) do
            ::Ai::DuoSettings::ChangesAuditor.new(current_user, ai_settings).execute if web_search?(domain_setting_type)
          end
        end
      end
    end
  end
end

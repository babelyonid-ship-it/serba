# frozen_string_literal: true

module Authn
  module OauthApplications
    # Audits the attributes an update of an OAuth application changed. Build it before the update, so that it
    # records the previous values, and call #execute once the update saved. Changes to the declared set of
    # granular scopes are audited by Authz::OauthApplicationGranularScopes::DeclareService.
    class AuditUpdateService
      # Never the secret
      AUDITED_ATTRIBUTES = %w[name redirect_uri scopes confidential trusted device_code_enabled].freeze

      def initialize(application, current_user:)
        @application = application
        @current_user = current_user
        @previous_values = audited_values
      end

      def execute
        changes = attribute_changes
        return if changes.empty?

        ::Gitlab::Audit::Auditor.audit(
          name: 'oauth_application_updated',
          author: current_user,
          # Instance applications have no owner, and an audit event needs a user, group or project scope
          scope: application.owner || current_user,
          target: application,
          message: 'OAuth application updated',
          additional_details: {
            application_name: application.name,
            application_id: application.id,
            scopes: application.scopes.to_a,
            redirect_uri: application.redirect_uri.to_s[0, 100],
            changes: changes
          }
        )
      end

      private

      attr_reader :application, :current_user, :previous_values

      def attribute_changes
        audited_values.each_with_object({}) do |(attribute, value), changes|
          previous_value = previous_values[attribute]
          next if previous_value == value

          changes[attribute.to_sym] = { from: previous_value, to: value }
        end
      end

      def audited_values
        values = application.attributes.slice(*AUDITED_ATTRIBUTES)
        values['scopes'] = application.scopes.to_a.sort

        values
      end
    end
  end
end

# frozen_string_literal: true

module Ai
  module AmazonQ
    class UpdateService < BaseService
      def execute
        return availability_param_error if availability_param_error

        success = update_settings
        return ServiceResponse.error(message: application_settings.errors.full_messages.to_sentence) unless success

        create_audit_event(ai_settings: ai_settings, audit_availability: true, audit_ai_settings: false)
        result =
          if Ai::AmazonQ.should_block_service_account?(availability: params[:availability])
            Ai::AmazonQ.ensure_service_account_blocked!(
              current_user: user, service_account: ai_settings.amazon_q_service_account_user
            )
          else
            Ai::AmazonQ.ensure_service_account_unblocked!(
              current_user: user, service_account: ai_settings.amazon_q_service_account_user
            )
          end

        return result unless result.success?

        ServiceResponse.success
      end

      private

      def ai_settings
        Ai::Setting.for_organization(organization)
      end
      strong_memoize_attr :ai_settings

      def update_settings
        ApplicationSettings::UpdateService.new(
          application_settings,
          user,
          { duo_availability: params[:availability] }
        ).execute

        update_integration(params, ai_settings: ai_settings)
      end
    end
  end
end

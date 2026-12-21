# frozen_string_literal: true

module Authn
  module OauthApplications
    # Updates an application and, when the params carry granular_scopes, replaces its declared set in the same
    # transaction. DeclareService authorizes the set itself.
    class UpdateService
      InsideTransactionError = Class.new(StandardError)

      # @note A nil params[:granular_scopes] keeps the declared set; an empty array clears it
      def initialize(application, current_user:, params:, access_token: nil)
        @application = application
        @current_user = current_user
        @params = params.except(:granular_scopes)
        @granular_scope_inputs = params[:granular_scopes]
        @access_token = access_token
      end

      def execute
        # A joined transaction would swallow the ActiveRecord::Rollback that undoes a refused set
        raise InsideTransactionError if granular_scope_inputs && ::ApplicationRecord.inside_transaction?

        return forbidden_error unless Ability.allowed?(current_user, :update_oauth_application, application)
        return blank_scopes_error if changes_scopes? && scoped? && !keeps_scopes?

        declaration = nil
        audit = AuditUpdateService.new(application, current_user: current_user)

        # One transaction so that a refused set leaves the attributes unchanged as well
        Authn::OauthApplication.transaction do
          next unless application.update(params)
          next unless declare?

          declaration = declare_granular_scopes
          next if declaration.success?

          application.errors.add(:base, declaration.message)
          raise ActiveRecord::Rollback
        end

        return error(declaration&.error? ? declaration.reason : :invalid, declaration) if application.errors.any?

        audit.execute

        ServiceResponse.success(payload: { application: application, declaration: declaration })
      end

      private

      attr_reader :application, :current_user, :params, :granular_scope_inputs, :access_token

      # @note With the flag off the params carry neither key, so a rename leaves the scopes as they are
      def changes_scopes?
        params.key?(:scopes) || !granular_scope_inputs.nil?
      end

      # @note Applications created before scopes were required have none, and renaming one must keep working.
      #   The granular marker counts: dropping it would leave scopes empty, which lets an application request all.
      def scoped?
        application.scopes.to_a.any?
      end

      # @note Legacy scopes and a declared set are each optional, but an application needs one of them
      def keeps_scopes?
        legacy_scopes(params.key?(:scopes) ? params[:scopes] : application.scopes.to_s).any? ||
          keeps_granular_scopes?
      end

      def legacy_scopes(scopes)
        Array(scopes).join(' ').split - [::Gitlab::Auth::GRANULAR_SCOPE.to_s]
      end

      def keeps_granular_scopes?
        granular_scope_inputs.nil? ? application.granular? : granular_scope_inputs.any?
      end

      def declare?
        return false if granular_scope_inputs.nil?

        # Clearing a set that is already empty changes nothing, so a legacy application saves without it
        granular_scope_inputs.any? || application.granular?
      end

      def declare_granular_scopes
        ::Authz::OauthApplicationGranularScopes::DeclareService.new(
          current_user: current_user, application: application, inputs: granular_scope_inputs,
          access_token: access_token
        ).execute
      end

      def blank_scopes_error
        # Assigned so that the form re-renders with what was entered, next to any other invalid attribute
        application.assign_attributes(params)
        application.validate
        application.errors.add(:base, _("Scopes can't be blank"))

        error(:blank_scopes)
      end

      def forbidden_error
        application.errors.add(:base, s_('OAuthApplication|You are not allowed to update this application.'))

        error(:forbidden)
      end

      def error(reason, declaration = nil)
        ServiceResponse.error(
          message: application.errors.full_messages.to_sentence, reason: reason,
          payload: { application: application, declaration: declaration }
        )
      end
    end
  end
end

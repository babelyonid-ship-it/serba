# frozen_string_literal: true

module Authn
  module Applications
    class UpdateService
      IMMUTABLE_ATTRIBUTES = %i[redirect_uri confidential].freeze

      attr_reader :current_user, :application, :params

      # The DeclareService response, nil when the update declared nothing
      attr_reader :declaration

      # @note A nil params[:granular_scopes] keeps the declared set; an empty array clears it
      def initialize(current_user, application, params, access_token: nil)
        @current_user = current_user
        @application = application
        @params = params
        @access_token = access_token
      end

      def execute
        return error_response unless authorized?

        response = ::Authn::OauthApplications::UpdateService.new(
          application, current_user: current_user, params: params.symbolize_keys.except(*IMMUTABLE_ATTRIBUTES),
          access_token: access_token
        ).execute
        @declaration = response.payload[:declaration]

        application
      end

      private

      attr_reader :access_token

      def authorized?
        Ability.allowed?(current_user, :update_oauth_application, application)
      end

      def error_response
        application.errors.add(:base, 'Not authorized')
        application
      end
    end
  end
end

# frozen_string_literal: true

module EE
  module Resolvers
    module ProjectsResolver
      extend ActiveSupport::Concern
      extend ::Gitlab::Utils::Override

      prepended do
        argument :include_hidden, GraphQL::Types::Boolean,
          required: false,
          description: 'Include hidden projects.'

        argument :duo_licensed_feature, ::Types::Ai::DuoLicensedFeatureEnum,
          required: false,
          experiment: { milestone: '18.11' },
          description: "Include only projects eligible for the specified GitLab Duo licensed feature. " \
            "Results are automatically filtered to projects where the user has the Maintainer or Owner role."
      end

      class_methods do
        extend ::Gitlab::Utils::Override

        override :preload_for_authorization
        def preload_for_authorization(projects, current_user)
          super

          ::Preloaders::UserMemberRolesInProjectsPreloader.new(projects: projects, user: current_user).execute
        end
      end

      private

      override :finder_params
      def finder_params(args)
        super
          .merge(
            args.slice(
              :include_hidden,
              :duo_licensed_feature
            )
          )
          .merge(filter_expired_saml_session_projects: true)
      end
    end
  end
end

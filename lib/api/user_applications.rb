# frozen_string_literal: true

module API
  # User applications API
  class UserApplications < ::API::Base
    helpers ::API::Helpers::Authz::GranularScopesHelpers

    USER_APPLICATION_ACCESS_VALUES = ::Authz::GranularScopes::UserApplicationBoundaryRule::ALLOWED_ACCESS
      .map(&:to_s).freeze

    helpers do
      def granular_scopes_present_options(application, declaration)
        options = { warnings: declaration&.payload&.dig(:warnings) }
        return options unless Feature.enabled?(:granular_oauth_tokens, current_user)

        application.preload_granular_scopes
        options.merge(with_granular_scopes: true,
          project_ids_by_namespace_id: project_ids_by_namespace_id_for([application]))
      end
    end

    before do
      authenticate!
    end

    feature_category :system_access

    resource :user do
      resource :applications do
        desc 'Create an application' do
          detail 'Creates a new OAuth application for the authenticated user. ' \
            'This feature was introduced in GitLab 19.0. Declaring granular scopes records the fine-grained ' \
            'permissions of the application. GitLab creates the application and stores this set in one step. If ' \
            'GitLab rejects the set, it does not create the application. The `granular_scopes` parameter requires ' \
            'the `granular_oauth_tokens` feature flag.'
          success code: 201, model: Entities::ApplicationWithSecret
          failure [
            { code: 400, message: 'Bad request' },
            { code: 401, message: 'Unauthorized' },
            { code: 403, message: 'Forbidden' },
            { code: 404, message: 'Not found' }
          ]
          tags ['applications']
        end
        params do
          requires :name, type: String, desc: 'Name of the application.', documentation: { example: 'MyApplication' }
          requires :redirect_uri, type: String, desc: 'Redirect URI of the application.', documentation: { example: 'https://redirect.uri' }
          requires :scopes, type: String,
            desc: 'Scopes available to the application. Separate multiple scopes with a space.',
            allow_blank: false

          optional :confidential,
            type: Boolean,
            default: true,
            desc: 'If `true`, the application can securely store client credentials, such as the client secret. ' \
              'Non-confidential applications (such as native mobile apps and Single Page Apps) might expose ' \
              'client credentials.'
          use :granular_scope_params, access_values: USER_APPLICATION_ACCESS_VALUES
        end
        route_setting :authorization, permissions: :create_oauth_application, boundary_type: :user
        post do
          # granular_scopes is nil when not sent and [] when sent empty, which declares an empty set
          create_params = declared_params(include_missing: false)
          service = ::Applications::CreateService.new(
            current_user,
            request,
            create_params.merge(owner: current_user, organization: Current.organization),
            access_token: access_token
          )
          application = service.execute
          declaration = service.declaration

          render_granular_scopes_declaration_error!(declaration) if declaration&.error?
          render_validation_error!(application) unless application.persisted?

          present application, with: Entities::ApplicationWithSecret,
            **granular_scopes_present_options(application, declaration)
        end

        desc 'List all applications' do
          detail 'Lists all applications owned by the authenticated user.'
          success Entities::Application
          is_array true
          failure [[401, 'Unauthorized'], [403, 'Forbidden']]
          tags ['applications']
        end
        route_setting :authorization, permissions: :read_oauth_application, boundary_type: :user
        get do
          present paginate(current_user.oauth_applications), with: Entities::Application
        end

        desc 'Retrieve an application' do
          detail 'Retrieves details of a specific application owned by the authenticated user.'
          success Entities::Application
          failure [
            { code: 400, message: 'Bad request' },
            { code: 401, message: 'Unauthorized' },
            { code: 403, message: 'Forbidden' },
            { code: 404, message: 'Not found' }
          ]
          tags ['applications']
        end
        params do
          requires :id, type: Integer, desc: 'ID of the application. Differs from `application_id`.'
        end
        route_setting :authorization, permissions: :read_oauth_application, boundary_type: :user
        get ':id' do
          application = current_user.oauth_applications.find_by_id(params[:id])
          break not_found!('Application') unless application

          authorize! :read_oauth_application, application

          present application, with: Entities::Application
        end

        desc 'Delete an application' do
          detail 'Deletes a specified application owned by the authenticated user.'
          success code: 204
          failure [
            { code: 400, message: 'Bad request' },
            { code: 401, message: 'Unauthorized' },
            { code: 403, message: 'Forbidden' },
            { code: 404, message: 'Not found' }
          ]
          tags ['applications']
        end
        params do
          requires :id, type: Integer, desc: 'ID of the application. Differs from `application_id`.'
        end
        route_setting :authorization, permissions: :delete_oauth_application, boundary_type: :user
        delete ':id' do
          application = current_user.oauth_applications.find_by_id(params[:id])
          break not_found!('Application') unless application

          authorize! :delete_oauth_application, application

          result = ::Authn::Applications::DestroyService.new(
            current_user,
            request,
            application
          ).execute

          if result.destroyed?
            no_content!
          else
            render_validation_error!(result)
          end
        end

        desc 'Update an application' do
          detail 'Updates an existing application owned by the authenticated user. Declaring granular scopes ' \
            'replaces the fine-grained permissions of the application, and an empty array removes them. GitLab ' \
            'updates the application and stores this set in one step. If GitLab rejects the set, it does not ' \
            'update the application. When an application that already declared a set gets a different one, GitLab ' \
            'revokes the consent that users gave to the application, together with their access tokens and ' \
            'authorization codes. The revocation runs in the background after GitLab responds to the request. The ' \
            '`granular_scopes` parameter requires the `granular_oauth_tokens` feature flag.'
          success Entities::Application
          failure [
            { code: 400, message: 'Bad request' },
            { code: 401, message: 'Unauthorized' },
            { code: 403, message: 'Forbidden' },
            { code: 404, message: 'Not found' }
          ]
          tags ['applications']
        end
        params do
          requires :id, type: Integer, desc: 'ID of the application. Differs from `application_id`.'
          optional :name, type: String, desc: 'Name of the application.'
          optional :scopes, type: String,
            desc: 'Scopes available to the application. Separate multiple scopes with a space.',
            allow_blank: false
          use :granular_scope_params, access_values: USER_APPLICATION_ACCESS_VALUES
        end
        route_setting :authorization, permissions: :update_oauth_application, boundary_type: :user
        put ':id' do
          application = current_user.oauth_applications.find_by_id(params[:id])
          break not_found!('Application') unless application

          authorize! :update_oauth_application, application

          # granular_scopes is nil when not sent, which keeps the declared set, and [] when sent empty
          update_params = declared_params(include_missing: false).except(:id)

          service = ::Authn::Applications::UpdateService.new(
            current_user,
            application,
            update_params,
            access_token: access_token
          )
          application = service.execute
          declaration = service.declaration

          render_granular_scopes_declaration_error!(declaration) if declaration&.error?
          render_validation_error!(application) unless application.errors.empty?

          present application, with: Entities::Application,
            **granular_scopes_present_options(application, declaration)
        end
      end
    end
  end
end

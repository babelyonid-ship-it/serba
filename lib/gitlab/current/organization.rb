# frozen_string_literal: true

module Gitlab
  module Current
    class Organization
      include Gitlab::Utils::StrongMemoize

      HTTP_HEADER = "X-GitLab-Organization-ID"

      UnknownOrganizationError = Class.new(ActiveRecord::RecordNotFound)

      attr_reader :params

      def initialize(params: {}, user: nil, rack_env: nil)
        @params = params
        @user_or_proc = user
        @rack_env = rack_env
        @headers = rack_env ? Rack::Proxy.extract_http_request_headers(rack_env) : nil
      end

      def organization
        if from_request
          log_header_without_membership
          return from_request
        end

        # Falling back would let a mistyped ID act on the user's own organization.
        raise UnknownOrganizationError, "#{HTTP_HEADER} matches no organization" if header_organization_id.present?

        from_user || fallback_organization
      end

      # The Organization named by the request's path, namespace, or header, if any.
      def from_request
        from_params || from_headers
      end
      strong_memoize_attr :from_request

      def from_params
        from_group_params || from_organization_params || from_repository_params || from_snippet_params
      end

      def from_headers
        return unless header_organization_id.to_i > 0

        ::Organizations::Organization.find_by_id_with_isolation_record(header_organization_id)
      end
      strong_memoize_attr :from_headers

      # The Organization owning the repository named by the URL on git-over-HTTP
      # routes (/group/sub/project.git/...): resolved via the top-level namespace
      # in the path, or via the snippet record for personal snippet repositories,
      # whose paths carry no namespace.
      def from_repository_params
        path = params[:repository_path]
        return if path.blank?

        snippet_id = Gitlab::RepoPath.personal_snippet_id(path)

        return ::Organizations::Organization.find_by_personal_snippet_id_with_isolation_record(snippet_id) if snippet_id

        namespace_path = Gitlab::RepoPath.top_level_namespace_path(path)
        return unless namespace_path

        ::Organizations::Organization.find_by_namespace_path_with_isolation_record(namespace_path)
      end
      strong_memoize_attr :from_repository_params

      # The Organization owning the personal snippet that a snippet controller passes once the user can read it.
      def from_snippet_params
        snippet_id = params[:snippet_id]
        return if snippet_id.blank?

        ::Organizations::Organization.find_by_personal_snippet_id_with_isolation_record(snippet_id)
      end
      strong_memoize_attr :from_snippet_params

      # The Organization named by the URL's /o/:organization_path segment, if any.
      def from_organization_params
        path = params[:organization_path]
        return if path.blank?

        ::Organizations::Organization.find_by_path_with_isolation_record(path)
      end
      strong_memoize_attr :from_organization_params

      def from_user
        return unless user

        ::Organizations::Organization.find_by_id_with_isolation_record(user.organization_id)
      end

      def user
        return @user if defined?(@user)

        @user = @user_or_proc.respond_to?(:call) ? @user_or_proc.call : @user_or_proc
      end

      private

      attr_reader :headers

      def header_organization_id
        headers[HTTP_HEADER] if headers
      end

      # @todo Remove once https://gitlab.com/gitlab-org/gitlab/-/issues/643147 decides whether to refuse these headers.
      # @note A user who reaches an organization only through a group share has no organization_users row.
      def log_header_without_membership
        return if from_params
        return unless Feature.enabled?(:log_organization_header_without_membership, Feature.current_request)
        # The Grape hook can pass a DeployToken, whose id is not a user_id.
        return unless user.is_a?(::User)
        return if from_headers.id == user.organization_id
        return if ::Organizations::OrganizationUser.member?(from_headers, user)

        Gitlab::AppJsonLogger.info(
          Labkit::Fields::CLASS_NAME => self.class.name,
          message: "#{HTTP_HEADER} names an organization the user is not a member of",
          Labkit::Fields::GL_ORGANIZATION_ID => from_headers.id,
          Labkit::Fields::GL_USER_ID => user.id,
          Labkit::Fields::HTTP_URL => url_without_query_string
        )
      end
      strong_memoize_attr :log_header_without_membership

      def url_without_query_string
        request = Rack::Request.new(@rack_env)
        request.base_url + request.path
      end

      def from_group_params
        path = params[:namespace_id] || params[:group_id]
        path ||= params[:id] if params[:controller] == 'groups'

        return if path.blank?

        ::Organizations::Organization.find_by_namespace_path_with_isolation_record(path)
      end
      strong_memoize_attr :from_group_params

      def fallback_organization
        Gitlab::Organizations::FallbackOrganizationTracker.enable

        ::Organizations::Organization.default_organization
      end
    end
  end
end

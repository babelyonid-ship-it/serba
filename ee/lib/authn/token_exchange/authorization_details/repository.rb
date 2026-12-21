# frozen_string_literal: true

module Authn
  module TokenExchange
    module AuthorizationDetails
      # The authorization_details claim of a gitlab-repositories token.
      module Repository
        # @note Returns nil until the repository has a repository_uuid, which the endpoint refuses.
        # @note The repository_uuid gitway assigns picks the repository. gl_project_path, the project's
        #   full path, which Rails also sends Gitaly as the project repository's gl_project_path, only lets
        #   gitway refuse a clone URL that names another repository. The entry never carries a project ID,
        #   storage or disk path.
        # @see Gitlab::GitEgressLimit.for_project for egress_limit, which is left out when the plan has no limit
        def self.build(project, actions)
          repository_uuid = project.project_repository&.repository_uuid
          return unless repository_uuid

          details = {
            type: 'gitlab_repository',
            actions: actions,
            repository_uuid: repository_uuid,
            gl_project_path: project.full_path,
            # The repository's, not the caller's: gitway meters usage and counts egress against it.
            root_namespace_id: project.root_namespace.id
          }
          egress_limit = ::Gitlab::GitEgressLimit.for_project(project)
          details[:egress_limit] = egress_limit if egress_limit

          details
        end
      end
    end
  end
end

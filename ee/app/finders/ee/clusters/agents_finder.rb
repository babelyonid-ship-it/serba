# frozen_string_literal: true

module EE
  # Clusters::AgentsFinder
  #
  # Extends Clusters::AgentsFinder
  #
  # Added arguments:
  #   params:
  #     has_vulnerabilities: boolean
  #
  module Clusters
    module AgentsFinder
      extend ::Gitlab::Utils::Override

      private

      override :filter_clusters

      def filter_clusters(agents)
        filtered_agents = super
        unless params[:has_vulnerabilities].nil?
          filtered_agents = filtered_agents.has_vulnerabilities(params[:has_vulnerabilities])
        end

        # TODO: clusterAgent.hasRemoteDevelopmentAgentConfig GraphQL is deprecated - remove in 17.10 - https://gitlab.com/gitlab-org/gitlab/-/issues/480769
        if !params[:has_workspaces_agent_config].nil? || !params[:has_remote_development_agent_config].nil?
          has_config =
            params[:has_workspaces_agent_config] == true || params[:has_remote_development_agent_config] == true
          case has_config
          when true
            filtered_agents = filtered_agents.with_workspaces_agent_config
          when false
            filtered_agents = filtered_agents.without_workspaces_agent_config
          end
        end

        filtered_agents = filtered_agents.with_remote_development_enabled if params[:has_remote_development_enabled]

        filtered_agents
      end
    end
  end
end

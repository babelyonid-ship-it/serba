# frozen_string_literal: true

module Authn
  module TokenExchange
    module AuthorizationDetails
      # The authorization_details claim of a gitlab-gitregister token. Names the project by its global ID.
      module AgentTranscripts
        # @param project [Project]
        # @param actions [Array<String>]
        # @return [Hash]
        def self.build(project, actions)
          { type: 'gitlab_agent_transcripts', actions: actions, project: project.to_global_id.to_s }
        end
      end
    end
  end
end

# frozen_string_literal: true

module Resolvers
  module Ai
    module DuoWorkflows
      class WorkflowWorkflowLinksResolver < WorkflowLinksBaseResolver
        type Types::Ai::DuoWorkflows::WorkflowWorkflowLinkType.connection_type, null: true

        self.link_type_enum = Types::Ai::DuoWorkflows::WorkflowWorkflowLinkTypeEnum
        self.links_association = :workflow_links

        private

        def preloads
          { [:linked_workflow, :user] => [{ linked_workflow: :user }] }
        end
      end
    end
  end
end

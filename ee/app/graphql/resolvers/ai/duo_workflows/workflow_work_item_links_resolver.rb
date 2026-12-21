# frozen_string_literal: true

module Resolvers
  module Ai
    module DuoWorkflows
      class WorkflowWorkItemLinksResolver < WorkflowLinksBaseResolver
        type Types::Ai::DuoWorkflows::WorkflowWorkItemLinkType.connection_type, null: true

        self.link_type_enum = Types::Ai::DuoWorkflows::WorkItemLinkTypeEnum
        self.links_association = :work_item_links

        private

        def preloads
          { [:work_item, :author] => [{ work_item: :author }] }
        end
      end
    end
  end
end

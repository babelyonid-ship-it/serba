# frozen_string_literal: true

module Resolvers
  module Ai
    module DuoWorkflows
      class WorkflowNoteLinksResolver < WorkflowLinksBaseResolver
        extend ::Gitlab::Utils::Override

        type Types::Ai::DuoWorkflows::WorkflowNoteLinkType.connection_type, null: true

        self.link_type_enum = Types::Ai::DuoWorkflows::NoteLinkTypeEnum
        self.links_association = :note_links

        argument :exclude_session_events, GraphQL::Types::Boolean,
          required: false,
          default_value: false,
          description: 'Exclude links with the `SESSION_EVENT` link type, such as system notes the session caused.'

        private

        override :filter_links
        def filter_links(links, exclude_session_events:)
          exclude_session_events ? links.without_session_events : links
        end
      end
    end
  end
end

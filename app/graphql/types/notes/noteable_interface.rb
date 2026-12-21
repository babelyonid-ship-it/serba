# frozen_string_literal: true

module Types
  module Notes
    module NoteableInterface
      include Types::BaseInterface

      field :commenters, Types::UserType.connection_type, null: false, description: "All commenters on the noteable."
      field :discussions, Types::Notes::DiscussionType.connection_type, null: false,
        description: "All discussions on the noteable."
      field :notes, resolver: Resolvers::Noteable::NotesResolver, null: false,
        description: "All notes on this noteable."

      def self.resolve_type(object, _context)
        case object
        when Issue
          Types::IssueType
        when MergeRequest
          Types::MergeRequestType
        when Snippet
          Types::SnippetType
        when ::DesignManagement::Design
          Types::DesignManagement::DesignType
        when ::AlertManagement::Alert
          Types::AlertManagement::AlertType
        when WikiPage::Meta
          Types::Wikis::WikiPageType
        when ::Commit
          ::Types::Repositories::CommitType
        else
          raise "Unknown GraphQL type for #{object}"
        end
      end

      def commenters
        object.commenters(user: current_user)
      end
    end
  end
end

Types::Notes::NoteableInterface.prepend_mod_with('Types::Notes::NoteableInterface')

# frozen_string_literal: true

module Types
  module Tree
    module EntryType
      include Types::BaseInterface

      field :flat_path, GraphQL::Types::String, null: false,
        description: 'Flat path of the entry.'
      field :id, GraphQL::Types::ID, null: false,
        description: 'ID of the entry.'
      field :name, GraphQL::Types::String, null: false,
        description: 'Name of the entry.'
      field :path, GraphQL::Types::String, null: false,
        description: 'Path of the entry.'
      field :sha, GraphQL::Types::String, null: false,
        description: 'SHA of the entry.', method: :id
      field :type, Tree::TypeEnum, null: false,
        description: 'Type of tree entry.'
    end
  end
end

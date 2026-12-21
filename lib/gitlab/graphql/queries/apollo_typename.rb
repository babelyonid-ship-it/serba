# frozen_string_literal: true

module Gitlab
  module Graphql
    module Queries
      # Apollo Client adds `__typename` to every selection set except the operation's root
      # one, and the server counts those fields towards complexity. Scoring a `.graphql`
      # file as written undercounts, so add them first.
      module ApolloTypename
        TYPENAME = '__typename'

        def self.add_to(document)
          document.merge(definitions: document.definitions.map { |node| add_to_node(node) })
        end

        def self.add_to_node(node)
          return node unless node.respond_to?(:selections) && node.selections.any?

          selections = node.selections.map { |selection| add_to_node(selection) }

          unless node.is_a?(GraphQL::Language::Nodes::OperationDefinition) || selects_typename?(selections)
            selections += [GraphQL::Language::Nodes::Field.new(name: TYPENAME)]
          end

          node.merge(selections: selections)
        end
        private_class_method :add_to_node

        def self.selects_typename?(selections)
          selections.any? do |selection|
            selection.is_a?(GraphQL::Language::Nodes::Field) && selection.name == TYPENAME
          end
        end
        private_class_method :selects_typename?
      end
    end
  end
end

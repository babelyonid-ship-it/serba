# frozen_string_literal: true

require 'fast_spec_helper'
require 'graphql'

RSpec.describe Gitlab::Graphql::Queries::ApolloTypename, feature_category: :api do
  describe '.add_to' do
    def typenamed(query)
      described_class.add_to(GraphQL.parse(query)).to_query_string.squish
    end

    it 'adds __typename to every selection set except the operation root' do
      expect(typenamed(<<~GRAPHQL)).to eq(<<~GRAPHQL.squish)
        query { project(fullPath: "a") { id issues { nodes { id } } } }
      GRAPHQL
        query { project(fullPath: "a") { id issues { nodes { id __typename } __typename } __typename } }
      GRAPHQL
    end

    it 'adds __typename to inline fragments and fragment definitions' do
      expect(typenamed(<<~GRAPHQL)).to eq(<<~GRAPHQL.squish)
        query { node { ... on Issue { id } ...F } }
        fragment F on Issue { title }
      GRAPHQL
        query { node { ... on Issue { id __typename } ...F __typename } }
        fragment F on Issue { title __typename }
      GRAPHQL
    end

    it 'does not add a second __typename, even next to an aliased one' do
      expect(typenamed(<<~GRAPHQL)).to eq(<<~GRAPHQL.squish)
        query { a { __typename } b { kind: __typename } }
      GRAPHQL
        query { a { __typename } b { kind: __typename } }
      GRAPHQL
    end

    it 'leaves leaf fields alone' do
      expect(typenamed('query { currentUser { id } }')).to eq('query { currentUser { id __typename } }')
    end
  end
end

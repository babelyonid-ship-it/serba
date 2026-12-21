# frozen_string_literal: true

# Helpers to measure a GraphQL query's complexity the way the server computes it in
# production.
#
# Apollo Client injects `__typename` into every selection set at runtime, and the server
# counts those fields towards query complexity. Measuring the raw `.graphql` document text
# under-counts and can hide real complexity breaches, so these helpers inject `__typename`
# before measuring.
module GraphqlQueryComplexityHelper
  # Parses a query, injects `__typename`, and returns its complexity as the server sees it.
  def query_complexity_with_typename(query_text, variables)
    document = Gitlab::Graphql::Queries::ApolloTypename.add_to(GraphQL.parse(query_text))
    query = GraphQL::Query.new(GitlabSchema, document: document, variables: variables)
    GraphQL::Analysis.analyze_query(query, [GraphQL::Analysis::QueryComplexity]).first
  end
end

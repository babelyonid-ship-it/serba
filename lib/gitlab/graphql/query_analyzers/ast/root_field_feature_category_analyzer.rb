# frozen_string_literal: true

module Gitlab
  module Graphql
    module QueryAnalyzers
      module AST
        # Collects the feature categories declared by the root fields an operation selects.
        # graphql-ruby docs on AST Analyzers: https://graphql-ruby.org/queries/ast_analysis.html
        class RootFieldFeatureCategoryAnalyzer < GraphQL::Analysis::AST::Analyzer
          def initialize(query)
            super

            @feature_categories = Set.new
          end

          def on_enter_field(_node, _parent, visitor)
            # Root fields inside fragments also have a response path of one.
            return if visitor.skipping? || visitor.response_path.size != 1

            feature_category = visitor.field_definition.try(:feature_category)
            @feature_categories << feature_category if feature_category
          end

          # @return [String, nil] the distinct categories, sorted and comma-separated
          def result
            @feature_categories.sort.join(',').presence
          end
        end
      end
    end
  end
end

# frozen_string_literal: true

module Search
  module Elastic
    class SnippetQueryBuilder < QueryBuilder
      extend ::Gitlab::Utils::Override

      DOC_TYPE = 'snippet'
      FIELDS = %w[title description].freeze

      QUERY_COMPONENTS = {
        ::Search::Elastic::Filters => %i[by_type by_snippet_access],
        ::Search::Elastic::Formats => %i[source_fields size]
      }.freeze

      private

      override :extra_options
      def extra_options
        { doc_type: DOC_TYPE }
      end

      override :prepare_options
      def prepare_options
        options[:fields] = FIELDS
      end

      override :build_initial_query_hash
      def build_initial_query_hash
        ::Search::Elastic::Queries.by_full_text(query: query, options: options)
      end
    end
  end
end

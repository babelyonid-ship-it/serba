# frozen_string_literal: true

module Search
  # Encodes the "did this search return anything" signal for the `perform_search`
  # event. Shared so every surface (web, API, and any future GraphQL caller)
  # encodes it identically and a single Snowflake expression works across all of them.
  module ZeroResultSignal
    class << self
      # @note `{}` on page 2+ or when abuse-blocked (no search ran), since neither is a
      #   zero-result search. `blank?` is used rather than a count because the caller
      #   already loaded the page. A custom property, not the built-in `value` slot:
      #   `value` already carries the requested page number (see perform_search.yml).
      def properties(objects, page: nil, abuse_detected: false)
        return {} if page.to_i > 1 || abuse_detected

        { zero_result: objects.blank? ? 1 : 0 }
      end
    end
  end
end

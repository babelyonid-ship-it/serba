# frozen_string_literal: true

module ArtifactRegistry
  # The filter arguments of the Artifact Registry package, image, version and manifest lists. Each
  # argument resolves under the client keyword of the same name, so a resolver forwards them unchanged.
  module FiltersLists
    extend ActiveSupport::Concern

    SEARCH_MAX_BYTES = 255
    SEARCH_RULES = 'Every character matches literally. ' \
      "Takes 1 to #{SEARCH_MAX_BYTES} bytes of UTF-8 with no ASCII control character.".freeze
    ARTIFACT_FILTER_REFUSAL = 'Returns a top-level error on a repository whose `artifactFilters` does not ' \
      'list the filter.'

    # Refuses what Artifact Registry would answer 400 for, so a bad search never reaches it.
    class TermValidator < GraphQL::Schema::Validator
      CONTROL_CHARACTER = /[\x00-\x1f\x7f]/

      # @param _object [Object, nil] the object whose field the argument is resolved for
      # @param _context [GraphQL::Query::Context]
      # @param value [String, nil] the search the client sent
      # @return [String, nil] the error message, or nil when the search is valid
      def validate(_object, _context, value)
        return if value.nil? || valid_search?(value)

        "%{validated} must be 1 to #{SEARCH_MAX_BYTES} bytes of valid UTF-8 with no ASCII control character"
      end

      private

      # @note Reads the bytes Artifact Registry receives as UTF-8, whatever encoding the String is tagged with.
      # @param value [String]
      # @return [Boolean]
      def valid_search?(value)
        text = value.b.force_encoding(Encoding::UTF_8)

        text.valid_encoding? && text.bytesize.between?(1, SEARCH_MAX_BYTES) && !text.match?(CONTROL_CHARACTER)
      end
    end

    # GraphQL::Types::BigInt passes numeric variables through, including floats.
    class SizeValidator < GraphQL::Schema::Validator
      def validate(_object, _context, value)
        return if value.nil?
        return '%{validated} must be an integer' unless value.is_a?(Integer)

        '%{validated} must be greater than or equal to 0' if value < 0
      end
    end

    # Registered on the field, because an argument validator sees only its own value.
    class SizeRangeValidator < GraphQL::Schema::Validator
      def validate(_object, _context, value)
        size_min = value[:size_min]
        size_max = value[:size_max]

        'sizeMin must not be greater than sizeMax' if size_min && size_max && size_min > size_max
      end
    end

    private

    # @raise [Gitlab::Graphql::Errors::ArgumentError] for a filter outside allowed, which the client would refuse
    def refuse_unlisted_artifact_filters!(allowed, filters)
      refused = ::ArtifactRegistry::Formats.refused_artifact_filter(allowed, filters)
      return unless refused

      argument = self.class.arguments.each_value.find { |definition| definition.keyword == refused }

      raise ::Gitlab::Graphql::Errors::ArgumentError, "#{argument.graphql_name} is not accepted on this repository"
    end

    class_methods do
      def accepts_artifact_filters(noun:, milestone:, size:, search_milestone: milestone)
        refusal = ARTIFACT_FILTER_REFUSAL

        argument :search, GraphQL::Types::String,
          required: false,
          experiment: { milestone: search_milestone },
          validates: { TermValidator => {} },
          description: "Return only #{noun} whose name contains the term, ignoring case. #{SEARCH_RULES} #{refusal}"

        argument :created_after, ::Types::TimeType,
          required: false,
          experiment: { milestone: milestone },
          description: "Return only #{noun} published at or after the timestamp. #{refusal}"

        argument :created_before, ::Types::TimeType,
          required: false,
          experiment: { milestone: milestone },
          description: "Return only #{noun} published at or before the timestamp. #{refusal}"

        argument :last_downloaded_before, ::Types::TimeType,
          required: false,
          experiment: { milestone: milestone },
          description: "Return only #{noun} last downloaded before the timestamp, or published before it " \
            "and never downloaded. #{refusal}"

        return unless size

        argument :size_min, GraphQL::Types::BigInt,
          required: false,
          experiment: { milestone: milestone },
          validates: { SizeValidator => {} },
          description: "Return only #{noun} of at least this many bytes. " \
            "Must not be negative or greater than `sizeMax`. #{refusal}"

        argument :size_max, GraphQL::Types::BigInt,
          required: false,
          experiment: { milestone: milestone },
          validates: { SizeValidator => {} },
          description: "Return only #{noun} of at most this many bytes. Must not be negative. #{refusal}"

        validates SizeRangeValidator => {}

        nil
      end

      def accepts_list_filters(noun:, milestone:, search:)
        argument :created_after, ::Types::TimeType,
          required: false,
          experiment: { milestone: milestone },
          description: "#{noun.capitalize} published at or after the timestamp."

        argument :created_before, ::Types::TimeType,
          required: false,
          experiment: { milestone: milestone },
          description: "#{noun.capitalize} published at or before the timestamp."

        return unless search

        argument :search, GraphQL::Types::String,
          required: false,
          experiment: { milestone: milestone },
          validates: { TermValidator => {} },
          description: "Search the version strings for this text, ignoring case. #{SEARCH_RULES} " \
            'Artifact Registry refuses it on a remote repository.'

        nil
      end
    end
  end
end

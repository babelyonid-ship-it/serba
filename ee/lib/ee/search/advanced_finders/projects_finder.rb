# frozen_string_literal: true

# Elasticsearch filters, PostgreSQL sorts: the index stores name and path as analysed
# text and cannot sort on them. Sorting the re-hydrated relation is only sound for a
# complete match set, so a truncated or empty one falls back instead.
module EE
  module Search
    module AdvancedFinders
      module ProjectsFinder
        extend ActiveSupport::Concern
        extend ::Gitlab::Utils::Override
        include ::Gitlab::Utils::StrongMemoize

        # PostgreSQL re-applies every filter, so one Elasticsearch ignores only widens the hit set.
        # last_activity_* is absent because activity bumps it with touch_all, which skips reindexing.
        ALLOWED_ES_FILTERS = %i[
          active
          archived
          language_name
          non_archived
          non_public
          search
          visibility_level
        ].freeze

        # Read by this finder or applied by PostgreSQL after narrowing, so never a reason to decline.
        CONTROL_KEYS = %i[sort search_namespaces filter_expired_saml_session_projects].freeze

        # ProjectsFinder defaults these, so counting their no-op values as filters would
        # keep every request on PostgreSQL.
        NO_OP_WHEN_FALSY = %i[
          imported
          non_public
          owned
          personal
          starred
          with_issues_enabled
          with_merge_requests_enabled
        ].freeze

        # Callers paginate the returned relation, so the match set is fetched up front.
        RESULT_LIMIT = 1_000

        ACTIVE_BACKFILL_MIGRATION = :backfill_active_on_projects

        SEARCH_FIELDS = %w[name_with_namespace^10 name^10 path^9 description].freeze
        ROUTE_SEARCH_FIELDS = %w[name^10 name_with_namespace^10 path^9 path_with_namespace description].freeze

        attr_reader :current_user, :params

        override :use_elasticsearch_finder?
        def use_elasticsearch_finder?
          advanced_search_available? &&
            searching? &&
            expressible_active? &&
            expressible_archived? &&
            anonymous_search_allowed? &&
            allowed_filters?
        end

        # @return [Array<Integer>, nil] project ids, or nil to fall back to PostgreSQL
        def execute
          result = search
          return unless result

          ids, total_count = result

          return if total_count > RESULT_LIMIT

          # No hits can mean the project is not indexed yet rather than absent, so let
          # PostgreSQL answer instead of treating an empty match set as authoritative.
          return if ids.empty?

          ids
        end

        private

        def search
          query = ::Search::Elastic::ProjectQueryBuilder.build(
            query: params[:search],
            options: search_options
          )

          ::Gitlab::Search::Client.execute_search(query: query, options: search_options) do |raw|
            mapper = ::Search::Elastic::ResponseMapper.new(raw, search_options)
            next if mapper.failed?
            # Trusting partial hits would silently drop projects, so a timeout is no answer.
            next if mapper.timed_out?

            [mapper.results.map { |hit| hit.dig(:_source, :id) }, mapper.total_count]
          end
        rescue ::Gitlab::Search::Client::ConnectionError,
          ::Gitlab::Search::Client::AuthorizationError,
          ::Elastic::TimeoutError,
          ::Elasticsearch::Transport::Transport::Error,
          ::Faraday::Error => e
          ::Gitlab::ErrorTracking.track_exception(e, class: self.class.name)

          nil
        end

        def search_options
          {
            current_user: current_user,
            klass: ::Project,
            search_level: :global,
            # Narrows the index's default field set, which also matches the namespace.
            fields: search_fields,
            page: 1,
            per_page: RESULT_LIMIT,
            # Only the id is read out of each hit, and RESULT_LIMIT hits is a large payload.
            source_fields: [:id],
            include_archived: include_archived?,
            restrict_to_membership: private_only?,
            active: params[:active],
            visibility_levels: visibility_levels,
            repository_languages: params[:language_name]
          }
        end
        strong_memoize_attr :search_options

        # @note non_public is what the API's membership filter becomes. PostgreSQL rebuilds
        #   the collection from authorized_projects either way, so this is here for reach:
        #   unrestricted, a common term exceeds RESULT_LIMIT and the finder declines.
        def private_only?
          params[:non_public].present?
        end

        def visibility_levels
          levels = params[:visibility_level]
          return if levels.blank?

          Array(levels).map(&:to_i)
        end

        def search_fields
          params[:search_namespaces].present? ? ROUTE_SEARCH_FIELDS : SEARCH_FIELDS
        end

        def searching?
          params[:search].present?
        end

        # @note by_search skips the term entirely for anonymous users while this ops flag is on,
        #   so serving it from Elasticsearch would re-enable a disabled search.
        def anonymous_search_allowed?
          return true if current_user.present?

          ::Feature.disabled?(:disable_anonymous_project_search, type: :ops) # rubocop:disable Gitlab/FeatureFlagWithoutActor -- mirrors Projects::SearchFilter, which has no actor for anonymous users
        end

        # @note Documents written before the backfill carry no active field, so a term
        #   filter on it would drop them. Decline until every document has one.
        def expressible_active?
          params[:active].nil? ||
            ::Elastic::DataMigrationService.migration_has_finished?(ACTIVE_BACKFILL_MIGRATION)
        end

        # @note by_archived can only include or exclude archived projects. ProjectsFinder's
        #   third state, 'only', has no equivalent, so it stays on PostgreSQL. non_archived is
        #   read first here too, because by_archived never reaches 'only' once it is set.
        def expressible_archived?
          return true if params[:non_archived]

          params[:archived] != 'only'
        end

        # @note The indexed archived field can disagree with PostgreSQL both ways: an archived project
        #   scheduled for deletion reads false (widens the hits), and an unarchived group's projects
        #   read true until GroupActiveStateWorker reindexes them (narrows). Mirrors by_archived.
        def include_archived?
          return false if params[:non_archived]
          return true unless params.key?(:archived) && !params[:archived].nil?

          ::Gitlab::Utils.to_boolean(params[:archived], default: false)
        end

        def allowed_filters?
          (constraining_params - allowed_es_filters).empty?
        end

        # @note Elasticsearch's membership can be narrower than authorized_projects, and a missed
        #   project cannot be added back. The flag turns this filter off without the whole finder.
        def allowed_es_filters
          return ALLOWED_ES_FILTERS if ::Feature.enabled?(:projects_advanced_finder_membership, current_user)

          ALLOWED_ES_FILTERS - [:non_public]
        end

        # @note params may be ActionController::Parameters, which is not Enumerable, so read
        #   each key rather than iterating pairs.
        def constraining_params
          params.keys.filter_map do |key|
            value = params[key]
            key = key.to_sym

            next if CONTROL_KEYS.include?(key)
            next if value.nil?
            next if NO_OP_WHEN_FALSY.include?(key) && !value

            key
          end
        end

        def advanced_search_available?
          ::Gitlab::CurrentSettings.elasticsearch_search? &&
            !::Gitlab::CurrentSettings.advanced_search_indexing_paused?
        end
      end
    end
  end
end

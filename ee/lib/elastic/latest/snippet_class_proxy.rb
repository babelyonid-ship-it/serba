# frozen_string_literal: true

module Elastic
  module Latest
    class SnippetClassProxy < ApplicationClassProxy
      def elastic_search(query, options: {})
        if ::Feature.enabled?(:search_snippets_use_query_builder, options[:current_user], type: :gitlab_com_derisk)
          return search(::Search::Elastic::SnippetQueryBuilder.build(query: query, options: options), options)
        end

        query_hash = basic_query_hash(%w[title description], query)
        query_hash = context.name(:snippet, :authorized) { filter(query_hash, options) }

        search(query_hash, options)
      end

      def es_type
        target.base_class.name.underscore
      end

      def preload_indexing_data(relation)
        relation.preload_for_indexing
      end

      private

      def filter(query_hash, options)
        user = options[:current_user]
        return query_hash if user&.can_read_all_resources?

        filter_conditions =
          filter_personal_snippets(user, options) +
          filter_project_snippets(user, options)

        query_hash[:query][:bool][:filter] << {
          bool: {
            _name: context.name,
            should: filter_conditions
          }
        }

        query_hash
      end

      def filter_personal_snippets(user, _options)
        filter_conditions = []

        filter_conditions << {
          bool: {
            _name: context.name(:personal),
            filter: [
              { terms: { visibility_level: Gitlab::VisibilityLevel.levels_for_user(user) } }
            ],
            must_not: { exists: { field: 'project_id' } }
          }
        }

        if user
          filter_conditions << {
            bool: {
              _name: context.name(:authored),
              filter: [
                { term: { author_id: { _name: context.name(:as_author), value: user.id } } }
              ],
              must_not: { exists: { field: 'project_id' } }
            }
          }
        end

        filter_conditions
      end

      def filter_project_snippets(user, _options)
        return [] unless Ability.allowed?(user, :read_cross_project)

        filter_conditions = []

        if user
          project_ids = user
            .authorized_projects(Gitlab::Access::GUEST)
            .filter_by_feature_visibility(:snippets, user)
            .pluck_primary_key

          filter_conditions << {
            bool: {
              _name: context.name(:membership, :id),
              must: [
                { terms: { project_id: project_ids } }
              ]
            }
          }
        end

        filter_conditions << visible_project_snippets_filter(user) if project_access_backfilled?

        filter_conditions
      end

      # @note Mirrors ProjectSnippetPolicy for non-members, except it does not exclude banned authors.
      # @todo Exclude banned authors: https://gitlab.com/gitlab-org/gitlab/-/work_items/637970
      def visible_project_snippets_filter(user)
        levels = Gitlab::VisibilityLevel.levels_for_user(user)

        {
          bool: {
            _name: context.name(:visible_project),
            filter: [
              { terms: { project_visibility_level: levels } },
              { terms: { visibility_level: levels } },
              { term: { snippets_access_level: ProjectFeature::ENABLED } }
            ]
          }
        }
      end

      def project_access_backfilled?
        ::Elastic::DataMigrationService.migration_has_finished?(:backfill_project_access_on_snippets)
      end
    end
  end
end

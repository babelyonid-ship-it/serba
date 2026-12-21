# frozen_string_literal: true

module Ai
  class ModelBoundary
    # The effective boundary of a level: the union of the blocks of every level from the top of its chain down to
    # the level itself. The chain is instance, root group, subgroups, project; GitLab.com has no instance level.
    class Chain
      include ::Gitlab::Utils::StrongMemoize

      Rule = Struct.new(:rule, :set_by, keyword_init: true)

      def self.for(level, saved: nil)
        new(level, saved: saved)
      end

      # A group or project, or INSTANCE_LEVEL, which is a symbol because the instance has no record of its own.
      attr_reader :level

      def initialize(level, saved: nil)
        @level = level
        @saved = saved
      end

      def own_boundary
        boundaries.find { |boundary| own?(boundary) } || ::Ai::ModelBoundary.build_for_level(@level)
      end
      strong_memoize_attr :own_boundary

      def boundaries
        rows = ::Ai::ModelBoundary
          .for_levels(namespace_ids: namespace_ids, project_id: project&.id, instance: instance_in_chain?)
        rows = rows.reject { |boundary| own?(boundary) } + [@saved] if @saved
        rows.sort_by { |boundary| position(boundary) }
      end
      strong_memoize_attr :boundaries

      def excluded_developer_countries
        union(:excluded_developer_countries, :country) { |country| { country: country } }
      end
      strong_memoize_attr :excluded_developer_countries

      def blocked_families
        union(:blocked_families, :family) { |family| { family: family } }
      end
      strong_memoize_attr :blocked_families

      def blocked_providers
        union(:blocked_providers, :provider) { |provider| { provider: provider } }
      end
      strong_memoize_attr :blocked_providers

      def blocked_models
        union(:blocked_models, :base_model) { |block| { base_model: block['base_model'], reason: block['reason'] } }
      end
      strong_memoize_attr :blocked_models

      def empty?
        [excluded_developer_countries, blocked_families, blocked_providers, blocked_models].all?(&:empty?)
      end

      def blocking_rule(base_model:, family:, developer_country:, providers:)
        rule, set_by = [
          [RULE_FAMILY, setters[:family][family]],
          [RULE_MODEL, setters[:base_model][base_model]],
          [RULE_PROVENANCE, provenance_setter(developer_country)],
          [RULE_PROVIDER, provider_setter(providers)]
        ].find { |_rule, setter| setter }

        Rule.new(rule: rule, set_by: set_by) if rule
      end

      private

      def instance_in_chain?
        !::Gitlab::Saas.feature_available?(:gitlab_com_subscriptions)
      end

      def project
        @level if @level.is_a?(::Project)
      end

      def namespace_ids
        namespace = project ? project.namespace : @level
        return [] unless namespace.is_a?(::Namespace)

        namespace.self_and_ancestor_ids(hierarchy_order: :desc)
      end
      strong_memoize_attr :namespace_ids

      def position(boundary)
        return -1 if boundary.instance_level?
        return namespace_ids.size if boundary.project_id

        namespace_ids.index(boundary.namespace_id)
      end

      def own?(boundary)
        case @level
        when ::Project then !boundary.instance_level? && boundary.project_id == @level.id
        when ::Namespace then !boundary.instance_level? && boundary.namespace_id == @level.id
        else boundary.instance_level?
        end
      end

      # @note When a parent and a child block the same thing the entry keeps the parent as its setter, because the
      #   parent's block is the one that constrains: the child's copy changes nothing.
      def union(list, key)
        entries = boundaries.flat_map do |boundary|
          boundary[list].map { |value| yield(value).merge(set_by: boundary.set_by) }
        end

        entries.uniq { |entry| entry[key] }
      end

      def setters
        {
          country: excluded_developer_countries, family: blocked_families,
          provider: blocked_providers, base_model: blocked_models
        }.to_h { |key, entries| [key, entries.to_h { |entry| [entry[key], entry[:set_by]] }] }
      end
      strong_memoize_attr :setters

      # @note A model with no recorded country can't be shown to come from outside the excluded countries, so it is
      #   blocked by the top-most exclusion.
      def provenance_setter(developer_country)
        return if excluded_developer_countries.empty?
        return excluded_developer_countries.first[:set_by] if developer_country.nil?

        setters[:country][developer_country]
      end

      # @note A model is blocked by provider only once every provider that serves it is blocked. The block reported is
      #   the lowest one in the chain, because that is the block that removed the last route to the model.
      def provider_setter(providers)
        provider_setters = providers.map { |provider| setters[:provider][provider] }
        return if provider_setters.empty? || provider_setters.include?(nil)

        provider_setters.max_by { |set_by| setters_top_down.index(set_by) }
      end

      def setters_top_down
        boundaries.map(&:set_by)
      end
      strong_memoize_attr :setters_top_down
    end
  end
end

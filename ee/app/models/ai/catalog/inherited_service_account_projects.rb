# frozen_string_literal: true

module Ai
  module Catalog
    # The rule for which projects in a top-level group may have the service account of the group's
    # inheritance consumer.
    class InheritedServiceAccountProjects
      include Gitlab::Utils::StrongMemoize

      def initialize(item_consumer)
        @item_consumer = item_consumer
      end

      # @note Takes projects in the consumer's top-level group and returns the ones that may have the service account.
      def allowed(projects)
        return [] unless allowed_for_group?

        projects = projects.to_a
        preload_settings(projects)

        projects.select { |project| project.duo_features_enabled && flow_execution_allowed?(project) }
      end

      # @note The part of the rule that doesn't depend on the project.
      # @note True when the top-level group's settings and license allow the item.
      def allowed_for_group?
        item_consumer.inheritance? && item_consumer.service_account_id.present? &&
          ::Gitlab::Llm::StageCheck.available?(group, :ai_catalog) &&
          !item_consumer.blocked_by_settings_for?(group) &&
          !item_consumer.third_party_flow_blocked_for?(group)
      end
      strong_memoize_attr :allowed_for_group?

      private

      attr_reader :item_consumer

      delegate :item, :group, to: :item_consumer

      # @note Flow execution governs only the items that run as their service account.
      def flow_execution_allowed?(project)
        !runs_as_service_account? || project.duo_remote_flows_enabled
      end

      def runs_as_service_account?
        item.flow? || item.third_party_flow?
      end

      def preload_settings(projects)
        attributes = [:duo_features_enabled]
        attributes << :duo_remote_flows_enabled if runs_as_service_account?

        attributes.each do |attribute|
          ::Preloaders::Projects::CascadingSettingPreloader.new(projects, attribute).execute
        end
      end
    end
  end
end

# frozen_string_literal: true

module Ai
  class ModelBoundary
    class BlockedModelsAlertComponent < ViewComponent::Base
      include ::Gitlab::Utils::StrongMemoize

      def initialize(current_user:, group:)
        @current_user = current_user
        @group = group
      end

      private

      # @note Cheapest check first: an empty boundary must not fetch the catalog.
      def render?
        return false unless ::Ai::ModelBoundary::LevelAccess.top_level_page?(@current_user, @group)
        return false if chain.empty?

        blocked_count > 0
      end

      def blocked_message
        helpers.safe_format(
          ns_(
            'ModelBoundary|%{count} model is blocked by your %{link_start}Model governance%{link_end} settings.',
            'ModelBoundary|%{count} models are blocked by your %{link_start}Model governance%{link_end} settings.',
            blocked_count
          ),
          helpers.tag_pair(link_to('', model_governance_path, class: 'gl-link'), :link_start, :link_end),
          count: blocked_count
        )
      end

      def model_governance_path
        group_settings_gitlab_duo_model_governance_index_path(@group)
      end

      def blocked_count
        roster.count { |entry| entry.status == 'blocked' }
      end
      strong_memoize_attr :blocked_count

      def roster
        return [] unless parser

        result = ::Ai::ModelBoundary::RosterService.new(chain, @current_user, parser: parser).execute
        result.success? ? result.payload : []
      end

      def chain
        ::Ai::ModelBoundary::Chain.for(@group)
      end
      strong_memoize_attr :chain

      def parser
        ::Ai::ModelSelection::ModelDefinitions.fetch(@current_user).parser
      end
      strong_memoize_attr :parser
    end
  end
end

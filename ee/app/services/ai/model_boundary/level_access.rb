# frozen_string_literal: true

module Ai
  class ModelBoundary
    class LevelAccess
      include ::Gitlab::Utils::StrongMemoize
      extend ::Nav::GitlabDuoSettingsPage

      # The flag is off, the level doesn't exist or the user may not act on it.
      Unavailable = Class.new(StandardError)
      # The request itself is malformed; the message is safe to show.
      InvalidTarget = Class.new(StandardError)
      # What aiFeatureSettings checks to read, and what its update mutation checks to save, so the instance level is
      # licensed exactly as it is.
      INSTANCE_READ_ABILITIES = %i[read_model_selection read_ai_self_hosted_model].freeze
      INSTANCE_SAVE_ABILITY = :update_ai_feature_setting

      # @note The page sits under GitLab Duo settings, so it opens only where Groups::Settings::GitlabDuoController
      #   opens that page. That check runs after the flag's.
      def self.top_level_page?(current_user, group)
        return false unless ::Gitlab::Saas.feature_available?(:gitlab_com_subscriptions) && group.root?
        return false unless new(current_user, full_path: group.full_path, instance: nil).available?

        ::Ability.allowed?(current_user, :read_usage_quotas, group) && show_gitlab_duo_settings_menu_item?(group)
      end

      # @note Groups and projects read with the save ability: only people who can change a boundary see its settings.
      def self.permitted?(current_user, level, save: false)
        if level == ::Ai::ModelBoundary::INSTANCE_LEVEL
          return ::Ability.allowed?(current_user, INSTANCE_SAVE_ABILITY) if save

          return INSTANCE_READ_ABILITIES.any? { |ability| ::Ability.allowed?(current_user, ability) }
        end

        ::Ability.allowed?(current_user, level.is_a?(::Project) ? :update_duo_setting : :admin_group, level)
      end

      def initialize(current_user, full_path:, instance:, save: false)
        @current_user = current_user
        @full_path = full_path
        @instance = instance
        @save = save
      end

      def authorized_level
        raise InvalidTarget, 'Provide either fullPath or instance: true.' unless single_target?

        if instance? && ::Gitlab::Saas.feature_available?(:gitlab_com_subscriptions)
          raise InvalidTarget, 'GitLab.com has no instance-level model boundary. Use a group or project.'
        end

        raise Unavailable unless available?

        level
      end

      def available?
        !!(level && feature_enabled? && permitted?)
      end

      private

      def single_target?
        @instance.present? ^ @full_path.present?
      end

      def instance?
        @instance.present?
      end

      def level
        return ::Ai::ModelBoundary::INSTANCE_LEVEL if instance?

        found = ::Routable.find_by_full_path(@full_path)
        found if found.is_a?(::Group) || found.is_a?(::Project)
      end
      strong_memoize_attr :level

      def feature_enabled?
        ::Feature.enabled?(:model_boundary, instance? ? :instance : level.root_ancestor, type: :wip)
      end

      def permitted?
        self.class.permitted?(@current_user, level, save: @save)
      end
    end
  end
end

# frozen_string_literal: true

module Analytics
  module Orbit
    class DiscoveryCard
      include ::Gitlab::Experiment::Dsl
      include ::Gitlab::Utils::StrongMemoize

      CALLOUT = 'orbit_discovery_card'
      PAGES = %i[project_overview].freeze
      LAST_DAY = Date.new(2027, 3, 17)
      TRIAL_OFFER_TTL = 5.minutes

      def self.track_turned_on(group, user)
        return unless within_run?

        new(group: group, user: user).track(:turn_on_orbit)
      end

      def self.track_settings_opened(group, user)
        return unless within_run?

        new(group: group, user: user).track(:open_orbit_page, label: 'group_settings')
      end

      def self.within_run?
        ::Gitlab::Saas.feature_available?(:gitlab_com_subscriptions) && Date.current <= LAST_DAY
      end

      def initialize(group:, user:, page: nil)
        @root = group.root_ancestor
        @user = user
        @page = PAGES.find { |known| known.to_s == page.to_s }
      end

      # @note Safe while a page is built: it never calls CustomersDot and never enters the experiment.
      def possible?
        running? && owner_without_orbit?
      end

      # @note A group enters the experiment here, in both halves, and only the candidate half gets the card.
      def show?
        return false unless possible? && trial_offered?

        shown = card_experiment.run
        card_experiment.track(:render, user: user, label: page.to_s)
        shown
      end
      strong_memoize_attr :show?

      def experiment_context
        card_experiment.signature if show?
      end

      def track(action, **args)
        experiment(:orbit_discovery_card, namespace: root, only_assigned: true).track(action, user: user, **args)
      end

      private

      attr_reader :root, :user, :page

      def card_experiment
        @card_experiment ||= experiment(:orbit_discovery_card, namespace: root)
      end

      def running?
        self.class.within_run? && page_on? && card_experiment.enabled?
      end

      def owner_without_orbit?
        return false unless user && root.is_a?(::Group)
        return false unless ::Ability.allowed?(user, :start_orbit_trial, root)
        # An administrator can start the trial without being an Owner of the group.
        return false unless owner?
        return false if user.dismissed_callout?(feature_name: CALLOUT)
        return false if root.knowledge_graph_enabled_namespace.present?

        !root.orbit_namespace_enrollment&.trial?
      end

      def owner?
        root.max_member_access_for_user(user, only_concrete_membership: true) == ::Gitlab::Access::OWNER
      end

      # @note Kept for a short time, failures included, so CustomersDot is not asked on every request.
      # @note Kept per group: the policy grants every ability the answer depends on with `start_orbit_trial`.
      def trial_offered?
        Rails.cache.fetch([:orbit_discovery_card_trial_offered, root.id], expires_in: TRIAL_OFFER_TTL) do
          Billing.account_for(root).access(group: root, current_user: user).state == :trial_eligible
        end
      end

      def page_on?
        page == :project_overview &&
          ::Feature.enabled?(:orbit_discovery_card_project_overview, root, type: :gitlab_com_derisk)
      end
    end
  end
end

# frozen_string_literal: true

module Govern
  module PolicyEngine
    # The active drift-check policies of one organization, read from policy-platform.
    class PlatformDriftCheckPolicies
      include Gitlab::Utils::StrongMemoize

      TRIGGER = ::Govern::PolicyPlatform::Vocabulary::Triggers::PROJECT_SETTINGS_DRIFT_CHECKED
      ACTIVE = ::Govern::PolicyPlatform::Vocabulary::LIFECYCLE_STATE_ACTIVE
      FILTER = { trigger_keys: [TRIGGER], lifecycle_states: [ACTIVE] }.freeze
      GROUP_BATCH = 100

      def initialize(organization)
        @organization = organization
      end

      # @note An id that is not a platform id finds nothing, such as the id of a store policy
      #   in a job that was enqueued before the platform started to serve.
      def find(ids)
        ids.map(&:to_s).grep(::Govern::PolicyPlatform::POLICY_ID_REGEX).uniq
          .filter_map { |id| find_policy(id) }
          .select { |policy| policy.trigger_key == TRIGGER && policy.lifecycle_state == ACTIVE }
      end

      # @note policy-platform lists no policy of a shared organization without an owner filter,
      #   so those are listed for each top-level group that opted in.
      def all
        return shared_organization_policies if ::Govern::PolicyPlatform.shared_organization?(organization)

        ::Govern::PolicyPlatform::Pager.list_policies(client, **FILTER)
      end

      private

      attr_reader :organization

      def find_policy(id)
        client.find_policy(::Govern::PolicyPlatform.policy_name(organization, id))
      rescue ::Govern::PolicyPlatform::NotFound
        nil
      end

      def shared_organization_policies
        policies = {}

        opted_in_root_groups.each_batch(of: GROUP_BATCH) do |root_groups|
          root_groups.each do |root_group|
            subtree_policies(root_group).each { |policy| policies[policy.name] ||= policy }
          end
        end

        policies.values
      end

      # rubocop:disable CodeReuse/ActiveRecord -- the opt-in column has no scope, and this is its only reader in bulk
      def opted_in_root_groups
        ::Group.in_organization(organization).top_level
          .joins(:namespace_settings).where(namespace_settings: { policy_store_experiment_enabled: true })
      end
      # rubocop:enable CodeReuse/ActiveRecord

      # @note A group with more namespaces or policies than one listing covers is left out, so
      #   that it does not stop the run of the other groups.
      def subtree_policies(root_group)
        ::Govern::PolicyPlatform::Pager.list_owned_policies(
          client, owner_namespace_ids: root_group.self_and_descendant_ids.pluck_primary_key, **FILTER
        )
      rescue ::Govern::PolicyPlatform::Pager::TooManyOwners, ::Govern::PolicyPlatform::Pager::TooManyPages => e
        ::Gitlab::ErrorTracking.track_exception(e, organization_id: organization.id, root_group_id: root_group.id)

        []
      end

      def client
        ::Govern::PolicyPlatform.client(organization)
      end
      strong_memoize_attr :client
    end
  end
end

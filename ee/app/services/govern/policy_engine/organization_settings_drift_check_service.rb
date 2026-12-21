# frozen_string_literal: true

module Govern
  module PolicyEngine
    # The drift check of one organization. Group policies fan out as one job per
    # top-level group. An organization-wide policy covers every project, so its
    # run enqueues the project batches itself.
    class OrganizationSettingsDriftCheckService
      include Gitlab::Utils::StrongMemoize
      include Gitlab::Loggable

      POLICY_BATCH = ::Gitlab::PolicyStore::Ports::PolicyRepository::MAX_PER_PAGE
      MAX_POLICY_OFFSET = ::Gitlab::PolicyStore::Ports::PolicyRepository::MAX_OFFSET
      GROUP_BATCH = 100

      TRIGGER = ::Gitlab::PolicyStore::Triggers::PROJECT_SETTINGS_DRIFT_CHECKED

      # @note With govern_policy_id the run covers only that policy. The daily
      #   sweep passes nil.
      def initialize(organization:, govern_policy_id: nil)
        @organization = organization
        @govern_policy_id = govern_policy_id
        @policy_ids_by_root_group = Hash.new { |hash, root_group_id| hash[root_group_id] = [] }
        @platform = ::Govern::PolicyPlatform.serving?
      end

      # @return [ServiceResponse] with payload[:failed_policy_ids], the policies whose projects
      #   could not be listed because of a temporary error. Empty when the run fans out per group,
      #   because the group jobs retry their own policies.
      def execute
        return ServiceResponse.success(payload: { failed_policy_ids: [] }) if store_run_for_platform_policy?

        if organization_wide_policies?
          each_policy_page { |policies| scheduler.schedule(policies) }
          scheduler.flush
        else
          each_policy_page { |policies| bucket(policies) }
          enqueue_groups
        end

        ServiceResponse.success(payload: { failed_policy_ids: scheduler.failed_policy_ids })
      end

      private

      attr_reader :organization, :govern_policy_id, :policy_ids_by_root_group

      # @note A targeted run that the platform enqueued has a UUID, which the store must not read as a number.
      def store_run_for_platform_policy?
        !@platform && govern_policy_id && !govern_policy_id.is_a?(Integer)
      end

      # @note The store has no page past its maximum offset, so the walk stops there.
      def each_policy_page(&block)
        return platform_policies.each_slice(POLICY_BATCH, &block) if @platform

        offset = 0

        loop do
          page = policy_page(offset: offset, per_page: POLICY_BATCH)
          yield page.items
          break unless page.has_next_page?

          offset += POLICY_BATCH
          next if offset <= MAX_POLICY_OFFSET

          log_uncovered_policies(offset)
          break
        end
      end

      def log_uncovered_policies(covered)
        Gitlab::AppJsonLogger.warn(build_structured_payload_labkit(
          Labkit::Fields::LOG_MESSAGE => 'Settings drift check stopped at the policy store offset limit',
          Labkit::Fields::GL_ORGANIZATION_ID => organization.id,
          trigger: TRIGGER,
          covered_policies: covered
        ))
      end

      # @note Organization-wide policies only count once the organization has opted in.
      def organization_wide_policies?
        return false unless organization.policy_store_experiment_active?
        return platform_policies.any? { |policy| policy.owner_namespace_id.nil? } if @platform

        policy_page(offset: 0, per_page: 1, namespace_ids: [nil]).items.any?
      end

      def platform_policies
        policies = PlatformDriftCheckPolicies.new(organization)

        govern_policy_id ? policies.find([govern_policy_id]) : policies.all
      end
      strong_memoize_attr :platform_policies

      # @note Read through the Policy Store, which will live outside the monolith.
      def policy_page(offset:, per_page:, namespace_ids: nil)
        ::Gitlab::PolicyStore.list(
          organization_id: organization.id, trigger_type: TRIGGER,
          lifecycle_state: ::Gitlab::PolicyStore::Policy::ACTIVE,
          ids: targeted_ids, namespace_ids: namespace_ids, offset: offset, per_page: per_page
        )
      end

      def targeted_ids
        [govern_policy_id] if govern_policy_id
      end

      def scheduler
        SettingsDriftCheckScheduler.new(organization: organization, govern_policy_id: govern_policy_id)
      end
      strong_memoize_attr :scheduler

      # @note One bucket per top-level group, so one job sees every policy that
      #   may share a project.
      def bucket(policies)
        namespace_ids = policies.filter_map { |policy| PolicySet.owner_id(policy) }
        return if namespace_ids.empty?

        root_group_ids = ::Group.in_organization(organization).id_in(namespace_ids)
          .select(:id, :traversal_ids).to_h { |group| [group.id, group.traversal_ids.first] }

        policies.each do |policy|
          root_group_id = root_group_ids[PolicySet.owner_id(policy)]
          policy_ids_by_root_group[root_group_id] << policy.id if root_group_id
        end
      end

      def enqueue_groups
        policy_ids_by_root_group.each_slice(GROUP_BATCH) do |slice|
          root_groups = ::Group.in_organization(organization).id_in(slice.map(&:first)).with_route.index_by(&:id)

          GroupSettingsDriftCheckWorker.bulk_perform_async_with_contexts(
            slice,
            arguments_proc: ->((group_id, policy_ids)) { [organization.id, group_id, policy_ids, govern_policy_id] },
            context_proc: ->((group_id, _)) { { namespace: root_groups[group_id] } }
          )
        end
      end
    end
  end
end

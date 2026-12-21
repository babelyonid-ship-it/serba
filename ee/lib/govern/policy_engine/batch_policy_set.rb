# frozen_string_literal: true

module Govern
  module PolicyEngine
    # The policy sets of a batch of projects, read from the store once. Leaves
    # out a policy whose container has not opted in.
    class BatchPolicySet
      def initialize(organization:, projects:)
        @organization = organization
        # Read once, so the policies and their payloads come from the same source.
        @platform = ::Govern::PolicyPlatform.serving?
        @namespace_ids = projects.to_h { |project| [project.id, PolicySet.namespace_ids(project)] }
        @reads = {}
        @payloads = {}
      end

      # @note Reads the policies ahead of #for, so a failed read raises here,
      #   once for the batch.
      # @return [BatchPolicySet] self
      def load_policies(trigger)
        policies_of(trigger)

        self
      end

      # @note A policy that cannot be handed over raises for each project it
      #   applies to, so the other projects are still evaluated.
      def for(project:, trigger:)
        policies = policies_of(trigger).select { |policy| applies?(policy, project) }

        if policies.size > PolicySet::EVALUATION_LIMIT
          raise PolicySet::TooManyPolicies,
            "more than #{PolicySet::EVALUATION_LIMIT} active #{trigger} policies for organization #{@organization.id}"
        end

        payloads(policies)
      end

      # @note A failed read counts as applying, so that the evaluation reports it.
      def applies_to?(project:, trigger:)
        policies = read_once(trigger)
        return true if policies.is_a?(StandardError)

        policies.any? { |policy| applies?(policy, project) }
      end

      private

      def applies?(policy, project)
        PolicySet.applies?(policy, @namespace_ids.fetch(project.id))
      end

      # @note A platform payload's id is its position in one project's set, so only
      #   the store's payloads are shared between projects.
      def payloads(policies)
        return PolicySet.payloads(policies, organization_id: @organization.id) if @platform

        policies.map { |policy| @payloads[policy.id] ||= PolicySet.payload(policy) }
      end

      def policies_of(trigger)
        policies = read_once(trigger)
        raise policies if policies.is_a?(StandardError)

        policies
      end

      # @note A failed read is kept too, so the store is asked once.
      def read_once(trigger)
        @reads[trigger] ||= begin
          opted_in(read(trigger))
        rescue StandardError => e
          e
        end
      end

      def read(trigger)
        @platform ? read_platform(trigger) : read_store(trigger)
      end

      def read_platform(trigger)
        ::Govern::PolicyPlatform::Pager.list_owned_policies(
          ::Govern::PolicyPlatform.client(@organization),
          owner_namespace_ids: @namespace_ids.values.flatten,
          trigger_keys: [trigger],
          lifecycle_states: [::Govern::PolicyPlatform::Vocabulary::LIFECYCLE_STATE_ACTIVE]
        )
      end

      def read_store(trigger)
        policies = []
        offset = 0

        loop do
          page = ::Gitlab::PolicyStore.list(
            organization_id: @organization.id,
            trigger_type: trigger,
            namespace_ids: @namespace_ids.values.flatten.uniq,
            lifecycle_state: ::Gitlab::PolicyStore::Ports::PolicyRepository::DEFAULT_LIFECYCLE_STATE,
            offset: offset,
            per_page: PolicySet::EVALUATION_LIMIT
          )
          policies.concat(page.items)
          break unless page.has_next_page?

          offset += PolicySet::EVALUATION_LIMIT
          next if offset <= ::Gitlab::PolicyStore::Ports::PolicyRepository::MAX_OFFSET

          # Fails closed: stopping here would leave policies out.
          raise PolicySet::TooManyPolicies,
            "the active #{trigger} policies of the batch exceed the policy store offset limit"
        end

        # A policy activated between page reads shifts the later pages, repeating a row.
        policies.uniq(&:id)
      end

      def opted_in(policies)
        group_ids = policies.filter_map { |policy| PolicySet.owner_id(policy) }.uniq
        groups = ::Group.in_organization(@organization).id_in(group_ids).index_by(&:id)
        opt_in = PolicyOptIn.new(@organization)

        policies.select { |policy| opt_in.active?(policy, groups[PolicySet.owner_id(policy)]) }
      end
    end
  end
end

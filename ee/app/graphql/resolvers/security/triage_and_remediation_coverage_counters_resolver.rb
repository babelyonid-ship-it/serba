# frozen_string_literal: true

module Resolvers
  module Security
    class TriageAndRemediationCoverageCountersResolver < BaseResolver
      type ::Types::Security::TriageAndRemediationCoverageCountersType, null: true
      authorize :read_security_scan_profiles
      authorizes_object!

      def self.authorization_scopes
        super + [:ai_workflows]
      end

      argument :trigger_type, ::Types::Security::ScanProfileTriggerTypeEnum,
        required: false,
        description: 'Trigger type to count coverage for. When omitted, counts the trigger types ' \
          'shown on the project badge, which excludes vulnerability enrichment.'

      alias_method :group, :object

      def resolve(trigger_type: nil)
        bitmask = ::Security::TriageCoverage::CapabilityBitmask
        mask = trigger_type ? bitmask.mask_for(trigger_type) : bitmask::BADGE_MASK
        return unless mask

        Gitlab::Graphql::Lazy.with_value(coverage_counts(mask)) do |counts|
          total_projects = group.all_unarchived_project_ids.size
          not_enabled_count = [total_projects - counts.enabled_count - counts.needs_attention_count, 0].max

          ::Types::Security::TriageAndRemediationCoverageCountersType::Adapter.new(
            enabled_count: counts.enabled_count, auto_count: counts.auto_count,
            flow_missing_count: counts.flow_missing_count,
            needs_attention_count: counts.needs_attention_count,
            not_enabled_count: not_enabled_count, group: group
          )
        end
      end

      private

      def coverage_counts(mask)
        Gitlab::Graphql::Lazy.with_value(flow_masks) do |masks|
          Gitlab::Graphql::Lazy.with_value(duo_locked_off) do |duo_off|
            ::Security::InventoryFilter.triage_coverage_counts_for(
              group,
              mask,
              missing_mask: masks.missing,
              off_for_group_mask: masks.off_for_group,
              duo_locked_off: duo_off
            )
          end
        end
      end

      def flow_masks
        BatchLoader::GraphQL.for(group.traversal_ids.first).batch do |root_ids, loader|
          masks = ::Security::TriageCoverage::ProjectCapabilities.flow_masks(root_ids)

          root_ids.each do |root_id|
            loader.call(root_id, masks.fetch(root_id))
          end
        end
      end

      def duo_locked_off
        BatchLoader::GraphQL.for(group.traversal_ids).batch do |traversal_id_lists, loader|
          statuses = ::Security::TriageCoverage::ProjectCapabilities.duo_locked_off_by_traversal_ids(traversal_id_lists)

          traversal_id_lists.each do |ids|
            loader.call(ids, statuses.fetch(ids))
          end
        end
      end
    end
  end
end

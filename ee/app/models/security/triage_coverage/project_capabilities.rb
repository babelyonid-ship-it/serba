# frozen_string_literal: true

module Security
  module TriageCoverage
    module ProjectCapabilities
      FlowMasks = Struct.new(:missing, :off_for_group, keyword_init: true)

      MISSING_FLOW_STATUSES = %i[foundational_flows_disabled flow_unavailable flow_not_enabled].freeze
      OFF_FOR_GROUP_FLOW_STATUSES = %i[foundational_flows_disabled flow_not_enabled].freeze

      def self.for_projects(projects)
        project_ids = projects.map(&:id)
        filters_by_project_id = Security::InventoryFilter.by_project_id(project_ids).index_by(&:project_id)
        flow_statuses = flow_statuses_by_project_id(projects, project_ids)

        projects.to_h do |project|
          capabilities = filters_by_project_id[project.id]&.triage_capabilities || CapabilityBitmask.decode(0, 0)
          statuses = flow_statuses.fetch(project.id)

          [project.id, capabilities.map { |c| c.merge(flow_status: statuses.fetch(c[:trigger_type])) }]
        end
      end

      def self.flow_masks(root_ids)
        statuses_by_root = FlowStatuses.for_root_ids(root_ids)

        root_ids.index_with do |root_id|
          statuses = statuses_by_root.fetch(root_id) { FlowStatuses.unresolved }
          missing = 0
          off_for_group = 0

          CapabilityBitmask::BITS.each do |trigger_type, bit|
            status = statuses[trigger_type]
            mask = 1 << bit

            missing |= mask if MISSING_FLOW_STATUSES.include?(status)
            off_for_group |= mask if OFF_FOR_GROUP_FLOW_STATUSES.include?(status)
          end

          FlowMasks.new(missing: missing, off_for_group: off_for_group)
        end
      end

      def self.duo_locked_off_by_traversal_ids(traversal_id_lists)
        return {} if traversal_id_lists.empty?

        if ::Gitlab::CurrentSettings.lock_duo_features_enabled
          locked_off = !::Gitlab::CurrentSettings.duo_features_enabled
          return traversal_id_lists.index_with { locked_off }
        end

        all_ns_ids = traversal_id_lists.flatten.uniq
        return traversal_id_lists.index_with { false } if all_ns_ids.empty?

        locked_states = ::NamespaceSetting
          .where(namespace_id: all_ns_ids, lock_duo_features_enabled: true)
          .limit(all_ns_ids.size)
          .pluck(:namespace_id, :duo_features_enabled)
          .to_h

        traversal_id_lists.index_with do |ids|
          ancestor_lock = ids.find { |id| locked_states.key?(id) }
          ancestor_lock ? locked_states[ancestor_lock] == false : false
        end
      end

      def self.flow_statuses_by_project_id(projects, project_ids)
        return {} if projects.blank?

        root_id_by_project = ::Namespaces::ProjectLookup.root_namespace_ids_by_project_ids(project_ids)
        by_root = FlowStatuses.for_root_ids(root_id_by_project.values.uniq)

        projects.to_h do |project|
          [project.id, by_root.fetch(root_id_by_project[project.id]) { FlowStatuses.unresolved }]
        end
      end

      private_class_method :flow_statuses_by_project_id
    end
  end
end

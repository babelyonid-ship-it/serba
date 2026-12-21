# frozen_string_literal: true

module Ai
  class CascadeDuoSettingsService
    BATCH_SIZE = 100
    DUO_SETTINGS = %w[
      duo_features_enabled
      lock_duo_features_enabled
      duo_remote_flows_enabled
      auto_duo_code_review_enabled
      auto_duo_code_review_on_push_enabled
      duo_foundational_flows_enabled
      duo_scheduled_triggers_enabled
      duo_code_suggestions_enabled
      duo_custom_agents_enabled
      duo_custom_flows_enabled
      duo_external_agents_enabled
      tool_approval_for_session_enabled
      ai_audit_events_storage_enabled
      ai_governance_enabled
      ai_governance_dap_dashboard_enabled
      ai_governance_external_agents_dashboard_enabled
      ai_governance_mcp_auditing_enabled
      ai_agent_governance_enforcement
      enabled_foundational_flows
      duo_auto_mode_enabled
      duo_code_review_depth_allowed
      duo_code_review_default_depth
    ].freeze

    GROUP_ONLY_SETTINGS = %w[duo_custom_agents_enabled duo_custom_flows_enabled duo_external_agents_enabled].freeze

    # Settings that exist on namespace_settings but not on project_settings
    NAMESPACE_ONLY_SETTINGS = %w[lock_duo_features_enabled].freeze

    # A cascade must not overwrite a group that locked one of these settings ("Always off"), or anything below it.
    LOCK_RESPECTING_SETTINGS = %w[
      duo_remote_flows_enabled
      duo_foundational_flows_enabled
      duo_scheduled_triggers_enabled
      duo_code_suggestions_enabled
      duo_custom_agents_enabled
      duo_custom_flows_enabled
      duo_external_agents_enabled
      duo_auto_mode_enabled
      ai_governance_enabled
      ai_governance_dap_dashboard_enabled
      ai_governance_external_agents_dashboard_enabled
      ai_governance_mcp_auditing_enabled
    ].freeze

    # Settings an instance admin can lock on a namespace. They must not cascade into an admin-locked subtree.
    ADMIN_LOCKED_SETTINGS = %w[duo_features_enabled lock_duo_features_enabled].freeze

    INSTANCE_BATCH_SIZE = 25_000
    # The lock check costs several index lookups per row, so the instance cascade runs lock-respecting
    # UPDATEs in sub-batches. Group cascades already pass at most BATCH_SIZE ids.
    LOCK_RESPECTING_SUB_BATCH_SIZE = 1_000

    def initialize(setting_attributes, current_user: nil)
      @setting_attributes = setting_attributes.stringify_keys
      @flow_ids = @setting_attributes.delete('enabled_foundational_flows')
      @current_user = current_user

      check_setting_attributes!
      reset_duo_code_review_default_depth
    end

    def cascade_for_group(group)
      return if @setting_attributes.empty? && @flow_ids.nil?

      update_subgroups(group) if @setting_attributes.any?
      update_projects(group) if @setting_attributes.any?
      cascade_flow_selection(group) unless @flow_ids.nil?
      schedule_foundational_flows_sync(group) if foundational_flows_changed?
    end

    def cascade_for_instance
      return if @setting_attributes.empty?

      project_attributes = @setting_attributes.except(*GROUP_ONLY_SETTINGS, *NAMESPACE_ONLY_SETTINGS)
      if project_attributes.any?
        ProjectSetting.each_batch(of: INSTANCE_BATCH_SIZE) do |batch|
          update_respecting_locks(batch, project_attributes, sub_batched: true)
        end
      end

      ::NamespaceSetting.each_batch(of: INSTANCE_BATCH_SIZE) do |batch|
        update_respecting_locks(batch, @setting_attributes, sub_batched: true)
      end
    end

    private

    attr_reader :setting_attributes, :flow_ids, :current_user

    # update_all skips the model callback that resets Standard when Standard reviews are not allowed.
    def reset_duo_code_review_default_depth
      return unless @setting_attributes.key?('duo_code_review_depth_allowed')
      return unless ActiveModel::Type::Boolean.new.cast(@setting_attributes['duo_code_review_depth_allowed']) == false

      @setting_attributes['duo_code_review_default_depth'] = ::Gitlab::Duo::CodeReview::LITE_LEVEL
    end

    def check_setting_attributes!
      return if @setting_attributes.keys.all? { |key| DUO_SETTINGS.include?(key) }

      raise ArgumentError,
        "Invalid key in #{@setting_attributes}. Only the following Duo Settings can cascade: #{DUO_SETTINGS}"
    end

    def namespace_iterator(group)
      cursor = { current_id: group.id, depth: [group.id] }
      Gitlab::Database::NamespaceEachBatch.new(namespace_class: Group, cursor: cursor)
    end

    def project_namespace_iterator(group)
      cursor = { current_id: group.id, depth: [group.id] }
      Gitlab::Database::NamespaceEachBatch.new(namespace_class: Namespaces::ProjectNamespace, cursor: cursor)
    end

    def update_subgroups(group)
      namespace_iterator(group).each_batch(of: BATCH_SIZE) do |namespace_ids|
        each_admin_lock_partition(group, namespace_ids, @setting_attributes) do |ids, attributes|
          update_respecting_locks(::NamespaceSetting.for_namespaces(ids), attributes, below: group)
        end
      end
    end

    def update_projects(group)
      project_attributes = @setting_attributes.except(*GROUP_ONLY_SETTINGS, *NAMESPACE_ONLY_SETTINGS)
      return if project_attributes.empty?

      project_namespace_iterator(group).each_batch(of: BATCH_SIZE) do |project_namespace_ids|
        each_admin_lock_partition(group, project_namespace_ids, project_attributes) do |ids, attributes|
          project_ids = Project.by_project_namespace(ids).select(:id)

          update_respecting_locks(ProjectSetting.for_projects(project_ids), attributes, below: group)
        end
      end
    end

    def update_respecting_locks(relation, attributes, below: nil, sub_batched: false)
      lock_respecting, other = attributes.partition { |name, _| LOCK_RESPECTING_SETTINGS.include?(name) }.map(&:to_h)

      relation.update_all(other) if other.any?

      lock_respecting.each do |name, value|
        each_lock_respecting_batch(relation, sub_batched) do |batch|
          batch.distinct_from(name, value).without_cascading_lock(name, below: below).update_all(name => value)
        end
      end
    end

    def each_lock_respecting_batch(relation, sub_batched, &block)
      return yield(relation) unless sub_batched

      relation.each_batch(of: LOCK_RESPECTING_SUB_BATCH_SIZE, &block)
    end

    # Yields the namespace IDs with the attributes to write. Namespaces at or below an admin-locked
    # namespace get every attribute except ADMIN_LOCKED_SETTINGS, so the admin's availability choice stays.
    def each_admin_lock_partition(group, namespace_ids, attributes)
      locked_ids = admin_locked_subtree_ids(group, namespace_ids, attributes)
      return yield(namespace_ids, attributes) if locked_ids.empty?

      unlocked_ids = namespace_ids - locked_ids
      yield(unlocked_ids, attributes) if unlocked_ids.any?

      locked_attributes = attributes.except(*ADMIN_LOCKED_SETTINGS)
      yield(locked_ids, locked_attributes) if locked_attributes.any?
    end

    def admin_locked_subtree_ids(group, namespace_ids, attributes)
      return [] if (attributes.keys & ADMIN_LOCKED_SETTINGS).empty?

      ::NamespaceSetting.admin_locked_duo_features_subtree_ids(group, namespace_ids)
    end

    def cascade_flow_selection(group)
      target_references = @flow_ids || []
      target_ids = convert_flow_references_to_ids(target_references)

      sync_flow_selection!(group, target_ids)

      namespace_iterator(group).each_batch(of: BATCH_SIZE) do |namespace_ids|
        Group.id_in(namespace_ids).id_not_in(group.id).find_each do |descendant_group|
          sync_flow_selection!(descendant_group, target_ids)
        end
      end

      project_namespace_iterator(group).each_batch(of: BATCH_SIZE) do |project_namespace_ids|
        Project.by_project_namespace(project_namespace_ids).find_each do |project|
          sync_flow_selection!(project, target_ids)
        end
      end
    end

    def sync_flow_selection!(container, target_ids)
      ::Ai::Catalog::FoundationalFlows::SyncService.new(container: container, target_ids: target_ids).execute!
    end

    def foundational_flows_changed?
      ::Ai::Catalog::Flows::SyncSettings.sync_needed?(@setting_attributes.keys, @flow_ids)
    end

    def schedule_foundational_flows_sync(group)
      ::Ai::Catalog::Flows::CascadeSyncFoundationalFlowsWorker.perform_async_from_start(
        group.id,
        @current_user&.id,
        @flow_ids
      )
    end

    def convert_flow_references_to_ids(flow_references)
      return [] if flow_references.blank?

      reference_to_id_map = ::Ai::Catalog::Item.foundational_flow_ids_for_references(flow_references)
      flow_references.filter_map { |ref| reference_to_id_map[::Ai::Catalog::FoundationalFlow.canonical_reference(ref)] }
    end
  end
end

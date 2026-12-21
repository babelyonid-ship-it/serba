# frozen_string_literal: true

module Ai
  module DuoWorkflows
    class DuoEnabledHierarchy
      include ::Gitlab::Utils::StrongMemoize

      # Mirrors NamespaceSetting.pick_duo_features_enabled_locked_ancestor: the nearest admin lock,
      # otherwise the top-most Owner lock.
      EFFECTIVE_LOCK_VALUE_SQL = <<~SQL
        (SELECT effective_locks.duo_features_enabled
        FROM namespace_settings effective_locks
        WHERE effective_locks.lock_duo_features_enabled
          AND effective_locks.namespace_id = ANY(namespaces.traversal_ids)
        ORDER BY effective_locks.admin_locked_duo_features_enabled DESC,
          %{own_lock_order}array_position(namespaces.traversal_ids, effective_locks.namespace_id) *
            CASE WHEN effective_locks.admin_locked_duo_features_enabled THEN -1 ELSE 1 END
        LIMIT 1) IS TRUE
      SQL

      OWN_OWNER_LOCK_LAST_SQL =
        '(effective_locks.namespace_id = namespaces.id AND NOT effective_locks.admin_locked_duo_features_enabled), '

      def initialize(group)
        @group = group
      end

      def project_ids
        enabled_ids(projects_with_own_setting_enabled, group.all_projects, :namespace_id, own_lock_order: '')
      end

      def namespace_ids
        enabled_ids(namespaces_with_inherited_setting_enabled, group.self_and_descendants, :id,
          own_lock_order: OWN_OWNER_LOCK_LAST_SQL)
      end

      private

      attr_reader :group

      def enabled_ids(enabled, scope, namespace_column, own_lock_order:)
        settings = ::Gitlab::CurrentSettings

        if settings.lock_duo_features_enabled
          return (settings.duo_features_enabled ? scope : scope.none).select(:id)
        elsif path_lock_values.empty?
          return enabled.select(:id) unless locks_below?
        elsif path_lock_values.size == 1 && !locks_below?
          return (path_lock_values.first == true ? scope : scope.none).select(:id)
        end

        column = scope.arel_table[namespace_column]
        locked_on = scope.where(namespace_column => locked_namespaces_with_setting_enabled(own_lock_order))
        return locked_on.select(:id) unless path_lock_values.empty?

        unlocked = enabled.where(column.not_eq(locked_subtree))

        scope.model.base_class.from_union([unlocked.select(:id), locked_on.select(:id)]).select(:id)
      end

      def projects_with_own_setting_enabled
        group.all_projects.left_joins(:project_setting)
          .where(project_settings: { duo_features_enabled: [true, nil] })
      end

      def namespaces_with_inherited_setting_enabled
        traversal_ids = ::Namespace.arel_table[:traversal_ids]
        ancestor_settings = ::NamespaceSetting.arel_table.alias('ancestor_settings')
        depth = Arel::Nodes::NamedFunction.new('array_position', [traversal_ids, ancestor_settings[:namespace_id]])
        nearest_ancestor_setting = Arel::SelectManager.new(ancestor_settings)
          .project(ancestor_settings[:duo_features_enabled])
          .where(ancestor_settings[:namespace_id].eq(Arel::Nodes::NamedFunction.new('ANY', [traversal_ids])))
          .where(ancestor_settings[:duo_features_enabled].not_eq(nil))
          .order(depth.desc)
          .take(1)

        group.self_and_descendants.left_joins(:namespace_settings).where(Arel::Nodes::NamedFunction.new('COALESCE', [
          ::NamespaceSetting.arel_table[:duo_features_enabled],
          Arel::Nodes::Grouping.new(nearest_ancestor_setting.ast),
          Arel::Nodes.build_quoted(::Gitlab::CurrentSettings.duo_features_enabled)
        ]))
      end

      def path_lock_values
        ::NamespaceSetting
          .where(namespace_id: group.traversal_ids, lock_duo_features_enabled: true)
          .limit(group.traversal_ids.size)
          .pluck(:duo_features_enabled)
      end
      strong_memoize_attr :path_lock_values

      def locks_below?
        ::NamespaceSetting
          .where(lock_duo_features_enabled: true)
          .where('namespace_settings.namespace_id = ANY(ARRAY(?))', group.self_and_descendant_ids)
          .where.not(namespace_id: group.id)
          .exists?
      end
      strong_memoize_attr :locks_below?

      def locks
        shadowing_locks = ::NamespaceSetting.from('namespace_settings shadowing_locks')
          .where('shadowing_locks.lock_duo_features_enabled')
          .where('shadowing_locks.namespace_id = ANY(trim_array(namespaces.traversal_ids, 1))')

        ::NamespaceSetting.where(lock_duo_features_enabled: true, namespace_id: group.self_and_descendant_ids)
          .joins(:namespace)
          .where_not_exists(shadowing_locks)
      end
      strong_memoize_attr :locks

      def locked_roots
        return ::Group.id_in(group.id) unless path_lock_values.empty?

        ::Group.id_in(locks.select(:namespace_id))
      end

      def locked_namespaces_with_setting_enabled(own_lock_order)
        locked_roots.self_and_descendants
          .where(format(EFFECTIVE_LOCK_VALUE_SQL, own_lock_order: own_lock_order))
          .select(:id)
      end

      def locked_subtree
        subtree = locked_roots.self_and_descendants.select(:id)

        Arel::Nodes::NamedFunction.new('ALL', [Arel::Nodes::NamedFunction.new('ARRAY', [subtree.arel.ast])])
      end
    end
  end
end

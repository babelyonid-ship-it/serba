# frozen_string_literal: true

module Preloaders # rubocop:disable Gitlab/BoundedContexts -- matches the existing Preloaders:: convention
  module Projects
    # Preloads the locked ancestor and the inherited value of a cascading project setting.
    class CascadingSettingPreloader
      def initialize(projects, attribute)
        @projects = projects
        @attribute = attribute
      end

      def execute
        ActiveRecord::Associations::Preloader.new(records: projects, associations: [:project_setting, :group]).call

        nearest_first_ancestor_ids = projects.select(&:group).index_with { |p| p.group.traversal_ids.reverse }
        return if nearest_first_ancestor_ids.empty?

        ancestor_ids = nearest_first_ancestor_ids.values.flatten.uniq

        preload_locked_ancestors(nearest_first_ancestor_ids, ancestor_ids)
        preload_cascaded_ancestor_values(nearest_first_ancestor_ids, ancestor_ids) if nullable?
      end

      private

      attr_reader :projects, :attribute

      def preload_locked_ancestors(nearest_first_ancestor_ids, ancestor_ids)
        locked_by_namespace_id = ::ProjectSetting
          .locked_namespace_settings(attribute, ancestor_ids)
          .index_by(&:namespace_id)

        nearest_first_ancestor_ids.each do |project, project_ancestor_ids|
          locked_ancestor = ::ProjectSetting.pick_locked_ancestor(
            attribute, locked_by_namespace_id.values_at(*project_ancestor_ids).compact, project_ancestor_ids
          )
          project.project_setting.preload_locked_ancestor(attribute, locked_ancestor)
        end
      end

      def preload_cascaded_ancestor_values(nearest_first_ancestor_ids, ancestor_ids)
        values_by_namespace_id = ::NamespaceSetting
          .where(namespace_id: ancestor_ids)
          .where.not(attribute => nil)
          .select(:namespace_id, attribute)
          .to_h { |setting| [setting.namespace_id, setting.read_attribute(attribute)] }

        nearest_first_ancestor_ids.each do |project, project_ancestor_ids|
          nearest_id = project_ancestor_ids.find { |id| values_by_namespace_id.key?(id) }
          project.project_setting.preload_cascaded_ancestor_value(attribute, values_by_namespace_id[nearest_id])
        end
      end

      def nullable?
        ::ProjectSetting.columns_hash.fetch(attribute.to_s).null
      end
    end
  end
end

# frozen_string_literal: true

module Ai
  class ModelBoundary < ApplicationRecord
    include ::Ai::ModelBoundaryLists

    self.table_name = 'ai_model_boundaries'

    INSTANCE_LEVEL = :instance
    INSTANCE_LABEL = 'instance'

    RULE_FAMILY = 'boundary.family'
    RULE_MODEL = 'boundary.model'
    RULE_PROVENANCE = 'boundary.provenance'
    RULE_PROVIDER = 'boundary.provider'

    belongs_to :namespace, optional: true
    belongs_to :project, optional: true

    validates :namespace_id, uniqueness: true, allow_nil: true
    validates :project_id, uniqueness: true, allow_nil: true
    validate :single_level

    class << self
      def for_level(level)
        return ::Ai::ModelInstanceBoundary.for_current_organization if level == INSTANCE_LEVEL

        attributes = level_attributes(level)
        find_by(attributes) || new(attributes)
      end

      def build_for_level(level)
        return ::Ai::ModelInstanceBoundary.build_for_current_organization if level == INSTANCE_LEVEL

        new(level_attributes(level))
      end

      def for_levels(namespace_ids:, project_id:, instance:)
        rows = where(namespace_id: namespace_ids)
        rows = rows.or(where(project_id: project_id)) if project_id
        rows = rows.preload(namespace: :route, project: :route).to_a
        return rows unless instance

        rows + [::Ai::ModelInstanceBoundary.for_current_organization].reject(&:new_record?)
      end

      # @note Called by the group and project destroy services, so deleting a tenant does not rely on a foreign key
      #   cascade.
      def delete_for_tenant(group: nil, project: nil)
        owner = { namespace_id: group&.id, project_id: project&.id }.compact
        raise ArgumentError, 'Provide exactly one of group or project.' unless owner.size == 1

        where(owner).delete_all
      end

      private

      def level_attributes(level)
        case level
        when ::Namespace
          { namespace_id: level.id }
        when ::Project
          { project_id: level.id }
        else
          raise ArgumentError, "unknown model boundary level: #{level.inspect}"
        end
      end
    end

    def instance_level?
      false
    end

    def set_by
      return project.full_path if project_id

      namespace.full_path
    end

    private

    def single_level
      return if [namespace_id, project_id].compact.one?

      errors.add(:base, s_('ModelBoundary|A boundary belongs to one group or project'))
    end
  end
end

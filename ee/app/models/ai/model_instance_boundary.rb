# frozen_string_literal: true

module Ai
  class ModelInstanceBoundary < ApplicationRecord
    include ::Ai::ModelBoundaryLists

    self.table_name = 'ai_model_instance_boundaries'

    belongs_to :organization, class_name: 'Organizations::Organization', optional: false

    validates :organization_id, uniqueness: true

    def self.for_current_organization
      boundary = build_for_current_organization
      find_by(organization_id: boundary.organization_id) || boundary
    end

    def self.build_for_current_organization
      new(organization_id: ::Ai::Setting.for_current_or_default_organization.organization_id)
    end

    # @note Called by the organization destroy service, so deleting an organization does not rely on a foreign key
    #   cascade.
    def self.delete_for_organization(organization)
      where(organization_id: organization.id).delete_all
    end

    def set_by
      ::Ai::ModelBoundary::INSTANCE_LABEL
    end

    def instance_level?
      true
    end
  end
end

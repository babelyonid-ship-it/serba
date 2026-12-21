# frozen_string_literal: true

module Geo
  class DuoWorkflowsSessionFileRegistry < Geo::BaseRegistry
    include ::Geo::ReplicableRegistry
    include ::Geo::VerifiableRegistry

    belongs_to :duo_workflows_session_file, class_name: 'Ai::DuoWorkflows::SessionFile'

    def self.model_class
      ::Ai::DuoWorkflows::SessionFile
    end

    def self.model_foreign_key
      :duo_workflows_session_file_id
    end
  end
end

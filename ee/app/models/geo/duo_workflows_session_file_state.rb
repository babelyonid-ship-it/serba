# frozen_string_literal: true

module Geo
  class DuoWorkflowsSessionFileState < ApplicationRecord
    include ::Geo::VerificationStateDefinition

    self.primary_key = :duo_workflows_session_file_id

    belongs_to :duo_workflows_session_file, inverse_of: :duo_workflows_session_file_state, class_name: 'Ai::DuoWorkflows::SessionFile'

    validates :verification_state, :duo_workflows_session_file, presence: true
  end
end

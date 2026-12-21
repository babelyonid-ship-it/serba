# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Geo::DuoWorkflowsSessionFileState, :geo, feature_category: :geo_replication do
  it 'belongs to its session file' do
    is_expected.to belong_to(:duo_workflows_session_file)
      .class_name('Ai::DuoWorkflows::SessionFile')
      .inverse_of(:duo_workflows_session_file_state)
  end

  it { is_expected.to validate_presence_of(:verification_state) }
  it { is_expected.to validate_presence_of(:duo_workflows_session_file) }
end

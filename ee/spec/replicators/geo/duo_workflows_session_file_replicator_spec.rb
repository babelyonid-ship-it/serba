# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Geo::DuoWorkflowsSessionFileReplicator, feature_category: :geo_replication do
  let(:model_record) { create(:duo_workflows_session_file, workflow: create(:duo_workflows_workflow)) }

  include_examples 'a blob replicator'
end

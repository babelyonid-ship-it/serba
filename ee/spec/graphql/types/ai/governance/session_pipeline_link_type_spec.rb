# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::Ai::Governance::SessionPipelineLinkType, feature_category: :compliance_management do
  include_context 'with AI governance session links for a compliance user'

  let_it_be(:readable_link) { create(:duo_workflows_workflow_pipeline, workflow: workflow) }
  let_it_be(:unreadable_link) do
    create(:duo_workflows_workflow_pipeline, workflow: workflow,
      pipeline: create(:ci_pipeline, project: private_project))
  end

  let(:artifact_field) { 'pipeline' }
  let(:link_type_enum) { 'DuoWorkflowPipelineLinkType' }
  let(:readable_artifact_gid) { readable_link.pipeline.to_global_id.to_s }

  specify { expect(described_class.graphql_name).to eq('AiGovernanceSessionPipelineLink') }

  it_behaves_like 'an AI governance session link type'
end

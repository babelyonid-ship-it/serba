# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DuoWorkflows::InternalNotesRestriction, :request_store, feature_category: :duo_agent_platform do
  let_it_be(:workplan_workflow) do
    create(:duo_workflows_workflow, workflow_definition: ::Ai::Catalog::FoundationalFlow.workplan_v1.reference)
  end

  let_it_be(:other_workflow) { create(:duo_workflows_workflow, workflow_definition: 'developer/v1') }

  describe '.workflow_definition?' do
    it 'matches only the workplan flow', :aggregate_failures do
      expect(described_class.workflow_definition?(::Ai::Catalog::FoundationalFlow.workplan_v1.reference)).to be(true)
      expect(described_class.workflow_definition?('developer/v1')).to be(false)
      expect(described_class.workflow_definition?(nil)).to be(false)
    end
  end

  describe '.current_request?' do
    subject(:current_request) { described_class.current_request? }

    before do
      ::Current.token_info = token_info
    end

    context 'with a token bound to a workplan session' do
      let(:token_info) { { token_scopes: [:ai_workflows, :"duo_workflow:#{workplan_workflow.id}"] } }

      it { is_expected.to be(true) }

      it 'queries the workflow once per request' do
        described_class.current_request?

        expect { described_class.current_request? }.not_to exceed_query_limit(0)
      end
    end

    context 'with a token bound to another flow' do
      let(:token_info) { { token_scopes: [:ai_workflows, :"duo_workflow:#{other_workflow.id}"] } }

      it { is_expected.to be(false) }
    end

    context 'with a token bound to a session that does not exist' do
      let(:token_info) { { token_scopes: [:ai_workflows, :"duo_workflow:#{non_existing_record_id}"] } }

      it { is_expected.to be(false) }
    end

    context 'with a token not bound to a session' do
      let(:token_info) { { token_scopes: [:ai_workflows] } }

      it { is_expected.to be(false) }
    end

    context 'without a token' do
      let(:token_info) { nil }

      it { is_expected.to be(false) }
    end
  end
end

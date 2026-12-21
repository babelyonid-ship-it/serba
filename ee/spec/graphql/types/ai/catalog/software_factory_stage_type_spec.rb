# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::Ai::Catalog::SoftwareFactoryStageType, feature_category: :dap_triggers do
  include GraphqlHelpers

  it 'has the correct name' do
    expect(described_class.graphql_name).to eq('AiCatalogSoftwareFactoryStage')
  end

  it 'has the expected fields' do
    expected_fields = %w[
      key
      enabled
      manual
      checkpoint
      markMergeRequestsReady
      status
      metadata
      catalogFlowId
      foundationalFlowReference
    ]

    expect(described_class).to have_graphql_fields(*expected_fields)
  end

  it 'skips granular token authorization because the parent authorizes', :aggregate_failures do
    directive = described_class.directives.find { |d| d.is_a?(::Directives::Authz::GranularScope) }

    expect(directive.arguments[:skip_reason]).to eq('parent_authorizes')
    expect(directive.arguments[:parent_authorizes]).to eq(%w[read_ai_catalog_item])
  end

  describe 'flow fields' do
    let(:stage) do
      Gitlab::Ai::DapFactory::ProjectConfiguration::Stage.new(
        key: 'build', enabled: true, manual: false, checkpoint: true, flow: flow,
        mark_merge_requests_ready: false, metadata: nil, status: 'In dev'
      )
    end

    subject(:fields) do
      %i[catalog_flow_id foundational_flow_reference].index_with { |field| resolve_field(field, stage) }
    end

    context 'when the flow is an AI catalog flow ID' do
      let(:flow) { 42 }

      it 'returns the global ID and no foundational flow reference' do
        expect(fields).to eq(
          catalog_flow_id: Gitlab::GlobalId.build(model_name: 'Ai::Catalog::Item', id: 42),
          foundational_flow_reference: nil
        )
      end
    end

    context 'when the flow is a foundational flow reference' do
      let(:flow) { 'developer/v1' }

      it 'returns the reference and no global ID' do
        expect(fields).to eq(catalog_flow_id: nil, foundational_flow_reference: 'developer/v1')
      end
    end

    context 'when the stage has no flow' do
      let(:flow) { nil }

      it 'returns nil for both' do
        expect(fields).to eq(catalog_flow_id: nil, foundational_flow_reference: nil)
      end
    end
  end
end

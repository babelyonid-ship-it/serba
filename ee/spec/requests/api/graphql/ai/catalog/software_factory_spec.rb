# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Querying an AI catalog Software Factory', :with_current_organization,
  feature_category: :dap_triggers do
  include Ai::Catalog::TestHelpers
  include GraphqlHelpers

  let_it_be(:current_user, freeze: false) { create(:user) }

  let_it_be(:project, freeze: false) do
    create(:project, :in_group, developers: current_user, organization: current_organization)
  end

  let_it_be(:factory) { create(:ai_catalog_software_factory, :private, project: project) }

  let(:fields) do
    <<~FIELDS
      id
      itemType
      latestVersion {
        ... on AiCatalogSoftwareFactoryVersion {
          definition
        }
      }
    FIELDS
  end

  let(:query) { graphql_query_for('aiCatalogItem', { id: factory.to_global_id.to_s }, fields) }

  before do
    enable_ai_catalog
  end

  it_behaves_like 'authorizing granular token permissions for GraphQL', :read_ai_catalog_item do
    let(:user) { current_user }
    let(:boundary_object) { project }
    let(:request) { post_graphql(query, current_user: current_user, token: { personal_access_token: pat }) }
  end

  it 'resolves to AiCatalogSoftwareFactory and exposes the version definition' do
    post_graphql(query, current_user: current_user)

    expect(graphql_data_at(:ai_catalog_item)).to include(
      'itemType' => 'SOFTWARE_FACTORY',
      'latestVersion' => { 'definition' => "schema: 2\nname: My factory\n" }
    )
  end

  describe 'the version configuration' do
    let_it_be(:catalog_flow) { create(:ai_catalog_flow, :public, project: project) }

    let_it_be(:content) do
      <<~YAML
        schema: 2
        name: My factory
        status:
          triage: Triage
          plan: Planning
          plan_approved: Approved
          build: In dev
          review: In review
        stages:
          triage:
            enabled: true
          plan:
            enabled: true
            checkpoint: true
            flow: "#{catalog_flow.id}"
          build:
            enabled: true
            flow: developer/v1
            mark_merge_requests_ready: true
          review:
            enabled: true
            manual: true
            reviewer: "@alice"
            max_fix_runs: 3
      YAML
    end

    let_it_be_with_reload(:version) do
      parsed = Gitlab::Ai::DapFactory::ProjectConfiguration::Parsers.parse(content).configuration
      checked = Gitlab::Ai::DapFactory::ProjectConfiguration::DefinitionChecker.new(parsed).check.configuration

      create(:ai_catalog_software_factory_version, item: Ai::Catalog::Item.find(factory.id),
        definition: Gitlab::Ai::DapFactory::ProjectConfiguration::V2::Parser.dump(checked))
    end

    let(:fields) do
      <<~FIELDS
        latestVersion {
          ... on AiCatalogSoftwareFactoryVersion {
            configuration {
              definitionVersion
              planApprovedStatus
              reviewer
              maxFixRuns
              stages {
                key
                enabled
                manual
                checkpoint
                markMergeRequestsReady
                status
                catalogFlowId
                foundationalFlowReference
              }
            }
          }
        }
      FIELDS
    end

    let(:configuration) { graphql_data_at(:ai_catalog_item, :latest_version, :configuration) }

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
      :read_ai_catalog_item do
      let(:user) { current_user }
      let(:boundary_object) { project }
      let(:request) { post_graphql(query, current_user: current_user, token: { personal_access_token: pat }) }
      let(:skipped_data_path) { [:ai_catalog_item, :latest_version, :configuration] }
    end

    it 'exposes the configuration of the version', :aggregate_failures do
      post_graphql(query, current_user: current_user)

      expect(graphql_errors).to be_nil
      expect(configuration).to include(
        'definitionVersion' => 1,
        'planApprovedStatus' => 'Approved',
        'reviewer' => 'alice',
        'maxFixRuns' => 3
      )
      expect(configuration['stages'].pluck('key')).to eq(%w[triage plan build verify review ship])
      expect(configuration['stages']).to include(
        {
          'key' => 'triage', 'enabled' => true, 'manual' => false, 'checkpoint' => false,
          'markMergeRequestsReady' => false, 'status' => 'Triage', 'catalogFlowId' => nil,
          'foundationalFlowReference' => nil
        },
        {
          'key' => 'plan', 'enabled' => true, 'manual' => false, 'checkpoint' => true,
          'markMergeRequestsReady' => false, 'status' => 'Planning',
          'catalogFlowId' => catalog_flow.to_global_id.to_s, 'foundationalFlowReference' => nil
        },
        {
          'key' => 'build', 'enabled' => true, 'manual' => false, 'checkpoint' => false,
          'markMergeRequestsReady' => true, 'status' => 'In dev', 'catalogFlowId' => nil,
          'foundationalFlowReference' => 'developer/v1'
        },
        {
          'key' => 'review', 'enabled' => true, 'manual' => true, 'checkpoint' => true,
          'markMergeRequestsReady' => false, 'status' => 'In review', 'catalogFlowId' => nil,
          'foundationalFlowReference' => nil
        }
      )
    end

    context 'when no parser can load the version' do
      before do
        version.update_column(:schema_version, 2)
      end

      it 'returns null' do
        post_graphql(query, current_user: current_user)

        expect(graphql_errors).to be_nil
        expect(configuration).to be_nil
      end
    end
  end

  context 'when the ai_catalog_dap_factories feature flag is disabled' do
    before do
      stub_feature_flags(ai_catalog_dap_factories: false)
    end

    it 'returns null' do
      post_graphql(query, current_user: current_user)

      expect(graphql_errors).to be_nil
      expect(graphql_data_at(:ai_catalog_item)).to be_nil
    end
  end

  describe 'an unfiltered aiCatalogItems query' do
    let_it_be(:agent) { create(:ai_catalog_agent, :public, project: project) }

    let(:query) do
      <<~GRAPHQL
        query {
          aiCatalogItems {
            nodes {
              id
              itemType
            }
          }
        }
      GRAPHQL
    end

    it 'includes the Software Factory without raising' do
      post_graphql(query, current_user: current_user)

      expect(graphql_errors).to be_nil
      expect(graphql_data_at(:ai_catalog_items, :nodes)).to contain_exactly(
        a_graphql_entity_for(agent, 'itemType' => 'AGENT'),
        a_graphql_entity_for(factory, 'itemType' => 'SOFTWARE_FACTORY')
      )
    end

    context 'when the ai_catalog_dap_factories feature flag is disabled' do
      before do
        stub_feature_flags(ai_catalog_dap_factories: false)
      end

      it 'returns the other items without raising' do
        post_graphql(query, current_user: current_user)

        expect(graphql_errors).to be_nil
        expect(graphql_data_at(:ai_catalog_items, :nodes)).to contain_exactly(
          a_graphql_entity_for(agent, 'itemType' => 'AGENT')
        )
      end
    end
  end
end

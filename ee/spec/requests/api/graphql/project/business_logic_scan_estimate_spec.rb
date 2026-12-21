# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Querying a project\'s Business Logic scan estimate', feature_category: :security_asset_inventories do
  include GraphqlHelpers

  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:other_project) { create(:project, group: group) }
  let_it_be(:developer) { create(:user, developer_of: [project, other_project]) }
  let_it_be(:guest) { create(:user, guest_of: project) }

  let(:query) do
    graphql_query_for(:project, { full_path: project.full_path },
      query_graphql_field(:business_logic_scan_estimate, {}, 'state min max typical model effort label'))
  end

  let(:estimate) { graphql_data_at(:project, :business_logic_scan_estimate) }
  let(:service_result) do
    Security::ScanProfiles::ScanEstimateService::Estimate.new(
      project: project, state: :range, min: 160, max: 370, typical: 290, model: 'claude_sonnet_5_5_vertex',
      effort: 'low', label: 'About 160-370 credits')
  end

  before do
    stub_licensed_features(security_scan_profiles: true)
    allow_next_instance_of(Security::ScanProfiles::ScanEstimateService) do |service|
      allow(service).to receive(:execute).and_return(service_result)
    end
  end

  describe 'granular token permissions' do
    let(:user) { developer }
    let(:boundary_object) { project }
    let(:request) do
      post_graphql(query, token: { personal_access_token: pat })
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL',
      %i[read_project read_security_scan_profiles]
  end

  it 'builds the service for the project and the current user' do
    service = instance_double(Security::ScanProfiles::ScanEstimateService, execute: service_result)
    expect(Security::ScanProfiles::ScanEstimateService)
      .to receive(:new).with(project: project, user: developer).and_return(service)

    post_graphql(query, current_user: developer)
  end

  it 'returns the estimate', :aggregate_failures do
    post_graphql(query, current_user: developer)

    expect(graphql_errors).to be_nil
    expect(estimate).to include('state' => 'RANGE', 'min' => 160, 'max' => 370, 'typical' => 290,
      'model' => 'claude_sonnet_5_5_vertex', 'effort' => 'low')
  end

  context 'when the feature flag is disabled' do
    before do
      stub_feature_flags(security_scan_profile_run: false)
    end

    it 'returns null' do
      post_graphql(query, current_user: developer)

      expect(estimate).to be_nil
    end
  end

  context 'when the feature flag is enabled for the group only' do
    before do
      stub_feature_flags(security_scan_profile_run: group)
    end

    it 'returns the estimate' do
      post_graphql(query, current_user: developer)

      expect(estimate).to include('state' => 'RANGE')
    end
  end

  context 'when the project is in a subgroup and the flag is enabled for the top-level group only' do
    let_it_be(:subgroup) { create(:group, parent: group) }
    let_it_be(:project) { create(:project, group: subgroup) }
    let_it_be(:developer) { create(:user, developer_of: project) }

    before do
      stub_feature_flags(security_scan_profile_run: group)
    end

    it 'returns the estimate' do
      post_graphql(query, current_user: developer)

      expect(estimate).to include('state' => 'RANGE')
    end
  end

  context 'when the estimate is not measured' do
    let(:service_result) do
      Security::ScanProfiles::ScanEstimateService::Estimate.new(
        project: project, state: :not_measured, model: 'claude_mythos_5_1', effort: 'low',
        label: 'Not measured')
    end

    it 'returns null min and max', :aggregate_failures do
      post_graphql(query, current_user: developer)

      expect(graphql_errors).to be_nil
      expect(estimate).to include('state' => 'NOT_MEASURED', 'min' => nil, 'max' => nil)
    end
  end

  context 'when the bl_security setting is disabled on a self-managed instance' do
    before do
      stub_saas_features(gitlab_com_subscriptions: false)
      allow(Ai::FeatureSetting).to receive(:find_by_feature).with(:bl_security)
        .and_return(build(:ai_feature_setting, feature: :bl_security, provider: :disabled))
      allow(Ai::ModelSelection::ModelDefinitions).to receive(:fetch)
        .and_return(instance_double(Ai::ModelSelection::ModelDefinitions, parser: instance_double(
          Gitlab::Ai::ModelSelection::ModelDefinitionResponseParser,
          default_model_ref_for_feature: 'claude_sonnet_5_5_vertex')))
      allow_next_instance_of(Security::ScanProfiles::ScanEstimateService) do |service|
        allow(service).to receive(:execute).and_call_original
      end
    end

    it 'returns a non-null not measured estimate with a null model', :aggregate_failures do
      post_graphql(query, current_user: developer)

      expect(graphql_errors).to be_nil
      expect(estimate).to include('state' => 'NOT_MEASURED', 'model' => nil, 'min' => nil, 'max' => nil,
        'label' => s_('SecurityScanEstimate|Not measured'))
    end
  end

  context 'when the field is selected on two projects in one query' do
    let(:query) do
      fields = [project, other_project].each_with_index.map do |record, index|
        <<~GQL
          project#{index}: project(fullPath: "#{record.full_path}") {
            businessLogicScanEstimate { state }
          }
        GQL
      end

      "query { #{fields.join} }"
    end

    it 'returns the one-project limit error', :aggregate_failures do
      post_graphql(query, current_user: developer)

      expect(graphql_errors.pluck('message')).to include(
        '"businessLogicScanEstimate" field can be requested only for 1 Project(s) at a time.')
      expect(graphql_data_at(:project0, :business_logic_scan_estimate)).to include('state' => 'RANGE')
      expect(graphql_data_at(:project1, :business_logic_scan_estimate)).to be_nil
    end
  end

  context 'when the user cannot read security scan profiles' do
    it 'returns null' do
      post_graphql(query, current_user: guest)

      expect(estimate).to be_nil
    end
  end
end

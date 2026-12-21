# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Querying the Software Factory configuration of a project', feature_category: :dap_triggers do
  include GraphqlHelpers

  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:developer) { create(:user, developer_of: group) }
  let_it_be(:reporter) { create(:user, reporter_of: group) }
  let_it_be(:item) do
    create(:ai_catalog_software_factory, :restricted, project: project,
      versions: build_list(:ai_catalog_software_factory_version, 1, :released, item: nil, version: '1.0.0',
        definition: {
          'schema' => 2, 'name' => 'D',
          'status' => { 'triage' => 'In progress', 'plan_approved' => 'Plan approved' },
          'stages' => {
            'triage' => { 'enabled' => true, 'manual' => false, 'checkpoint' => false,
                          'mark_merge_requests_ready' => false, 'metadata' => { 'marker_label' => 'swf::triaged' } }
          },
          'system' => { 'definition_version' => 1 }, 'yaml_definition' => "schema: 2\nname: D\n"
        }))
  end

  let_it_be_with_reload(:consumer) { create(:ai_catalog_item_consumer, project: project, item: item) }

  let(:current_user) { developer }
  let(:token) { create(:oauth_access_token, user: current_user, scopes: scopes) }
  let(:scopes) { [:api] }
  let(:query) do
    graphql_query_for(:project, { full_path: project.full_path }, <<~FIELDS)
      softwareFactoryConfiguration {
        planApprovedStatus reviewer maxFixRuns
        stages { key enabled manual checkpoint markMergeRequestsReady status metadata }
      }
    FIELDS
  end

  let(:configuration) { graphql_data_at(:project, :software_factory_configuration) }
  let(:triage) { configuration['stages'].find { |stage| stage['key'] == 'triage' } }

  before_all { create(:gitlab_subscription_add_on_purchase, :duo_core, :self_managed) }

  before do
    allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
    ::Ai::Setting.for_organization(project.organization).update!(duo_core_features_enabled: true)
    stub_ee_application_setting(duo_features_enabled: true)
  end

  shared_examples 'returns the configuration of the pinned version' do
    it 'returns the statuses, review settings and stage metadata', :aggregate_failures do
      post_graphql(query, token: { oauth_access_token: token })

      expect_graphql_errors_to_be_empty
      expect(configuration).to include('planApprovedStatus' => 'Plan approved', 'reviewer' => nil)
      expect(triage).to eq('key' => 'triage', 'enabled' => true, 'manual' => false, 'checkpoint' => false,
        'markMergeRequestsReady' => false, 'status' => 'In progress',
        'metadata' => { 'marker_label' => 'swf::triaged' })
    end
  end

  it_behaves_like 'returns the configuration of the pinned version'

  context 'with a token that has only the ai_workflows scope' do
    let(:scopes) { [:ai_workflows] }

    it_behaves_like 'returns the configuration of the pinned version'
  end

  context "with the token of a flow's service account acting for the user" do
    let_it_be(:service_account) do
      create(:user, :service_account, developer_of: project, composite_identity_enforced: true)
    end

    let(:token) do
      create(:oauth_access_token, user: service_account, scopes: ['ai_workflows', "user:#{current_user.id}"])
    end

    it_behaves_like 'returns the configuration of the pinned version'

    context 'when the user cannot read the Software Factory' do
      let(:current_user) { reporter }

      it 'returns nothing' do
        post_graphql(query, token: { oauth_access_token: token })

        expect(configuration).to be_nil
      end
    end
  end

  context 'when the user cannot read the Software Factory' do
    let(:current_user) { reporter }

    it 'returns nothing' do
      post_graphql(query, token: { oauth_access_token: token })

      expect(configuration).to be_nil
    end
  end

  context 'when the user cannot read the Software Factory item' do
    before do
      stub_ability(current_user, item, read_ai_catalog_item: false)
    end

    it 'returns nothing' do
      post_graphql(query, token: { oauth_access_token: token })

      expect_graphql_errors_to_be_empty
      expect(configuration).to be_nil
    end
  end

  context 'when the Software Factory is not enabled in the project' do
    before do
      consumer.update!(enabled: false)
    end

    it 'returns nothing' do
      post_graphql(query, token: { oauth_access_token: token })

      expect_graphql_errors_to_be_empty
      expect(configuration).to be_nil
    end
  end

  context 'with a granular token' do
    let(:user) { developer }
    let(:boundary_object) { project }
    let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

    it_behaves_like 'authorizing granular token permissions for GraphQL',
      [:read_project, :read_ai_catalog_software_factory, :read_ai_catalog_item]

    it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_project do
      let(:parent_data_path) { [:project] }
      let(:field_data_path) { [:project, :software_factory_configuration] }
    end
  end

  context 'when ai_catalog_dap_factories is disabled' do
    before do
      stub_feature_flags(ai_catalog_dap_factories: false)
    end

    it 'returns nothing' do
      post_graphql(query, token: { oauth_access_token: token })

      expect_graphql_errors_to_be_empty
      expect(configuration).to be_nil
    end
  end
end

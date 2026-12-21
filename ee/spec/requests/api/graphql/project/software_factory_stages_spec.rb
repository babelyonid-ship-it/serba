# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Querying the Software Factory stages of a project', feature_category: :dap_triggers do
  include GraphqlHelpers

  let_it_be(:group) { create(:group) }
  let_it_be_with_reload(:project) do
    create(:project, :custom_repo, group: group,
      files: { Gitlab::Ai::DapFactory::Configuration::PATH => {
        'status' => { 'review' => 'Done', 'triage' => 'To do', 'plan' => 'In progress', 'build' => 'In progress' }
      }.to_yaml })
  end

  let_it_be(:other_project) { create(:project, group: group) }
  let_it_be(:developer) { create(:user, developer_of: group) }

  let(:current_user) { developer }
  let(:token) { create(:oauth_access_token, user: current_user, scopes: scopes) }
  let(:scopes) { [:api] }
  let(:query) do
    graphql_query_for(:project, { full_path: project.full_path }, 'softwareFactoryStages { key status }')
  end

  let(:stages) { graphql_data_at(:project, :software_factory_stages) }
  let(:no_stages) { [] }
  let(:file_stages) do
    [
      { 'key' => 'triage', 'status' => 'To do' },
      { 'key' => 'plan', 'status' => 'In progress' },
      { 'key' => 'build', 'status' => 'In progress' },
      { 'key' => 'review', 'status' => 'Done' }
    ]
  end

  before_all { create(:gitlab_subscription_add_on_purchase, :duo_core, :self_managed) }

  before do
    stub_licensed_features(work_item_status: true)
    allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
    ::Ai::Setting.for_organization(project.organization).update!(duo_core_features_enabled: true)
    stub_ee_application_setting(duo_features_enabled: true)
  end

  shared_examples 'returns the stages' do |expected|
    it 'returns the key and status of each enabled stage, in stage order', :aggregate_failures do
      post_graphql(query, token: { oauth_access_token: token })

      expect_graphql_errors_to_be_empty
      expect(stages).to eq(send(expected))
    end
  end

  it_behaves_like 'returns the stages', :file_stages

  context 'with a token that has only the ai_workflows scope' do
    let(:scopes) { [:ai_workflows] }

    it_behaves_like 'returns the stages', :file_stages
  end

  context 'with an enabled Software Factory version' do
    let(:version_stages) { [{ 'key' => 'triage', 'status' => 'To do' }, { 'key' => 'build', 'status' => 'Done' }] }

    before do
      stage = { 'enabled' => true, 'manual' => false, 'checkpoint' => false, 'mark_merge_requests_ready' => false }
      statuses = { 'triage' => 'to do', 'build' => 'Done', 'plan' => 'Done' }
      definition = { 'schema' => 2, 'name' => 'D', 'status' => statuses,
                     'stages' => { 'triage' => stage, 'plan' => stage.merge('enabled' => false), 'build' => stage },
                     'system' => { 'definition_version' => 1 }, 'yaml_definition' => "schema: 2\nname: D\n" }
      item = create(:ai_catalog_software_factory, :restricted, project: project,
        versions: build_list(:ai_catalog_software_factory_version, 1, :released, item: nil, version: '1.0.0',
          definition: definition))
      create(:ai_catalog_item_consumer, project: project, item: item)
    end

    it_behaves_like 'returns the stages', :version_stages

    context 'when the version cannot be read' do
      before do
        Ai::Catalog::ItemConsumer.find_by(project: project).update_column(:pinned_version_prefix, '9.9.9')
        allow(Gitlab::ErrorTracking).to receive(:track_and_raise_for_dev_exception)
      end

      it 'returns an empty list' do
        post_graphql(query, token: { oauth_access_token: token })

        expect_graphql_errors_to_be_empty
        expect(stages).to eq([])
      end
    end
  end

  context 'when the file is invalid' do
    let_it_be(:project) do
      create(:project, :custom_repo, group: group,
        files: { Gitlab::Ai::DapFactory::Configuration::PATH => { 'status' => { 'triage' => 'No such' } }.to_yaml })
    end

    it 'returns an empty list' do
      post_graphql(query, token: { oauth_access_token: token })

      expect_graphql_errors_to_be_empty
      expect(stages).to eq([])
    end
  end

  context 'when the dap_software_factory feature flag is disabled' do
    before do
      stub_feature_flags(dap_software_factory: false)
    end

    it 'returns an empty list' do
      post_graphql(query, token: { oauth_access_token: token })

      expect_graphql_errors_to_be_empty
      expect(stages).to eq([])
    end
  end

  context 'when GitLab Duo features are turned off for the project' do
    before do
      project.project_setting.update!(duo_features_enabled: false)
    end

    it 'returns an empty list' do
      post_graphql(query, token: { oauth_access_token: token })

      expect_graphql_errors_to_be_empty
      expect(stages).to eq([])
    end
  end

  context 'when the query asks for more than one project' do
    let(:query) do
      <<~GRAPHQL
        query {
          first: project(fullPath: "#{project.full_path}") { softwareFactoryStages { key } }
          second: project(fullPath: "#{other_project.full_path}") { softwareFactoryStages { key } }
        }
      GRAPHQL
    end

    it 'returns an error' do
      post_graphql(query, token: { oauth_access_token: token })

      expect_graphql_errors_to_include(
        '"softwareFactoryStages" field can be requested only for 1 Project(s) at a time.')
    end
  end

  context 'when the user cannot read the Software Factory' do
    let(:current_user) { create(:user, reporter_of: group) }

    it_behaves_like 'returns the stages', :no_stages
  end

  context 'when the user is not a member of the public project' do
    let(:current_user) { create(:user) }

    before do
      project.update!(visibility_level: Gitlab::VisibilityLevel::PUBLIC)
    end

    it_behaves_like 'returns the stages', :no_stages
  end

  context 'when the user is not a member of the private project' do
    let(:current_user) { create(:user) }

    before do
      project.update!(visibility_level: Gitlab::VisibilityLevel::PRIVATE)
    end

    it 'returns no project' do
      post_graphql(query, token: { oauth_access_token: token })

      expect(graphql_data_at(:project)).to be_nil
    end
  end

  context 'with a granular token' do
    let(:user) { developer }
    let(:boundary_object) { project }
    let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

    it_behaves_like 'authorizing granular token permissions for GraphQL',
      [:read_project, :read_code, :read_ai_catalog_software_factory]

    context 'when the token can only read the project' do
      let(:pat) do
        create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(boundary_object),
          permissions: %w[read_project])
      end

      it 'returns the project with an empty list', :aggregate_failures do
        request

        expect(graphql_errors).to be_nil
        expect(graphql_data_at(:project)).to be_present
        expect(stages).to eq([])
      end
    end
  end
end

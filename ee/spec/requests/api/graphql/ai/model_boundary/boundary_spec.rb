# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Reading a model boundary', feature_category: :ai_abstraction_layer do
  using RSpec::Parameterized::TableSyntax

  include GraphqlHelpers
  include_context 'with a model boundary catalog'
  include_context 'with an instance licensed to configure AI models'

  let_it_be(:organization) { create(:common_organization) }
  let_it_be(:group) { create(:group, :private, organization: organization) }
  let_it_be(:subgroup) { create(:group, :private, parent: group, organization: organization) }
  let_it_be(:project) { create(:project, :private, group: subgroup, organization: organization) }
  let_it_be(:public_group) { create(:group, :public, organization: organization) }
  let_it_be(:public_project) { create(:project, :public, group: public_group, organization: organization) }
  let_it_be(:root_owner) { create(:user, owner_of: [group, public_group]) }
  let_it_be(:subgroup_owner) { create(:user, owner_of: subgroup) }
  let_it_be(:maintainer) { create(:user, maintainer_of: project) }
  let_it_be(:developer) { create(:user, developer_of: [project, public_project]) }
  let_it_be(:admin) { create(:admin) }

  let(:query) do
    <<~GRAPHQL
      query($fullPath: ID, $instance: Boolean) {
        aiModelBoundary(fullPath: $fullPath, instance: $instance) {
          policyVersion
          excludedDeveloperCountries { country setBy }
          blockedFamilies { family setBy }
          blockedProviders { provider setBy }
          blockedModels { baseModel reason setBy }
          models { nodes { baseModel name family developer developerCountry providers cost status rule setBy } }
          summary { allowed total blockedByRule { rule count } }
        }
      }
    GRAPHQL
  end

  before do
    stub_feature_flags(model_boundary: true)
    allow(Ai::Setting).to receive(:for_current_or_default_organization)
      .and_return(Ai::Setting.new(organization: organization))
  end

  def read_as(user, target)
    post_graphql(query, current_user: user, variables: target)
  end

  def boundary
    graphql_data_at(:ai_model_boundary)
  end

  def resource_not_available
    a_hash_including('message' => Gitlab::Graphql::Authorize::AuthorizeResource::RESOURCE_ACCESS_ERROR)
  end

  describe 'who can read' do
    shared_examples 'a permitted read' do
      it 'returns the boundary of the level' do
        read_as(user, target)

        expect(graphql_errors).to be_nil
        expect(boundary).to include('policyVersion' => 0)
      end
    end

    shared_examples 'a refused read' do
      it 'returns null and the resource-not-available error' do
        read_as(user, target)

        expect(graphql_errors).to include(resource_not_available)
        expect(boundary).to be_nil
      end
    end

    context 'when the user can save the level' do
      where(:user_name, :path_name) do
        :root_owner     | :group
        :root_owner     | :subgroup
        :root_owner     | :project
        :root_owner     | :public_group
        :subgroup_owner | :subgroup
        :subgroup_owner | :project
        :maintainer     | :project
      end

      with_them do
        let(:user) { public_send(user_name) }
        let(:target) { { fullPath: public_send(path_name).full_path } }

        it_behaves_like 'a permitted read'
      end
    end

    context 'when the user cannot save the level' do
      where(:user_name, :path_name) do
        :subgroup_owner | :group
        :maintainer     | :subgroup
        :developer      | :project
        :developer      | :public_project
      end

      with_them do
        let(:user) { public_send(user_name) }
        let(:target) { { fullPath: public_send(path_name).full_path } }

        it_behaves_like 'a refused read'
      end
    end

    context 'when an anonymous visitor reads a public group' do
      let(:user) { nil }
      let(:target) { { fullPath: public_group.full_path } }

      it_behaves_like 'a refused read'
    end

    context 'when an anonymous visitor reads a public project' do
      let(:user) { nil }
      let(:target) { { fullPath: public_project.full_path } }

      it_behaves_like 'a refused read'
    end

    context 'on a self-managed instance' do
      let(:target) { { instance: true } }

      context 'when an administrator reads the instance', :enable_admin_mode do
        let(:user) { admin }

        it_behaves_like 'a permitted read'
      end

      context 'when the root group owner reads the instance' do
        let(:user) { root_owner }

        it_behaves_like 'a refused read'
      end

      context 'when an anonymous visitor reads the instance' do
        let(:user) { nil }

        it_behaves_like 'a refused read'
      end
    end

    context 'on GitLab.com' do
      before do
        stub_saas_features(gitlab_com_subscriptions: true)
      end

      it 'refuses instance: true with an error that says why', :enable_admin_mode do
        read_as(admin, { instance: true })

        expect(graphql_errors).to include(a_hash_including('message' => match(/no instance-level model boundary/)))
        expect(boundary).to be_nil
      end
    end
  end

  context 'with blocks along the chain on a self-managed instance' do
    before do
      create(:ai_model_instance_boundary, organization: organization, policy_version: 5,
        excluded_developer_countries: ['CN'])
      create(:ai_model_boundary, namespace: group, policy_version: 3, blocked_families: ['GPT'],
        blocked_models: [{ 'base_model' => 'claude_opus_5', 'reason' => 'cost' }])
      create(:ai_model_boundary, namespace: subgroup, policy_version: 2, blocked_providers: ['Bedrock'])
    end

    it 'returns the inherited rules of a project, each with the level that set it, under the instance' do
      read_as(root_owner, { fullPath: project.full_path })

      expect(boundary).to include(
        'policyVersion' => 0,
        'excludedDeveloperCountries' => [{ 'country' => 'CN', 'setBy' => 'instance' }],
        'blockedFamilies' => [{ 'family' => 'GPT', 'setBy' => group.full_path }],
        'blockedProviders' => [{ 'provider' => 'Bedrock', 'setBy' => subgroup.full_path }],
        'blockedModels' => [{ 'baseModel' => 'claude_opus_5', 'reason' => 'COST', 'setBy' => group.full_path }])
    end

    it 'gives each model its status, its first blocking rule and that rule\'s setter' do
      read_as(root_owner, { fullPath: project.full_path })

      rows = boundary.dig('models', 'nodes').index_by { |node| node['baseModel'] }

      expect(rows['claude_opus_5']).to include(
        'name' => 'Claude Opus 5', 'family' => 'Claude', 'developer' => 'Anthropic', 'developerCountry' => 'US',
        'providers' => %w[Anthropic Bedrock], 'cost' => '$$',
        'status' => 'BLOCKED', 'rule' => 'boundary.model', 'setBy' => group.full_path)
      expect(rows['gpt_6_astra']).to include('status' => 'BLOCKED', 'rule' => 'boundary.family',
        'setBy' => group.full_path)
      expect(rows['kimi_k3']).to include('status' => 'BLOCKED', 'rule' => 'boundary.provenance', 'setBy' => 'instance')
    end

    it 'returns an allowed model with no rule and no setter' do
      Ai::ModelBoundary.find_by!(namespace: group).update!(blocked_families: [], blocked_models: [])
      Ai::ModelInstanceBoundary.find_by!(organization: organization).update!(excluded_developer_countries: [])

      read_as(root_owner, { fullPath: project.full_path })

      expect(boundary.dig('models', 'nodes').find { |node| node['baseModel'] == 'gpt_6_astra' })
        .to include('status' => 'ALLOWED', 'rule' => nil, 'setBy' => nil)
    end

    it 'returns the whole roster in one page, past the schema\'s default page size' do
      allow(GitlabSchema).to receive(:default_max_page_size).and_return(1)

      read_as(root_owner, { fullPath: project.full_path })

      expect(boundary.dig('models', 'nodes').size).to eq(boundary.dig('summary', 'total')).and be > 1
    end

    it 'returns summary counts that match the roster' do
      read_as(root_owner, { fullPath: project.full_path })

      nodes = boundary.dig('models', 'nodes')
      blocked = nodes.reject { |node| node['status'] == 'ALLOWED' }

      expect(boundary['summary']).to include('total' => nodes.size, 'allowed' => nodes.size - blocked.size)
      expect(boundary['summary']['blockedByRule']).to match_array(
        blocked.group_by { |node| node['rule'] }.map { |rule, rows| { 'rule' => rule, 'count' => rows.size } })
    end

    it 'returns the policy version of each level itself', :enable_admin_mode do
      read_as(admin, { instance: true })

      expect(boundary['policyVersion']).to eq(5)

      { group => 3, subgroup => 2, project => 0 }.each do |level, version|
        read_as(root_owner, { fullPath: level.full_path })

        expect(boundary['policyVersion']).to eq(version)
      end
    end
  end

  it 'keeps the lists and returns an error rather than an empty roster when the catalog cannot be fetched' do
    create(:ai_model_boundary, namespace: group, policy_version: 2, blocked_families: ['Claude'])
    allow(Ai::ModelSelection::ModelDefinitions).to receive(:fetch).and_return(
      Ai::ModelSelection::ModelDefinitions.new(ServiceResponse.error(message: 'down')))

    read_as(root_owner, { fullPath: group.full_path })

    expect(graphql_errors.pluck('message')).to include('The model catalog is unavailable.')
    expect(boundary).to include(
      'policyVersion' => 2, 'blockedFamilies' => [a_hash_including('family' => 'Claude')],
      'models' => nil, 'summary' => nil)
  end

  context 'with the model_boundary flag off' do
    before do
      stub_feature_flags(model_boundary: false)
    end

    it 'returns null and the resource-not-available error' do
      read_as(root_owner, { fullPath: group.full_path })

      expect(graphql_errors).to include(resource_not_available)
      expect(boundary).to be_nil
    end
  end

  describe 'granular token permissions' do
    let(:request) { post_graphql(query, variables: target, token: { personal_access_token: pat }) }

    before do
      create(:ai_model_boundary, namespace: group, blocked_families: ['Kimi'])
    end

    context 'with a group boundary' do
      it_behaves_like 'authorizing granular token permissions for GraphQL', %i[read_model_boundary] do
        let(:user) { root_owner }
        let(:boundary_object) { group }
        let(:target) { { fullPath: group.full_path } }
      end
    end

    context 'with a project boundary' do
      it_behaves_like 'authorizing granular token permissions for GraphQL', %i[read_model_boundary] do
        let(:user) { maintainer }
        let(:boundary_object) { project }
        let(:target) { { fullPath: project.full_path } }
      end
    end

    context 'with the instance boundary on a self-managed instance', :enable_admin_mode do
      before do
        create(:license, plan: License::ULTIMATE_PLAN, cloud: true)
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL', %i[read_model_boundary] do
        let(:user) { admin }
        let(:boundary_object) { :instance }
        let(:target) { { instance: true } }
      end
    end
  end
end

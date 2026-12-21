# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Saving a model boundary', feature_category: :ai_abstraction_layer do
  include GraphqlHelpers
  include_context 'with an instance licensed to configure AI models'

  let_it_be(:organization) { create(:common_organization) }
  let_it_be(:group) { create(:group, :private, organization: organization) }
  let_it_be(:subgroup) { create(:group, :private, parent: group, organization: organization) }
  let_it_be(:project) { create(:project, :private, group: subgroup, organization: organization) }
  let_it_be(:root_owner) { create(:user, owner_of: group) }
  let_it_be(:subgroup_owner) { create(:user, owner_of: subgroup) }
  let_it_be(:maintainer) { create(:user, maintainer_of: project) }
  let_it_be(:developer) { create(:user, developer_of: project) }
  let_it_be(:admin) { create(:admin) }

  let(:lists) { { blockedModels: [{ baseModel: 'gpt_6_astra', reason: 'OTHER' }] } }
  let(:mutation_fields) { 'boundary { policyVersion } errors' }
  let(:boundary_class) { Ai::ModelBoundary }
  let(:boundary_factory) { :ai_model_boundary }

  before do
    stub_feature_flags(model_boundary: true)
    allow(Ai::Setting).to receive(:for_current_or_default_organization)
      .and_return(Ai::Setting.new(organization: organization))
  end

  def mutation_for(target)
    graphql_mutation(:ai_model_boundary_update, target.merge(lists), mutation_fields)
  end

  def save_as(user, target)
    post_graphql_mutation(mutation_for(target), current_user: user)
  end

  def mutation_response
    graphql_mutation_response(:ai_model_boundary_update)
  end

  def resource_not_available
    a_hash_including('message' => Gitlab::Graphql::Authorize::AuthorizeResource::RESOURCE_ACCESS_ERROR)
  end

  shared_examples 'a permitted save' do
    it 'saves the level and returns its next policy version' do
      create(boundary_factory, **level_attributes, policy_version: 3, blocked_families: ['GPT'])

      save_as(user, target)

      expect(graphql_errors).to be_nil
      expect(mutation_response).to eq('boundary' => { 'policyVersion' => 4 }, 'errors' => [])
      expect(boundary_class.find_by!(level_attributes)).to have_attributes(
        policy_version: 4, blocked_families: [],
        blocked_models: [{ 'base_model' => 'gpt_6_astra', 'reason' => 'other' }])
    end
  end

  context 'when the level is saved again before the response is built' do
    let(:lists) { { blockedFamilies: ['GPT'] } }
    let(:mutation_fields) { 'boundary { policyVersion blockedFamilies { family } } errors' }

    it 'returns the version and the lists this save wrote' do
      allow_next_instance_of(Ai::ModelBoundary::UpdateService) do |service|
        allow(service).to receive(:execute).and_wrap_original do |original|
          original.call.tap do
            Ai::ModelBoundary.find_by!(namespace_id: group.id).replace_lists(
              excluded_developer_countries: [], blocked_families: ['Kimi'], blocked_providers: [], blocked_models: [])
          end
        end
      end

      save_as(root_owner, { fullPath: group.full_path })

      expect(mutation_response['boundary']).to eq('policyVersion' => 1, 'blockedFamilies' => [{ 'family' => 'GPT' }])
    end
  end

  shared_examples 'a refused save' do
    it 'returns the resource-not-available error and leaves the stored boundary and its version unchanged' do
      create(boundary_factory, **level_attributes, policy_version: 3, blocked_families: ['GPT'])

      save_as(user, target)

      expect(graphql_errors).to include(resource_not_available)
      expect(mutation_response).to be_nil
      expect(boundary_class.find_by!(level_attributes)).to have_attributes(
        policy_version: 3, blocked_families: ['GPT'], blocked_models: [])
    end
  end

  describe 'who can save' do
    context 'when the root group owner saves the root group' do
      let(:user) { root_owner }
      let(:target) { { fullPath: group.full_path } }
      let(:level_attributes) { { namespace: group } }

      it_behaves_like 'a permitted save'
    end

    context 'when the root group owner saves a project below it' do
      let(:user) { root_owner }
      let(:target) { { fullPath: project.full_path } }
      let(:level_attributes) { { project: project } }

      it_behaves_like 'a permitted save'
    end

    context 'when the subgroup owner saves the subgroup' do
      let(:user) { subgroup_owner }
      let(:target) { { fullPath: subgroup.full_path } }
      let(:level_attributes) { { namespace: subgroup } }

      it_behaves_like 'a permitted save'
    end

    context 'when the subgroup owner saves the root group' do
      let(:user) { subgroup_owner }
      let(:target) { { fullPath: group.full_path } }
      let(:level_attributes) { { namespace: group } }

      it_behaves_like 'a refused save'
    end

    context 'when the project maintainer saves the project' do
      let(:user) { maintainer }
      let(:target) { { fullPath: project.full_path } }
      let(:level_attributes) { { project: project } }

      it_behaves_like 'a permitted save'
    end

    context 'when the project maintainer saves the subgroup' do
      let(:user) { maintainer }
      let(:target) { { fullPath: subgroup.full_path } }
      let(:level_attributes) { { namespace: subgroup } }

      it_behaves_like 'a refused save'
    end

    context 'when a group maintainer saves the group' do
      let(:user) { create(:user, maintainer_of: group) }
      let(:target) { { fullPath: group.full_path } }
      let(:level_attributes) { { namespace: group } }

      it_behaves_like 'a refused save'
    end

    context 'when a project developer saves the project' do
      let(:user) { developer }
      let(:target) { { fullPath: project.full_path } }
      let(:level_attributes) { { project: project } }

      it_behaves_like 'a refused save'
    end

    context 'when an anonymous visitor saves a public group' do
      let_it_be(:public_group) { create(:group, :public, organization: organization) }

      let(:user) { nil }
      let(:target) { { fullPath: public_group.full_path } }
      let(:level_attributes) { { namespace: public_group } }

      it_behaves_like 'a refused save'
    end

    context 'on a self-managed instance' do
      let(:target) { { instance: true } }
      let(:boundary_class) { Ai::ModelInstanceBoundary }
      let(:boundary_factory) { :ai_model_instance_boundary }
      let(:level_attributes) { { organization: organization } }

      context 'when an administrator saves the instance', :enable_admin_mode do
        let(:user) { admin }

        it_behaves_like 'a permitted save'
      end

      context 'when the root group owner saves the instance' do
        let(:user) { root_owner }

        it_behaves_like 'a refused save'
      end
    end

    context 'on GitLab.com' do
      before do
        stub_saas_features(gitlab_com_subscriptions: true)
      end

      it 'refuses instance: true with an error that says why, and stores no row', :enable_admin_mode do
        save_as(admin, { instance: true })

        expect(graphql_errors).to include(a_hash_including('message' => match(/no instance-level model boundary/)))
        expect(mutation_response).to be_nil
        expect(Ai::ModelInstanceBoundary.count).to eq(0)
      end

      it 'still lets the root group owner save the root group' do
        save_as(root_owner, { fullPath: group.full_path })

        expect(mutation_response).to eq('boundary' => { 'policyVersion' => 1 }, 'errors' => [])
      end
    end
  end

  describe 'the audit event' do
    let(:empty_lists) do
      { 'excluded_developer_countries' => [], 'blocked_families' => [], 'blocked_providers' => [],
        'blocked_models' => [] }
    end

    let(:saved_lists) do
      empty_lists.merge('blocked_models' => [{ 'base_model' => 'gpt_6_astra', 'reason' => 'other' }])
    end

    before do
      stub_licensed_features(admin_audit_log: true, audit_events: true, self_hosted_models: true)
    end

    def saved_events(path, user)
      get api(path, user)

      expect(response).to have_gitlab_http_status(:ok)
      json_response.select { |event| event['event_name'] == 'model_governance_updated' }
    end

    shared_examples 'a saved boundary read back from the audit events API' do
      it 'is listed with the level, the lists before and after, and the new policy version' do
        save_as(user, target)
        policy_version = mutation_response.dig('boundary', 'policyVersion')

        event = saved_events(audit_events_path, reader).sole
        expect(event).to include('entity_type' => entity_type, 'entity_id' => entity_id, 'author_id' => user.id)
        expect(event['details']).to include(
          'boundary_level' => level, 'before' => empty_lists, 'after' => saved_lists,
          'policy_version' => policy_version)
        expect(policy_version).to eq(1)
      end
    end

    context 'when the root group is saved' do
      let(:user) { root_owner }
      let(:reader) { root_owner }
      let(:target) { { fullPath: group.full_path } }
      let(:audit_events_path) { "/groups/#{group.id}/audit_events" }
      let(:entity_type) { 'Group' }
      let(:entity_id) { group.id }
      let(:level) { group.full_path }

      it_behaves_like 'a saved boundary read back from the audit events API'
    end

    context 'when a subgroup is saved' do
      let(:user) { subgroup_owner }
      let(:reader) { subgroup_owner }
      let(:target) { { fullPath: subgroup.full_path } }
      let(:audit_events_path) { "/groups/#{subgroup.id}/audit_events" }
      let(:entity_type) { 'Group' }
      let(:entity_id) { subgroup.id }
      let(:level) { subgroup.full_path }

      it_behaves_like 'a saved boundary read back from the audit events API'

      it 'does not show up in the root group audit events' do
        save_as(user, target)

        expect(saved_events("/groups/#{group.id}/audit_events", root_owner)).to be_empty
      end
    end

    context 'when a project is saved' do
      let(:user) { maintainer }
      let(:reader) { root_owner }
      let(:target) { { fullPath: project.full_path } }
      let(:audit_events_path) { "/projects/#{project.id}/audit_events" }
      let(:entity_type) { 'Project' }
      let(:entity_id) { project.id }
      let(:level) { project.full_path }

      it_behaves_like 'a saved boundary read back from the audit events API'
    end

    context 'when the instance is saved', :enable_admin_mode do
      let(:user) { admin }
      let(:reader) { admin }
      let(:target) { { instance: true } }
      let(:audit_events_path) { '/audit_events' }
      let(:entity_type) { 'Gitlab::Audit::InstanceScope' }
      let(:entity_id) { nil }
      let(:level) { 'instance' }

      it_behaves_like 'a saved boundary read back from the audit events API'
    end

    it 'writes no event for a refused save' do
      expect { save_as(developer, { fullPath: project.full_path }) }.not_to change { AuditEventReader.count }
      expect(graphql_errors).to include(resource_not_available)
    end

    it 'writes no event for an invalid save' do
      expect do
        invalid = { fullPath: group.full_path, excludedDeveloperCountries: ['CHN'] }

        post_graphql_mutation(graphql_mutation(:ai_model_boundary_update, invalid, mutation_fields),
          current_user: root_owner)
      end.not_to change { AuditEventReader.count }
    end
  end

  context 'when a parent holds blocks' do
    let(:mutation_fields) { 'boundary { policyVersion excludedDeveloperCountries { country setBy } } errors' }
    let(:lists) { { excludedDeveloperCountries: [] } }

    it 'returns them with the parent as setter, and the child save leaves the parent row as it was' do
      create(:ai_model_boundary, namespace: group, policy_version: 2, excluded_developer_countries: ['CN'])

      save_as(subgroup_owner, { fullPath: subgroup.full_path })

      expect(mutation_response['boundary']).to eq(
        'policyVersion' => 1, 'excludedDeveloperCountries' => [{ 'country' => 'CN', 'setBy' => group.full_path }])
      expect(Ai::ModelBoundary.for_level(group))
        .to have_attributes(policy_version: 2, excluded_developer_countries: ['CN'])
    end
  end

  it 'clears a list sent as null, as it does one left out' do
    create(:ai_model_boundary, namespace: group, policy_version: 1, blocked_families: ['GPT'],
      blocked_models: [{ 'base_model' => 'gpt_6_astra', 'reason' => 'cost' }])

    post_graphql_mutation(
      graphql_mutation(:ai_model_boundary_update,
        { fullPath: group.full_path, excludedDeveloperCountries: nil, blockedFamilies: nil, blockedProviders: nil,
          blockedModels: nil },
        mutation_fields),
      current_user: root_owner)

    expect(mutation_response).to eq('boundary' => { 'policyVersion' => 2 }, 'errors' => [])
    expect(Ai::ModelBoundary.for_level(group)).to have_attributes(blocked_families: [], blocked_models: [])
  end

  it 'stores the save and returns its lists when the catalog is unavailable, with the roster null' do
    allow(Ai::ModelSelection::ModelDefinitions).to receive(:fetch).and_return(
      Ai::ModelSelection::ModelDefinitions.new(ServiceResponse.error(message: 'down')))

    post_graphql_mutation(
      graphql_mutation(:ai_model_boundary_update, { fullPath: group.full_path, blockedFamilies: ['Claude'] },
        'boundary { policyVersion blockedFamilies { family } models { nodes { baseModel } } summary { total } } ' \
          'errors'),
      current_user: root_owner)

    expect(graphql_errors.pluck('message')).to include('The model catalog is unavailable.')
    expect(mutation_response).to eq(
      'boundary' => {
        'policyVersion' => 1, 'blockedFamilies' => [{ 'family' => 'Claude' }], 'models' => nil, 'summary' => nil
      },
      'errors' => [])
    expect(Ai::ModelBoundary.for_level(group)).to have_attributes(policy_version: 1, blocked_families: ['Claude'])
  end

  it 'returns validation errors in the payload and keeps the stored boundary' do
    create(:ai_model_boundary, namespace: group, policy_version: 1)

    post_graphql_mutation(
      graphql_mutation(:ai_model_boundary_update, { fullPath: group.full_path, excludedDeveloperCountries: ['CHN'] },
        mutation_fields),
      current_user: root_owner)

    expect(mutation_response['boundary']).to be_nil
    expect(mutation_response['errors'].join).to include('CHN')
    expect(Ai::ModelBoundary.for_level(group).policy_version).to eq(1)
  end

  it 'refuses a list longer than the model allows at the argument, and stores nothing' do
    families = Array.new(Ai::ModelBoundaryLists::MAX_LIST_ENTRIES + 1) { |i| "family-#{i}" }

    post_graphql_mutation(
      graphql_mutation(:ai_model_boundary_update, { fullPath: group.full_path, blockedFamilies: families },
        mutation_fields),
      current_user: root_owner)

    expect(graphql_errors).to include(a_hash_including('message' => a_string_including('maximum is 100')))
    expect(Ai::ModelBoundary.find_by(namespace: group)).to be_nil
  end

  it 'refuses a request that names neither or both of fullPath and instance, and stores nothing', :enable_admin_mode do
    [{}, { fullPath: group.full_path, instance: true }].each do |target|
      post_graphql_mutation(graphql_mutation(:ai_model_boundary_update, target.merge(lists), mutation_fields),
        current_user: admin)

      expect(graphql_errors).to include(a_hash_including('message' => 'Provide either fullPath or instance: true.'))
    end

    expect(Ai::ModelBoundary.count).to eq(0)
    expect(Ai::ModelInstanceBoundary.count).to eq(0)
  end

  context 'with the model_boundary flag off' do
    before do
      stub_feature_flags(model_boundary: false)
    end

    it 'returns the resource-not-available error and stores nothing' do
      save_as(root_owner, { fullPath: group.full_path })

      expect(graphql_errors).to include(resource_not_available)
      expect(Ai::ModelBoundary.count).to eq(0)
    end
  end

  describe 'granular token permissions' do
    let(:mutation) { mutation_for(target) }
    let(:request) { post_graphql_mutation(mutation, token: { personal_access_token: pat }) }

    shared_examples 'a save authorized by granular token permissions' do
      context 'when only the errors are requested' do
        let(:mutation_fields) { 'errors' }

        it_behaves_like 'authorizing granular token permissions for GraphQL', %i[update_model_boundary]
      end

      context 'when the boundary is requested too' do
        it_behaves_like 'authorizing granular token permissions for GraphQL',
          %i[read_model_boundary update_model_boundary]
      end
    end

    context 'with a group boundary' do
      let(:user) { root_owner }
      let(:boundary_object) { group }
      let(:target) { { fullPath: group.full_path } }

      it_behaves_like 'a save authorized by granular token permissions'
    end

    context 'with a project boundary' do
      let(:user) { maintainer }
      let(:boundary_object) { project }
      let(:target) { { fullPath: project.full_path } }

      it_behaves_like 'a save authorized by granular token permissions'
    end

    context 'with the instance boundary on a self-managed instance', :enable_admin_mode do
      let(:user) { admin }
      let(:boundary_object) { :instance }
      let(:target) { { instance: true } }

      before do
        create(:license, plan: License::ULTIMATE_PLAN, cloud: true)
      end

      it_behaves_like 'a save authorized by granular token permissions'
    end
  end
end

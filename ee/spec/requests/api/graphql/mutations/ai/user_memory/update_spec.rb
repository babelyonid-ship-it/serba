# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'AiUserMemoryUpdate', feature_category: :duo_agent_platform do
  include GraphqlHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group) }

  let(:current_user) { user }
  let(:namespace_id) { group.to_global_id.to_s }
  let(:scope_args) { { namespace_id: namespace_id } }
  let(:content) { 'I prefer concise code reviews' }
  let(:version) { nil }
  let(:mutation) do
    graphql_mutation(
      :ai_user_memory_update,
      scope_args.merge(content: content, version: version),
      'errors conflict userMemory { content version updatedAt }'
    )
  end

  let(:mutation_response) { graphql_mutation_response(:ai_user_memory_update) }

  before_all do
    group.add_developer(user)
  end

  before do
    stub_saas_features(gitlab_com_subscriptions: true)
  end

  context 'when user has access to the group' do
    it_behaves_like 'authorizing granular token permissions for GraphQL', :update_ai_user_memory do
      let(:boundary_object) { :user }
      let(:authz_mutation) do
        graphql_mutation(
          :ai_user_memory_update,
          { namespace_id: namespace_id, content: content, version: version },
          'errors'
        )
      end

      let(:request) { post_graphql_mutation(authz_mutation, token: { personal_access_token: pat }) }
    end

    it 'creates a user memory' do
      post_graphql_mutation(mutation, current_user: current_user)

      expect(response).to have_gitlab_http_status(:success)
      expect(mutation_response['errors']).to be_empty
      expect(mutation_response['userMemory']['content']).to eq(content)
    end

    context 'with a version' do
      let_it_be(:memory) { create(:namespace_ai_user_memory, user: user, namespace: group, content: 'stored') }
      let(:version) { Ai::UserMemory::Service.version_for('stored') }

      it 'updates the memory and returns the new version', :aggregate_failures do
        post_graphql_mutation(mutation, current_user: current_user)

        expect(mutation_response['errors']).to be_empty
        expect(mutation_response['conflict']).to be(false)
        expect(mutation_response['userMemory']).to include(
          'content' => content, 'version' => Ai::UserMemory::Service.version_for(content)
        )
      end

      context 'when the version is stale' do
        let(:version) { Ai::UserMemory::Service.version_for('older') }

        it 'does not write and returns the stored memory as a conflict', :aggregate_failures do
          post_graphql_mutation(mutation, current_user: current_user)

          expect(response).to have_gitlab_http_status(:success)
          expect(mutation_response['conflict']).to be(true)
          expect(mutation_response['errors']).to contain_exactly('The memory changed since you last loaded it.')
          expect(mutation_response['userMemory']).to include(
            'content' => 'stored', 'version' => Ai::UserMemory::Service.version_for('stored')
          )
          expect(memory.reload.content).to eq('stored')
        end
      end

      context 'when the version is null, as if no memory was loaded' do
        let(:version) { nil }

        it 'returns a conflict', :aggregate_failures do
          post_graphql_mutation(mutation, current_user: current_user)

          expect(mutation_response['conflict']).to be(true)
          expect(memory.reload.content).to eq('stored')
        end
      end

      context 'when clearing with a stale version' do
        let(:content) { nil }
        let(:version) { Ai::UserMemory::Service.version_for('older') }

        it 'keeps the memory and returns a conflict', :aggregate_failures do
          expect { post_graphql_mutation(mutation, current_user: current_user) }
            .not_to change { Ai::NamespaceUserMemory.count }

          expect(mutation_response['conflict']).to be(true)
          expect(mutation_response['userMemory']['content']).to eq('stored')
        end
      end
    end

    context 'when the memory was deleted since the page loaded it' do
      let(:version) { Ai::UserMemory::Service.version_for('deleted') }

      it 'returns a conflict with no memory', :aggregate_failures do
        post_graphql_mutation(mutation, current_user: current_user)

        expect(mutation_response['conflict']).to be(true)
        expect(mutation_response['userMemory']).to be_nil
        expect(Ai::NamespaceUserMemory.count).to eq(0)
      end
    end

    context 'when clearing a memory that was deleted since the page loaded it' do
      let(:content) { nil }
      let(:version) { Ai::UserMemory::Service.version_for('deleted') }

      it 'returns a conflict with no memory', :aggregate_failures do
        post_graphql_mutation(mutation, current_user: current_user)

        expect(mutation_response['conflict']).to be(true)
        expect(mutation_response['userMemory']).to be_nil
      end
    end

    context 'when content is null' do
      let(:content) { nil }
      let(:version) { Ai::UserMemory::Service.version_for('to delete') }

      it 'clears the memory' do
        create(:namespace_ai_user_memory, user: user, namespace: group, content: 'to delete')

        expect do
          post_graphql_mutation(mutation, current_user: current_user)
        end.to change { Ai::NamespaceUserMemory.count }.by(-1)

        expect(mutation_response['errors']).to be_empty
        expect(mutation_response['userMemory']).to be_nil
      end
    end
  end

  context 'when user has no access to a private group' do
    let_it_be(:private_group) { create(:group, :private) }
    let(:namespace_id) { private_group.to_global_id.to_s }

    it_behaves_like 'a mutation that returns a top-level access error'
  end

  context 'with a token bound to a session in another top-level group' do
    let_it_be(:session_group) { create(:group, developers: user) }
    let_it_be(:workflow) do
      create(:duo_workflows_workflow, user: user, project: create(:project, group: session_group))
    end

    let(:token) { create(:oauth_access_token, user: user, scopes: [:api, "duo_workflow:#{workflow.id}"]) }

    before do
      stub_ability(user, workflow, read_duo_workflow: true)
    end

    it 'does not write the memory', :aggregate_failures do
      post_graphql_mutation(mutation, current_user: nil, token: { oauth_access_token: token })

      expect_graphql_errors_to_include(Gitlab::Graphql::Authorize::AuthorizeResource::RESOURCE_ACCESS_ERROR)
      expect(Ai::NamespaceUserMemory.where(user: user)).not_to exist
    end
  end

  context 'with a token bound to an interactive session in the same group' do
    let_it_be(:workflow) do
      create(:duo_workflows_workflow, user: user, project: create(:project, group: group),
        allow_agent_to_request_user: true)
    end

    let(:token) { create(:oauth_access_token, user: user, scopes: [:api, "duo_workflow:#{workflow.id}"]) }

    before do
      stub_ability(user, workflow, read_duo_workflow: true)
    end

    it 'writes the memory', :aggregate_failures do
      post_graphql_mutation(mutation, current_user: nil, token: { oauth_access_token: token })

      expect(response).to have_gitlab_http_status(:success)
      expect(mutation_response['errors']).to be_empty
      expect(mutation_response['userMemory']['content']).to eq(content)
    end
  end

  context 'with a token bound to an autonomous session in the same group' do
    let_it_be(:workflow) do
      create(:duo_workflows_workflow, user: user, project: create(:project, group: group),
        allow_agent_to_request_user: false)
    end

    let(:token) { create(:oauth_access_token, user: user, scopes: [:api, "duo_workflow:#{workflow.id}"]) }

    before do
      stub_ability(user, workflow, read_duo_workflow: true)
    end

    it 'does not write the memory', :aggregate_failures do
      post_graphql_mutation(mutation, current_user: nil, token: { oauth_access_token: token })

      expect_graphql_errors_to_include(Gitlab::Graphql::Authorize::AuthorizeResource::RESOURCE_ACCESS_ERROR)
      expect(Ai::NamespaceUserMemory.where(user: user)).not_to exist
    end
  end

  context 'when user is only a member of a subgroup without projects in a private root group' do
    let_it_be(:private_root) { create(:group, :private) }
    let_it_be(:subgroup) { create(:group, :private, parent: private_root) }
    let(:namespace_id) { private_root.to_global_id.to_s }

    before_all do
      subgroup.add_developer(user)
    end

    it 'creates a user memory for the root group' do
      expect do
        post_graphql_mutation(mutation, current_user: current_user)
      end.to change { Ai::NamespaceUserMemory.where(user: user, namespace: private_root).count }.by(1)

      expect(mutation_response['errors']).to be_empty
      expect(mutation_response['userMemory']['content']).to eq(content)
    end

    context 'when the root group enforces SAML SSO and the user has no SSO session' do
      let_it_be(:saml_provider) { create(:saml_provider, group: private_root, enabled: true, enforced_sso: true) }

      around do |example|
        session = { 'warden.user.user.key' => [[user.id], user.authenticatable_salt] }
        Gitlab::Session.with_session(session) { example.run }
      end

      before do
        stub_licensed_features(group_saml: true)
      end

      it_behaves_like 'a mutation that returns a top-level access error'

      it 'does not create a memory' do
        expect do
          post_graphql_mutation(mutation, current_user: current_user)
        end.not_to change { Ai::NamespaceUserMemory.count }
      end
    end
  end

  context 'when user is not a member of a public group' do
    let_it_be(:public_group) { create(:group, :public) }
    let(:namespace_id) { public_group.to_global_id.to_s }

    it_behaves_like 'a mutation that returns a top-level access error'
  end

  context 'on self-managed' do
    before do
      stub_saas_features(gitlab_com_subscriptions: false)
    end

    it 'creates an organization user memory' do
      expect do
        post_graphql_mutation(mutation, current_user: current_user)
      end.to change { Ai::OrganizationUserMemory.where(user: user, organization: group.organization).count }.by(1)

      expect(mutation_response['errors']).to be_empty
      expect(mutation_response['userMemory']['content']).to eq(content)
    end

    context 'when user has no access to a private group' do
      let_it_be(:private_group) { create(:group, :private) }
      let(:namespace_id) { private_group.to_global_id.to_s }

      it_behaves_like 'a mutation that returns a top-level access error'

      it 'does not create a memory' do
        expect do
          post_graphql_mutation(mutation, current_user: current_user)
        end.not_to change { Ai::OrganizationUserMemory.count }
      end
    end

    context 'with organizationId' do
      let_it_be(:organization) { create(:organization) }
      let(:scope_args) { { organization_id: organization.to_global_id.to_s } }

      context 'when user belongs to the organization' do
        before_all do
          create(:organization_user, organization: organization, user: user)
        end

        it 'creates an organization user memory' do
          expect do
            post_graphql_mutation(mutation, current_user: current_user)
          end.to change { Ai::OrganizationUserMemory.where(user: user, organization: organization).count }.by(1)

          expect(mutation_response['errors']).to be_empty
          expect(mutation_response['userMemory']['content']).to eq(content)
        end
      end

      context 'when user does not belong to the organization' do
        it_behaves_like 'a mutation that returns a top-level access error'

        it 'does not create a memory' do
          expect do
            post_graphql_mutation(mutation, current_user: current_user)
          end.not_to change { Ai::OrganizationUserMemory.count }
        end
      end

      context 'when the organization does not exist' do
        let(:scope_args) { { organization_id: "gid://gitlab/Organizations::Organization/#{non_existing_record_id}" } }

        it_behaves_like 'a mutation that returns a top-level access error'
      end
    end
  end

  context 'with organizationId on GitLab.com' do
    let_it_be(:organization) { create(:organization) }
    let(:scope_args) { { organization_id: organization.to_global_id.to_s } }

    before_all do
      create(:organization_user, organization: organization, user: user)
    end

    it_behaves_like 'a mutation that returns a top-level access error'
  end

  context 'with both namespaceId and organizationId' do
    let(:scope_args) { { namespace_id: namespace_id, organization_id: group.organization.to_global_id.to_s } }

    it 'returns an argument error' do
      post_graphql_mutation(mutation, current_user: current_user)

      expect_graphql_errors_to_include(/namespaceId, organizationId/)
    end
  end

  context 'without namespaceId or organizationId' do
    let(:scope_args) { {} }

    it 'returns an argument error' do
      post_graphql_mutation(mutation, current_user: current_user)

      expect_graphql_errors_to_include(/namespaceId, organizationId/)
    end
  end

  context 'when user is not logged in' do
    let(:current_user) { nil }

    it_behaves_like 'a mutation that returns a top-level access error'
  end

  context 'when feature flag is disabled' do
    before do
      stub_feature_flags(duo_user_memory: false)
    end

    it_behaves_like 'a mutation that returns a top-level access error'
  end

  context 'when namespace does not exist' do
    let(:namespace_id) { "gid://gitlab/Namespace/#{non_existing_record_id}" }

    it_behaves_like 'a mutation that returns a top-level access error'
  end
end

# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.currentUser.aiUserMemory', feature_category: :duo_agent_platform do
  include GraphqlHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group, :private) }
  let_it_be(:organization) { create(:organization) }

  let(:current_user) { user }
  let(:scope_args) { { namespace_id: group.to_global_id.to_s } }
  let(:query) do
    graphql_query_for(
      :current_user, {}, query_graphql_field(:ai_user_memory, scope_args, 'content version updatedAt createdAt')
    )
  end

  let(:ai_user_memory) { graphql_data_at(:current_user, :ai_user_memory) }

  before_all do
    group.add_developer(user)
    create(:organization_user, organization: organization, user: user)
  end

  context 'on GitLab.com' do
    before do
      stub_saas_features(gitlab_com_subscriptions: true)
    end

    context 'when a memory is stored for the group' do
      before_all do
        create(:namespace_ai_user_memory, user: user, namespace: group, content: 'concise reviews')
      end

      it 'returns the memory' do
        post_graphql(query, current_user: current_user)

        expect(ai_user_memory).to include(
          'content' => 'concise reviews', 'version' => Ai::UserMemory::Service.version_for('concise reviews')
        )
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL', [:read_user, :read_ai_user_memory] do
        let(:boundary_object) { :user }
        let(:request) { post_graphql(query, token: { personal_access_token: pat }) }
      end

      context 'when the feature flag is disabled' do
        before do
          stub_feature_flags(duo_user_memory: false)
        end

        it 'returns null' do
          post_graphql(query, current_user: current_user)

          expect(ai_user_memory).to be_nil
        end
      end

      context 'with an OAuth token', :aggregate_failures do
        before do
          post_graphql(query, current_user: nil, token: { oauth_access_token: token })
        end

        context 'with the ai_workflows scope' do
          let(:token) { create(:oauth_access_token, user: user, scopes: [:ai_workflows]) }

          it 'returns the memory' do
            expect(graphql_errors).to be_nil
            expect(ai_user_memory).to include('content' => 'concise reviews')
          end
        end

        context 'with scopes outside api, read_api and ai_workflows' do
          let(:token) { create(:oauth_access_token, user: user, scopes: [:read_user, :mcp]) }

          it 'rejects the token' do
            expect(response).to have_gitlab_http_status(:unauthorized)
            expect_graphql_errors_to_include('Invalid token')
          end
        end

        context 'with a composite identity token not bound to a session' do
          let(:service_account) do
            create(:user, :service_account, composite_identity_enforced: true, developer_of: group)
          end

          let(:token) do
            create(:oauth_access_token, user: service_account, scopes: [:ai_workflows, "user:#{user.id}"])
          end

          it 'returns null' do
            expect(graphql_errors).to be_nil
            expect(ai_user_memory).to be_nil
          end
        end
      end

      context 'with a GitLab Duo Agent Platform session token' do
        let_it_be(:project) { create(:project, group: group) }
        let_it_be(:other_group) { create(:group, :private, developers: user) }
        let_it_be(:workflow) { create(:duo_workflows_workflow, user: user, project: project) }
        let_it_be(:session_scope) { "duo_workflow:#{workflow.id}" }

        def returned_memory(token)
          post_graphql(query, current_user: nil, token: { oauth_access_token: token })

          expect(graphql_errors).to be_nil
          ai_user_memory
        end

        before do
          allow(::Gitlab::Llm::StageCheck).to receive(:available?).with(any_args).and_return(true)
          allow_next_instance_of(::Ai::UserAuthorizer) do |authorizer|
            allow(authorizer).to receive_messages(allowed_to_use?: true, allowed_to_use_for_resource?: true)
          end
          create(:namespace_ai_user_memory, user: user, namespace: other_group, content: 'other group prefs')
        end

        it "returns the memory to the session's composite identity token" do
          service_account = create(:user, :service_account, composite_identity_enforced: true, developer_of: group)
          token = create(:oauth_access_token, user: service_account,
            scopes: [:ai_workflows, session_scope, "user:#{user.id}"])

          expect(returned_memory(token)).to include('content' => 'concise reviews')
        end

        it "returns null when the session's service account is not a member of the session's project" do
          service_account = create(:user, :service_account, composite_identity_enforced: true)
          token = create(:oauth_access_token, user: service_account,
            scopes: [:ai_workflows, session_scope, "user:#{user.id}"])

          expect(returned_memory(token)).to be_nil
        end

        context 'when the namespace is not the top-level group of the session' do
          let(:scope_args) { { namespace_id: other_group.to_global_id.to_s } }

          it 'returns null to a token bound to the session' do
            token = create(:oauth_access_token, user: user, scopes: [:ai_workflows, session_scope])

            expect(returned_memory(token)).to be_nil
          end

          it 'returns the memory to a token not bound to a session' do
            token = create(:oauth_access_token, user: user, scopes: [:ai_workflows])

            expect(returned_memory(token)).to include('content' => 'other group prefs')
          end
        end
      end
    end

    it 'returns null when no memory is stored' do
      post_graphql(query, current_user: current_user)

      expect(ai_user_memory).to be_nil
    end

    context 'when the user is not a member of the group' do
      let(:scope_args) { { namespace_id: create(:group, :public).to_global_id.to_s } }

      it 'returns null' do
        post_graphql(query, current_user: current_user)

        expect(ai_user_memory).to be_nil
      end
    end

    context 'when the namespace is a subgroup' do
      let(:scope_args) { { namespace_id: create(:group, :private, parent: group).to_global_id.to_s } }

      it 'returns null' do
        create(:namespace_ai_user_memory, user: user, namespace: group, content: 'concise reviews')

        post_graphql(query, current_user: current_user)

        expect(ai_user_memory).to be_nil
      end
    end

    context 'with organizationId' do
      let(:scope_args) { { organization_id: organization.to_global_id.to_s } }

      it 'returns null' do
        create(:organization_ai_user_memory, user: user, organization: organization, content: 'org prefs')

        post_graphql(query, current_user: current_user)

        expect(ai_user_memory).to be_nil
      end
    end
  end

  context 'on self-managed' do
    before do
      stub_saas_features(gitlab_com_subscriptions: false)
    end

    context 'with organizationId' do
      let(:scope_args) { { organization_id: organization.to_global_id.to_s } }

      it 'returns the organization memory' do
        create(:organization_ai_user_memory, user: user, organization: organization, content: 'org prefs')

        post_graphql(query, current_user: current_user)

        expect(ai_user_memory).to include('content' => 'org prefs')
      end

      context 'with a composite identity token acting for the user', :aggregate_failures do
        let_it_be(:org_project) { create(:project, group: create(:group, :private, organization: organization)) }
        let_it_be(:workflow) { create(:duo_workflows_workflow, user: user, project: org_project) }

        let(:service_account) do
          create(:user, :service_account, composite_identity_enforced: true, developer_of: org_project)
        end

        let(:token) do
          create(:oauth_access_token, user: service_account,
            scopes: [:ai_workflows, "duo_workflow:#{workflow.id}", "user:#{user.id}"])
        end

        before_all do
          org_project.add_developer(user)
        end

        before do
          allow(::Gitlab::Llm::StageCheck).to receive(:available?).with(any_args).and_return(true)
          allow_next_instance_of(::Ai::UserAuthorizer) do |authorizer|
            allow(authorizer).to receive_messages(allowed_to_use?: true, allowed_to_use_for_resource?: true)
          end
          create(:organization_ai_user_memory, user: user, organization: organization, content: 'org prefs')
        end

        it 'returns the memory to a token bound to a session in the organization' do
          post_graphql(query, current_user: nil, token: { oauth_access_token: token })

          expect(graphql_errors).to be_nil
          expect(ai_user_memory).to include('content' => 'org prefs')
        end

        it 'returns null when the token is not bound to a session' do
          unbound_token = create(:oauth_access_token, user: service_account, scopes: [:ai_workflows, "user:#{user.id}"])

          post_graphql(query, current_user: nil, token: { oauth_access_token: unbound_token })

          expect(graphql_errors).to be_nil
          expect(ai_user_memory).to be_nil
        end
      end

      context 'when the user does not belong to the organization' do
        let(:scope_args) { { organization_id: create(:organization).to_global_id.to_s } }

        it 'returns null' do
          post_graphql(query, current_user: current_user)

          expect(ai_user_memory).to be_nil
        end
      end
    end

    context 'with namespaceId' do
      it 'returns the memory of the group organization' do
        create(:organization_ai_user_memory, user: user, organization: group.organization, content: 'org prefs')

        post_graphql(query, current_user: current_user)

        expect(ai_user_memory).to include('content' => 'org prefs')
      end
    end
  end

  context 'with both namespaceId and organizationId' do
    let(:scope_args) do
      { namespace_id: group.to_global_id.to_s, organization_id: organization.to_global_id.to_s }
    end

    it 'returns an argument error' do
      post_graphql(query, current_user: current_user)

      expect_graphql_errors_to_include(/namespaceId, organizationId/)
    end
  end

  context 'without namespaceId or organizationId' do
    let(:query) do
      graphql_query_for(:current_user, {}, query_graphql_field(:ai_user_memory, {}, 'content'))
    end

    it 'returns an argument error' do
      post_graphql(query, current_user: current_user)

      expect_graphql_errors_to_include(/namespaceId, organizationId/)
    end
  end
end

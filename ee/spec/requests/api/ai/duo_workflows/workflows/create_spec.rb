# frozen_string_literal: true

require 'spec_helper'
require 'gitlab/duo_workflow_service'

RSpec.describe API::Ai::DuoWorkflows::Workflows, :with_current_organization, feature_category: :runner_execution do # rubocop:disable RSpec/SpecFilePathFormat -- split from workflows_spec.rb by endpoint
  include_context 'with Duo Workflows API setup'

  def code_review_context(surface:)
    [{ Category: 'code_review_context', Content: Gitlab::Json.dump(surface: surface) }]
  end

  describe 'POST /ai/duo_workflows/workflows' do
    let(:path) { "/ai/duo_workflows/workflows" }
    let(:container) { { project_id: project.id } }
    let(:params) do
      {
        agent_privileges: agent_privileges,
        pre_approved_agent_privileges: pre_approved_agent_privileges,
        workflow_definition: workflow_definition,
        allow_agent_to_request_user: allow_agent_to_request_user,
        image: "example.com/example-image:latest",
        environment: "web",
        ai_catalog_item_consumer_id: nil
      }.merge(container)
    end

    before do
      # The shared context's composite identity stub makes every `user` request look like a flow's.
      stub_feature_flags(ai_flow_trigger_chaining: false)

      allow_next_instance_of(Ai::UsageQuotaService) do |instance|
        allow(instance).to receive(:execute).and_return(
          ServiceResponse.success
        )
      end
    end

    it_behaves_like 'a per-user Duo session rate limit', :duo_workflow_session_create do
      let(:rate_limited_request) { post api(path, user), params: params }
      let(:rate_limited_side_effect) { -> { Ai::DuoWorkflows::Workflow.count } }
    end

    # Nobody asked Rails to execute the flow, so the client executes it with the
    # user's own token. The governance matrix is covered in
    # ee/spec/services/ai/duo_workflows/flow_execution_authorizer_spec.rb; these
    # examples cover the seams: params wiring, and that the container does not
    # change the outcome.
    shared_examples 'a client-executed flow create' do
      it 'creates a session that runs as the user, not a service account' do
        expect do
          post api(path, user), params: params
        end.to change { Ai::DuoWorkflows::Workflow.count }.by(1)

        expect(response).to have_gitlab_http_status(:created)

        created_workflow = Ai::DuoWorkflows::Workflow.last
        expect(created_workflow.workflow_definition).to eq('developer/v1')
        expect(created_workflow.service_account_id).to be_nil
        expect(created_workflow.environment).to eq('ide')
      end

      it 'does not consult the per-container flow allowlist' do
        expect(Ability).not_to receive(:allowed?).with(user, :execute_ai_catalog_item, anything)

        post api(path, user), params: params

        expect(response).to have_gitlab_http_status(:created)
      end

      # The client picks the flow it runs, so the session's first checkpoint records it.
      it 'records no started flow' do
        post api(path, user), params: params

        expect(response).to have_gitlab_http_status(:created)
        expect(Ai::DuoWorkflows::Workflow.last.flow_metadata_json).to be_nil
      end

      context 'when the caller asks GitLab to execute the flow' do
        let(:params) { super().merge(start_workflow: true) }

        it 'stays catalog-governed and is forbidden without an item consumer' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:forbidden)
        end
      end
    end

    context 'when a foundational flow is client-executed' do
      let_it_be(:developer_catalog_item) do
        create(:ai_catalog_item, :flow, :public, foundational_flow_reference: 'developer/v1')
      end

      let(:workflow_definition) { 'developer/v1' }
      let(:params) { super().merge(environment: 'ide') }

      before do
        allow(::Ai::Catalog::FoundationalFlow.developer_v1).to receive(:catalog_item)
          .and_return(developer_catalog_item)
      end

      context 'when the run is outside a project' do
        let(:container) { { namespace_id: group.id } }

        context 'with agentic chat access stubbed' do
          before do
            allow(Ability).to receive(:allowed?).and_call_original
            allow(Ability).to receive(:allowed?).with(user, :access_duo_agentic_chat, group).and_return(true)
          end

          it_behaves_like 'a client-executed flow create'

          it 'scopes the session to the namespace' do
            post api(path, user), params: params

            created_workflow = Ai::DuoWorkflows::Workflow.last
            expect(created_workflow.namespace).to eq(group)
            expect(created_workflow.project).to be_nil
          end

          context 'with the IID of a work item of the group as issue_id' do
            let_it_be(:group_work_item) { create(:work_item, :epic, namespace: group) }

            before do
              stub_licensed_features(epics: true)
            end

            it 'links the work item' do
              post api(path, user), params: params.merge(issue_id: group_work_item.iid)

              expect(response).to have_gitlab_http_status(:created)
              expect(Ai::DuoWorkflows::Workflow.last.issue_id).to eq(group_work_item.id)
            end
          end

          # See `waived` in ee/spec/services/ai/duo_workflows/flow_execution_authorizer_spec.rb.
          it 'creates the session when the owner disabled foundational flows' do
            group.namespace_settings.update!(duo_foundational_flows_enabled: false)

            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:created)
          end
        end

        # Exercises the real GroupPolicy rather than stubbing it, so a policy regression
        # cannot pass unnoticed.
        context 'with the real agentic chat policy' do
          before do
            stub_licensed_features(ai_features: true, agentic_chat: true, ai_workflows: true)
            allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_call_original
            allow(::Gitlab::Llm::StageCheck).to receive(:available?)
              .with(group, :agentic_chat).and_return(true)
            allow(::Gitlab::Llm::StageCheck).to receive(:available?)
              .with(group, :duo_workflow).and_return(true)
          end

          it 'creates the session' do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:created)
          end

          # The configurable minimum role for execution, not the asynchronous one.
          it 'is forbidden when the minimum role for execution excludes the user' do
            ::Ai::Setting.for_organization(group.organization)
              .update!(minimum_access_level_execute: ::Gitlab::Access::MAINTAINER)

            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:forbidden)
          end
        end
      end

      context 'when the run is inside a project' do
        # No :repository trait - this context never touches git, and seeding another
        # Gitaly repository from a let_it_be leaks state into later spec files.
        let_it_be_with_reload(:unlisted_project) { create(:project, group: group, developers: user) }

        let(:container) { { project_id: unlisted_project.id } }

        before do
          unlisted_project.update!(duo_features_enabled: true)
          allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_call_original
          allow(::Gitlab::Llm::StageCheck).to receive(:available?)
            .with(unlisted_project, :duo_workflow).and_return(true)
        end

        context 'with agentic chat access stubbed' do
          before do
            allow(Ability).to receive(:allowed?).and_call_original
            allow(Ability).to receive(:allowed?)
              .with(user, :access_duo_agentic_chat, unlisted_project).and_return(true)
          end

          it_behaves_like 'a client-executed flow create'

          it 'scopes the session to the project' do
            post api(path, user), params: params

            expect(Ai::DuoWorkflows::Workflow.last.project).to eq(unlisted_project)
          end

          it 'sends the user, not a service account, as the AI Gateway subject' do
            expect(Gitlab::AiGateway).to receive(:public_headers)
              .with(hash_including(subject: user)).and_return({})

            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:created)
          end

          # :create_duo_workflow_for_ci carries the minimum role for asynchronous execution,
          # which must not reach a run the caller performs itself.
          context 'when the minimum role for asynchronous execution excludes the user' do
            before do
              ::Ai::Setting.for_organization(unlisted_project.organization)
                .update!(minimum_access_level_execute_async: ::Gitlab::Access::MAINTAINER)
            end

            it 'creates the session, because the run is not asynchronous execution' do
              expect(Ability).not_to receive(:allowed?)
                .with(user, :create_duo_workflow_for_ci, unlisted_project)

              post api(path, user), params: params

              expect(response).to have_gitlab_http_status(:created)
            end
          end
        end

        # Exercises the real agentic chat policy rather than stubbing it, so a policy
        # regression cannot pass unnoticed.
        context 'with the real agentic chat policy' do
          before do
            stub_licensed_features(ai_features: true, agentic_chat: true, ai_workflows: true)
            allow(::Gitlab::Llm::StageCheck).to receive(:available?)
              .with(unlisted_project, :agentic_chat).and_return(true)
          end

          it 'creates the session' do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:created)
          end
        end

        # Regression: a valid Duo seat held in another namespace, used in a project
        # whose namespace has no seat. A client-executed flow must allow it, as chat did.
        # https://gitlab.com/gitlab-org/gitlab/-/issues/623975
        context 'when the Duo seat is in another namespace' do
          before do
            allow(Ability).to receive(:allowed?).and_call_original
            allow(Ability).to receive(:allowed?)
              .with(user, :access_duo_agentic_chat, unlisted_project).and_return(true)
            allow(Ability).to receive(:allowed?)
              .with(user, :duo_workflow, unlisted_project).and_return(false)
          end

          it 'creates the session' do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:created)
          end
        end
      end
    end

    context 'when identity verification is required' do
      include_context 'when identity verification blocks the user'

      it 'refuses before reaching the service', :aggregate_failures do
        expect(::Ai::DuoWorkflows::CreateWorkflowService).not_to receive(:new)

        expect { post api(path, user), params: params }.not_to change { Ai::DuoWorkflows::Workflow.count }

        expect(response).to have_gitlab_http_status(:forbidden)
        expect(json_response['message']).to include('Identity verification is required')
      end
    end

    context 'when workflow is chat' do
      let_it_be(:default_organization) { create(:organization) }

      let(:workflow_definition) { 'chat' }

      before do
        allow(Gitlab::AiGateway).to receive(:public_headers)
          .with(hash_including(user: user, ai_feature_name: :duo_workflow,
            unit_primitive_name: :duo_agent_platform))
          .and_return({ 'x-gitlab-enabled-feature-flags' => 'test-feature' })
        allow(Ability).to receive(:allowed?).and_call_original
        allow(Ability).to receive(:allowed?).with(user, :access_duo_agentic_chat, project).and_return(true)

        allow(::Organizations::Organization).to receive(:default_organization).and_return(default_organization)
      end

      it 'creates the Ai::DuoWorkflows::Workflow' do
        expect do
          post api(path, user), params: params
          expect(response).to have_gitlab_http_status(:created)
        end.to change { Ai::DuoWorkflows::Workflow.count }.by(1)

        created_workflow = Ai::DuoWorkflows::Workflow.last

        expect(created_workflow.workflow_definition).to eq(workflow_definition)
      end

      it 'persists execution_mode: client for a chat session the caller runs itself' do
        post api(path, user), params: params

        expect(response).to have_gitlab_http_status(:created)
        expect(Ai::DuoWorkflows::Workflow.last.execution_mode).to eq('client')
      end

      context 'when the caller asks GitLab to execute the chat' do
        let(:params) { super().merge(start_workflow: true) }

        it 'is forbidden and creates no session' do
          expect { post api(path, user), params: params }.not_to change { Ai::DuoWorkflows::Workflow.count }

          expect(response).to have_gitlab_http_status(:forbidden)
        end
      end

      context 'when another foundational agent is started as a CI workflow' do
        let(:workflow_definition) { 'analytics_agent/v1' }
        let(:params) { super().merge(start_workflow: true, environment: 'ambient', goal: 'Summarize') }

        it 'creates a background session and starts it', :aggregate_failures do
          allow(Gitlab::AiGateway).to receive(:public_headers).and_return({})
          allow_next_instance_of(::Ai::DuoWorkflow::DuoWorkflowService::Client) do |client|
            allow(client).to receive(:generate_token).and_return(ServiceResponse.success(payload: { token: 'token' }))
          end
          allow_next_instance_of(::Ai::DuoWorkflows::CreateOauthAccessTokenService) do |service|
            allow(service).to receive(:execute).and_return(ServiceResponse.success(
              payload: { oauth_access_token: instance_double(Doorkeeper::AccessToken, plaintext_token: 'oauth') }
            ))
          end
          start_service = instance_double(::Ai::DuoWorkflows::StartWorkflowService,
            execute: ServiceResponse.success(payload: { workload_id: 7 }))
          allow(::Ai::DuoWorkflows::StartWorkflowService).to receive(:new).and_return(start_service)

          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:created)
          created_workflow = Ai::DuoWorkflows::Workflow.last
          expect(created_workflow.workflow_definition).to eq('analytics_agent/v1')
          expect(created_workflow).to be_executed_by_background
          expect(::Ai::DuoWorkflows::StartWorkflowService).to have_received(:new).with(
            workflow: created_workflow,
            params: hash_including(workflow_id: created_workflow.id, goal: 'Summarize')
          )
          expect(start_service).to have_received(:execute)
        end

        context 'when the user is a Reporter' do
          let_it_be(:reporter) { create(:user, reporter_of: project) }

          before do
            allow(Ability).to receive(:allowed?).with(reporter, :access_duo_agentic_chat, project).and_return(true)
          end

          it 'is forbidden and creates no session', :aggregate_failures do
            expect(::Ai::DuoWorkflows::CreateWorkflowService).not_to receive(:new)

            expect { post api(path, reporter), params: params }.not_to change { Ai::DuoWorkflows::Workflow.count }

            expect(response).to have_gitlab_http_status(:forbidden)
            expect(json_response['message'])
              .to eq('403 Forbidden - You do not have permission to start this agent as a CI workflow')
          end
        end
      end

      context 'when user has no governing namespace' do
        include_context 'with user governing namespace' do
          let(:governing_namespace) { nil }
        end

        it 'creates the workflow successfully with nil governing_namespace_id' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:created)
        end

        it 'does not push duo_agentic_chat_prefer_mcp_tools feature flag' do
          allow(Gitlab::AiGateway).to receive(:push_feature_flag).and_call_original

          post api(path, user), params: params

          expect(Gitlab::AiGateway).not_to have_received(:push_feature_flag)
            .with(:duo_agentic_chat_prefer_mcp_tools, anything)
        end
      end

      context 'when user has a governing namespace' do
        include_context 'with user governing namespace' do
          let(:governing_namespace) { group }
        end

        before do
          stub_feature_flags(duo_agentic_chat_prefer_mcp_tools: group)
          allow(Gitlab::AiGateway).to receive(:push_feature_flag).and_call_original
        end

        it 'pushes duo_agentic_chat_prefer_mcp_tools feature flag for the governing namespace' do
          post api(path, user), params: params

          expect(Gitlab::AiGateway).to have_received(:push_feature_flag)
            .with(:duo_agentic_chat_prefer_mcp_tools, group)
        end
      end

      context 'with namespace-level workflow' do
        let(:container) { { namespace_id: group.id } }

        before do
          allow(Ability).to receive(:allowed?).with(user, :access_duo_agentic_chat, group).and_return(true)
        end

        it 'creates a workflow' do
          post api(path, user), params: params

          created_workflow = Ai::DuoWorkflows::Workflow.last
          expect(json_response['id']).to eq(created_workflow.id)
          expect(json_response['namespace_id']).to eq(created_workflow.namespace.id)
          expect(json_response['namespace_id']).to eq(group.id)
          expect(json_response['project_id']).to be_nil
        end
      end

      context 'when the user is only a member of a project under the namespace' do
        let_it_be(:top_level_group) { create(:group, :private) }
        let_it_be(:subgroup) { create(:group, :private, parent: top_level_group) }
        let_it_be(:subgroup_project) { create(:project, group: subgroup, maintainers: user) }

        let(:container) { { namespace_id: top_level_group.id } }

        before do
          allow(Ability).to receive(:allowed?).with(user, :access_duo_agentic_chat, top_level_group).and_return(true)
        end

        it 'creates a workflow in the namespace' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:created)
          expect(json_response['namespace_id']).to eq(top_level_group.id)
        end
      end

      context 'when the user is only a member of a subgroup under the namespace' do
        let_it_be(:top_level_group) { create(:group, :private) }
        let_it_be(:subgroup) { create(:group, :private, parent: top_level_group, maintainers: user) }
        let_it_be(:subgroup_project) { create(:project, group: subgroup) }

        let(:container) { { namespace_id: top_level_group.id } }

        before do
          allow(Ability).to receive(:allowed?).with(user, :access_duo_agentic_chat, top_level_group).and_return(true)
        end

        it 'creates a workflow in the namespace' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:created)
          expect(json_response['namespace_id']).to eq(top_level_group.id)
        end
      end

      context 'when the user can only see the namespace because of its visibility' do
        where(:visibility) { %i[public internal] }

        with_them do
          let(:visible_group) { create(:group, visibility) }
          let(:container) { { namespace_id: visible_group.id } }

          it 'returns not found error' do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:not_found)
            expect(json_response['message']).to eq('404 Namespace Not Found')
          end
        end
      end

      context 'when neither project_id nor namespace_id are specified' do
        let(:container) { {} }

        context 'when user has a default duo namespace' do
          let(:default_namespace) { create(:group) }

          before do
            default_namespace.add_developer(user)
            allow(::Gitlab::Llm::StageCheck).to receive(:available?).with(default_namespace,
              :agentic_chat).and_return(true)
            user.user_preference.update!(duo_default_namespace_id: default_namespace.id)
            allow(Ability).to receive(:allowed?).and_call_original
            allow(Ability).to receive(:allowed?).with(user, :access_duo_agentic_chat,
              default_namespace).and_return(true)
          end

          it 'creates a workflow using the default namespace' do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:created)
            created_workflow = Ai::DuoWorkflows::Workflow.last
            expect(json_response['id']).to eq(created_workflow.id)
            expect(json_response['namespace_id']).to eq(default_namespace.id)
            expect(json_response['project_id']).to be_nil
          end
        end

        context 'when user has no default duo namespace' do
          before do
            allow_any_instance_of(UserPreference).to receive(:duo_default_namespace_with_fallback).and_return(nil) # rubocop:disable RSpec/AnyInstanceOf -- user is reloaded during request
          end

          it 'returns error' do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:bad_request)
            expect(response.body).to include('No default namespace found')
          end
        end

        context 'when user cannot access their default duo namespace' do
          let(:inaccessible_namespace) { create(:group, :private) }

          before do
            # User is NOT a member of this private namespace
            allow_any_instance_of(UserPreference).to receive(:duo_default_namespace_with_fallback).and_return(inaccessible_namespace) # rubocop:disable RSpec/AnyInstanceOf -- user is reloaded during request
          end

          it 'returns forbidden error' do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:forbidden)
            expect(response.body).to include('Access to the container is not allowed')
          end
        end
      end

      context 'when both project_id and namespace_id are specified' do
        let(:container) { { project_id: project.id, namespace_id: group.id } }

        it 'uses project_id and ignores namespace_id' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:created)

          created_workflow = Ai::DuoWorkflows::Workflow.last
          expect(json_response['id']).to eq(created_workflow.id)
          expect(json_response['project_id']).to eq(created_workflow.project.id)
          expect(json_response['project_id']).to eq(project.id)
          expect(json_response['namespace_id']).to be_nil
        end
      end

      context 'when project_id does not exist' do
        let(:container) { { project_id: non_existing_record_id } }

        it 'returns not found error' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:not_found)
        end
      end

      context 'when namespace_id does not exist' do
        let(:container) { { namespace_id: non_existing_record_id } }

        it 'returns not found error' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:not_found)
        end
      end

      # Real Duo access checks, so the namespace whose access rules apply is exercised.
      # The API does not push the namespace into the request context, so only the
      # policy subject can scope the check to the requested group.
      context 'when the namespace restricts agentic chat by group membership', :saas do
        let_it_be(:allowed_subgroup) { create(:group, parent: group) }
        let_it_be(:default_namespace) { create(:group, developers: user) }

        let(:container) { { namespace_id: group.id } }

        include_context 'with duo features enabled and agentic chat available for group on SaaS'

        before_all do
          create(:gitlab_subscription, :premium, namespace: group)
          create(:ai_namespace_feature_access_rules, :duo_agent_platform,
            root_namespace: group, through_namespace: allowed_subgroup)
        end

        before do
          # rubocop:disable RSpec/AnyInstanceOf -- user is reloaded during request
          allow_any_instance_of(User).to receive(:allowed_to_use).and_call_original
          allow_any_instance_of(UserPreference).to receive(:duo_default_namespace_with_fallback)
            .and_return(default_namespace)
          # rubocop:enable RSpec/AnyInstanceOf
          allow(::Ai::DuoWorkflow).to receive(:duo_agent_platform_available?).and_return(true)
        end

        it 'denies access using the rules of the namespace, not of the default Duo namespace' do
          expect { post api(path, user), params: params }.not_to change { Ai::DuoWorkflows::Workflow.count }

          expect(response).to have_gitlab_http_status(:forbidden)
          expect(json_response['message']).to include('forbidden to access agentic chat')
        end

        context 'when the user is a member of the allowed subgroup' do
          before_all do
            allowed_subgroup.add_developer(user)
          end

          it 'creates the workflow' do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:created)
            expect(json_response['namespace_id']).to eq(group.id)
          end
        end
      end
    end

    context 'when success' do
      before do
        allow(Gitlab::AiGateway).to receive(:public_headers)
          .with(hash_including(user: user, ai_feature_name: :duo_workflow,
            unit_primitive_name: :duo_agent_platform))
          .and_return({ 'x-gitlab-enabled-feature-flags' => 'test-feature' })
      end

      it 'creates the Ai::DuoWorkflows::Workflow' do
        expect do
          post api(path, user), params: params
          expect(response).to have_gitlab_http_status(:created)
        end.to change { Ai::DuoWorkflows::Workflow.count }.by(1)

        expect(json_response['id']).to eq(Ai::DuoWorkflows::Workflow.last.id)
        expect(json_response['environment']).to eq("web")
        expect(response.headers['X-Gitlab-Enabled-Feature-Flags']).to include('test-feature')

        created_workflow = Ai::DuoWorkflows::Workflow.last

        expect(created_workflow.agent_privileges).to eq(agent_privileges)
        # READ_WRITE_FILES resolves to Ask on web, so it does not survive the clamp.
        expect(created_workflow.pre_approved_agent_privileges).to eq([])
        expect(created_workflow.workflow_definition).to eq(workflow_definition)
        expect(created_workflow.allow_agent_to_request_user).to eq(allow_agent_to_request_user)
        expect(created_workflow.image).to eq("example.com/example-image:latest")
        expect(created_workflow.environment).to eq("web")
      end

      it_behaves_like 'an endpoint with the AI users per IP limit' do
        subject { post api(path, user), params: params }
      end

      it_behaves_like 'authorizing granular token permissions', :create_duo_workflow do
        let(:boundary_object) { :user }
        let(:request) { post api(path, personal_access_token: pat), params: params }
      end

      context 'with namespace-level workflow' do
        let(:container) { { namespace_id: group.id } }

        it 'creates a namespace-level workflow' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:created)
        end
      end

      context 'when agent_privileges is not provided' do
        let(:params) { { project_id: project.id } }

        it 'creates a workflow with the default agent_privileges' do
          post api(path, user), params: params
          expect(response).to have_gitlab_http_status(:created)

          created_workflow = Ai::DuoWorkflows::Workflow.last

          expect(created_workflow.agent_privileges).to match_array(
            ::Ai::DuoWorkflows::Workflow::AgentPrivileges::DEFAULT_PRIVILEGES +
            [::Ai::DuoWorkflows::Workflow::AgentPrivileges::START_FLOWS,
              ::Ai::DuoWorkflows::Workflow::AgentPrivileges::READ_ONLY_FILES]
          )
        end
      end

      context 'when a foundational flow is requested without agent_privileges' do
        let(:privileges) { ::Ai::DuoWorkflows::Workflow::AgentPrivileges }
        # Declares a pre-approved list narrower than its privileges.
        let(:flow) { ::Ai::Catalog::FoundationalFlow.slack_assistant_v1 }
        let(:params) { { project_id: project.id, workflow_definition: flow.foundational_flow_reference } }

        it "uses the flow's declared privileges and leaves the environment unset" do
          post api(path, user), params: params
          expect(response).to have_gitlab_http_status(:created)

          created_workflow = Ai::DuoWorkflows::Workflow.last
          expect(created_workflow.agent_privileges).to match_array(flow.agent_privileges)
          expect(created_workflow.pre_approved_agent_privileges).to eq(flow.pre_approved_agent_privileges)
          expect(created_workflow.environment).to be_nil
        end

        context 'when the tool rules deny one of the declared privileges' do
          before do
            allowed = privileges::ALL_PRIVILEGES.keys - [privileges::READ_WRITE_GITLAB]

            allow_next_instance_of(::Ai::ToolRules::ResolutionService) do |service|
              allow(service).to receive(:execute).and_return(ServiceResponse.success(payload: {
                agent_privileges: allowed, pre_approved_agent_privileges: allowed
              }))
            end
          end

          it 'narrows the declared privileges' do
            post api(path, user), params: params
            expect(response).to have_gitlab_http_status(:created)

            expect(Ai::DuoWorkflows::Workflow.last.agent_privileges)
              .to match_array(flow.agent_privileges - [privileges::READ_WRITE_GITLAB])
          end
        end

        context 'when the client sends only pre_approved_agent_privileges' do
          let(:flow) { ::Ai::Catalog::FoundationalFlow.fix_pipeline_v1 }
          let(:params) { super().merge(pre_approved_agent_privileges: [privileges::READ_ONLY_GITLAB]) }

          before do
            # Pre-approve everything, so only the client value can narrow the list.
            all = privileges::ALL_PRIVILEGES.keys

            allow_next_instance_of(::Ai::ToolRules::ResolutionService) do |service|
              allow(service).to receive(:execute).and_return(ServiceResponse.success(payload: {
                agent_privileges: all, pre_approved_agent_privileges: all
              }))
            end
          end

          it 'keeps them and defaults the privileges from the flow' do
            post api(path, user), params: params
            expect(response).to have_gitlab_http_status(:created)

            created_workflow = Ai::DuoWorkflows::Workflow.last
            expect(created_workflow.agent_privileges).to match_array(flow.agent_privileges)
            expect(created_workflow.pre_approved_agent_privileges).to eq([privileges::READ_ONLY_GITLAB])
          end

          context 'when they include a privilege the flow does not declare' do
            let(:params) do
              super().merge(pre_approved_agent_privileges: [privileges::READ_ONLY_GITLAB, privileges::RUN_MCP_TOOLS])
            end

            it 'drops it instead of failing' do
              post api(path, user), params: params
              expect(response).to have_gitlab_http_status(:created)

              expect(Ai::DuoWorkflows::Workflow.last.pre_approved_agent_privileges)
                .to eq([privileges::READ_ONLY_GITLAB])
            end
          end
        end

        context 'when the client sends null privilege lists' do
          let(:flow) { ::Ai::Catalog::FoundationalFlow.fix_pipeline_v1 }

          before do
            all = privileges::ALL_PRIVILEGES.keys

            allow_next_instance_of(::Ai::ToolRules::ResolutionService) do |service|
              allow(service).to receive(:execute).and_return(ServiceResponse.success(payload: {
                agent_privileges: all, pre_approved_agent_privileges: all
              }))
            end
          end

          # Grape coerces null to an empty list, so the session gets no privileges.
          it 'creates the session with no privileges' do
            post api(path, user),
              params: params.merge(agent_privileges: nil, pre_approved_agent_privileges: nil), as: :json
            expect(response).to have_gitlab_http_status(:created)

            created_workflow = Ai::DuoWorkflows::Workflow.last
            expect(created_workflow.agent_privileges).to eq([])
            expect(created_workflow.pre_approved_agent_privileges).to eq([])
          end
        end

        %w[ide chat chat_partial].each do |environment|
          context "when the session is local (#{environment})" do
            let(:params) { super().merge(environment: environment) }

            it 'limits the platform defaults to the declared privileges' do
              post api(path, user), params: params
              expect(response).to have_gitlab_http_status(:created)

              created_workflow = Ai::DuoWorkflows::Workflow.last
              # RUN_MCP_TOOLS, in the platform defaults, is never capped.
              expect(created_workflow.agent_privileges)
                .to match_array(
                  [privileges::READ_ONLY_GITLAB, privileges::READ_WRITE_GITLAB, privileges::RUN_MCP_TOOLS]
                )
              # The DB column default, limited to what the flow declares.
              expect(created_workflow.pre_approved_agent_privileges).to eq([privileges::READ_ONLY_GITLAB])
            end
          end
        end

        context 'when the session is local and ungoverned' do
          let(:params) { super().merge(environment: 'ide') }

          before do
            stub_feature_flags(duo_workflow_local_tool_governance: false)
          end

          # The flow declares START_FLOWS, which the platform defaults do not include.
          it 'grants no privilege beyond the platform defaults' do
            post api(path, user), params: params
            expect(response).to have_gitlab_http_status(:created)

            created_workflow = Ai::DuoWorkflows::Workflow.last
            expect(created_workflow.agent_privileges)
              .to match_array(
                [privileges::READ_ONLY_GITLAB, privileges::READ_WRITE_GITLAB, privileges::RUN_MCP_TOOLS]
              )
            expect(created_workflow.pre_approved_agent_privileges).to eq([privileges::READ_ONLY_GITLAB])
          end

          context 'when the flow pre-approves everything it declares' do
            let(:flow) { ::Ai::Catalog::FoundationalFlow.fix_pipeline_v1 }

            it 'keeps the column-default pre-approvals instead' do
              post api(path, user), params: params
              expect(response).to have_gitlab_http_status(:created)

              created_workflow = Ai::DuoWorkflows::Workflow.last
              expect(created_workflow.agent_privileges)
                .to match_array(flow.agent_privileges + [privileges::RUN_MCP_TOOLS])
              expect(created_workflow.pre_approved_agent_privileges)
                .to match_array([privileges::READ_WRITE_FILES, privileges::READ_ONLY_GITLAB])
            end
          end
        end

        context 'when the client narrows a flow that pre-approves everything it declares' do
          let(:flow) { ::Ai::Catalog::FoundationalFlow.fix_pipeline_v1 }

          before do
            # Pre-approve everything, so only this endpoint can narrow the lists.
            all = privileges::ALL_PRIVILEGES.keys

            allow_next_instance_of(::Ai::ToolRules::ResolutionService) do |service|
              allow(service).to receive(:execute).and_return(ServiceResponse.success(payload: {
                agent_privileges: all, pre_approved_agent_privileges: all
              }))
            end
          end

          it 'pre-approves only the granted privileges' do
            post api(path, user), params: params.merge(
              agent_privileges: [privileges::READ_ONLY_GITLAB, privileges::RUN_COMMANDS, privileges::START_FLOWS]
            )
            expect(response).to have_gitlab_http_status(:created)

            created_workflow = Ai::DuoWorkflows::Workflow.last
            expect(created_workflow.agent_privileges)
              .to match_array([privileges::READ_ONLY_GITLAB, privileges::RUN_COMMANDS])
            expect(created_workflow.pre_approved_agent_privileges)
              .to match_array([privileges::READ_ONLY_GITLAB, privileges::RUN_COMMANDS])
          end

          it 'keeps the read-only form of a declared read-write privilege, pre-approved' do
            post api(path, user), params: params.merge(
              agent_privileges: [privileges::READ_ONLY_FILES, privileges::READ_ONLY_GITLAB]
            )
            expect(response).to have_gitlab_http_status(:created)

            created_workflow = Ai::DuoWorkflows::Workflow.last
            expect(created_workflow.agent_privileges)
              .to match_array([privileges::READ_ONLY_FILES, privileges::READ_ONLY_GITLAB])
            expect(created_workflow.pre_approved_agent_privileges)
              .to match_array([privileges::READ_ONLY_FILES, privileges::READ_ONLY_GITLAB])
          end
        end

        context 'when the client sends agent_privileges' do
          let(:params) { super().merge(agent_privileges: [privileges::READ_ONLY_GITLAB]) }

          it 'keeps the client privileges' do
            post api(path, user), params: params
            expect(response).to have_gitlab_http_status(:created)

            expect(Ai::DuoWorkflows::Workflow.last.agent_privileges).to eq([privileges::READ_ONLY_GITLAB])
          end

          context 'when they include a privilege the flow does not declare' do
            let(:params) do
              super().merge(agent_privileges: [privileges::READ_ONLY_GITLAB, privileges::RUN_COMMANDS])
            end

            %w[ambient ide].each do |environment|
              it "drops it for the #{environment} environment" do
                post api(path, user), params: params.merge(environment: environment)
                expect(response).to have_gitlab_http_status(:created)

                created_workflow = Ai::DuoWorkflows::Workflow.last
                expect(created_workflow.agent_privileges).to eq([privileges::READ_ONLY_GITLAB])
                expect(created_workflow.pre_approved_agent_privileges).to eq([privileges::READ_ONLY_GITLAB])
              end
            end
          end
        end

        context 'when a local client requests MCP tools for a flow that does not declare them' do
          let(:flow) { ::Ai::Catalog::FoundationalFlow.developer_v1 }
          let(:requested) { privileges::DEFAULT_PRIVILEGES + [privileges::START_FLOWS] }
          let(:params) do
            super().merge(environment: 'ide', agent_privileges: requested, pre_approved_agent_privileges: requested)
          end

          before do
            stub_feature_flags(duo_workflow_local_tool_governance: false)
          end

          it 'keeps RUN_MCP_TOOLS granted and pre-approved, and still drops START_FLOWS' do
            post api(path, user), params: params
            expect(response).to have_gitlab_http_status(:created)

            created_workflow = Ai::DuoWorkflows::Workflow.last
            expect(created_workflow.agent_privileges).to include(privileges::RUN_MCP_TOOLS)
            expect(created_workflow.pre_approved_agent_privileges).to include(privileges::RUN_MCP_TOOLS)
            expect(created_workflow.agent_privileges).not_to include(privileges::START_FLOWS)
          end
        end

        context 'when workflow_definition is not a foundational flow' do
          let(:params) { { project_id: project.id, workflow_definition: 'software_development' } }

          it 'keeps the tool-rule defaults' do
            post api(path, user), params: params
            expect(response).to have_gitlab_http_status(:created)

            expect(Ai::DuoWorkflows::Workflow.last.agent_privileges).to include(privileges::START_FLOWS)
          end

          context 'when a local client sends agent_privileges' do
            let(:client_privileges) { [privileges::READ_ONLY_GITLAB, privileges::RUN_MCP_TOOLS] }
            let(:params) { super().merge(environment: 'ide', agent_privileges: client_privileges) }

            it 'keeps the client privileges' do
              post api(path, user), params: params
              expect(response).to have_gitlab_http_status(:created)

              expect(Ai::DuoWorkflows::Workflow.last.agent_privileges).to match_array(client_privileges)
            end
          end
        end
      end

      context 'when pre_approved_agent_privileges is not provided' do
        let(:params) do
          {
            project_id: project.id,
            agent_privileges: ::Ai::DuoWorkflows::Workflow::AgentPrivileges::DEFAULT_PRIVILEGES
          }
        end

        it 'creates a workflow with the resolved pre_approved_agent_privileges' do
          post api(path, user), params: params
          expect(response).to have_gitlab_http_status(:created)

          created_workflow = Ai::DuoWorkflows::Workflow.last
          # READ_ONLY_FILES is resolved as pre-approved too, but DEFAULT_PRIVILEGES does not
          # request it, so the clamp intersects it off the row (fix tracked in
          # https://gitlab.com/gitlab-org/gitlab/-/issues/630742). The JWT allow list is a
          # separate channel and still carries the file reads to the session.
          expect(created_workflow.pre_approved_agent_privileges).to match_array(
            [Ai::DuoWorkflows::Workflow::AgentPrivileges::READ_ONLY_GITLAB]
          )
        end

        context 'when the client also requests READ_ONLY_FILES' do
          let(:params) do
            {
              project_id: project.id,
              agent_privileges: ::Ai::DuoWorkflows::Workflow::AgentPrivileges::DEFAULT_PRIVILEGES +
                [::Ai::DuoWorkflows::Workflow::AgentPrivileges::READ_ONLY_FILES]
            }
          end

          # Pins the default itself: READ_ONLY_FILES is dropped above only because the client
          # did not ask for it, not because it was never pre-approved.
          it 'keeps the resolved READ_ONLY_FILES pre-approval' do
            post api(path, user), params: params
            expect(response).to have_gitlab_http_status(:created)

            expect(Ai::DuoWorkflows::Workflow.last.pre_approved_agent_privileges).to match_array([
              Ai::DuoWorkflows::Workflow::AgentPrivileges::READ_ONLY_GITLAB,
              Ai::DuoWorkflows::Workflow::AgentPrivileges::READ_ONLY_FILES
            ])
          end
        end
      end

      context 'when pre_approved_agent_privileges has invalid privilege' do
        let(:params) do
          {
            project_id: project.id,
            agent_privileges: [::Ai::DuoWorkflows::Workflow::AgentPrivileges::READ_WRITE_FILES],
            pre_approved_agent_privileges: [999]
          }
        end

        it 'returns bad request' do
          post api(path, user), params: params
          expect(response).to have_gitlab_http_status(:bad_request)
        end
      end

      context 'when pre_approved_agent_privileges contains privilege not in agent_privileges' do
        let(:params) do
          {
            project_id: project.id,
            agent_privileges: [::Ai::DuoWorkflows::Workflow::AgentPrivileges::READ_WRITE_FILES],
            pre_approved_agent_privileges: [::Ai::DuoWorkflows::Workflow::AgentPrivileges::READ_ONLY_GITLAB]
          }
        end

        it 'returns bad request' do
          post api(path, user), params: params
          expect(response).to have_gitlab_http_status(:bad_request)
        end
      end

      context 'when allow_agent_to_request_user is not provided' do
        it 'creates a workflow with the default of true' do
          post api(path, user), params: params.except(:allow_agent_to_request_user)
          expect(response).to have_gitlab_http_status(:created)

          created_workflow = Ai::DuoWorkflows::Workflow.last
          expect(created_workflow.allow_agent_to_request_user).to be(true)
        end
      end

      context 'when workflow definition is not provided' do
        let(:params) { { project_id: project.id } }

        it 'creates a workflow with the default workflow_definition' do
          post api(path, user), params: params
          expect(response).to have_gitlab_http_status(:created)

          created_workflow = Ai::DuoWorkflows::Workflow.last
          expect(created_workflow.workflow_definition).to eq('software_development')
        end
      end

      context 'when authenticated with a token that has the ai_workflows scope' do
        it 'is forbidden' do
          post api(path, oauth_access_token: ai_workflows_oauth_token), params: params

          expect(response).to have_gitlab_http_status(:forbidden)
        end
      end

      context 'with project path params' do
        let(:params) { { project_id: project.full_path } }

        it 'is successful' do
          expect do
            post api(path, user), params: params
            expect(response).to have_gitlab_http_status(:created)
          end.to change { Ai::DuoWorkflows::Workflow.count }.by(1)
          expect(response).to have_gitlab_http_status(:created)
        end
      end

      context 'when environment is chat_partial' do
        let(:params) { { project_id: project.id, environment: 'chat_partial' } }

        it 'creates a workflow with chat_partial environment' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:created)
          created_workflow = Ai::DuoWorkflows::Workflow.last
          expect(created_workflow.environment).to eq('chat_partial')
        end
      end

      context 'when source param is provided' do
        it 'keeps the client-surface values released clients send' do
          # Released Duo CLI / Language Server builds send these literals; removing one
          # returns 400 on every session create from those clients. See
          # https://gitlab.com/gitlab-org/gitlab/-/work_items/612068.
          expect(::Ai::DuoWorkflows::Workflow::CLIENT_SOURCE_TYPES.keys)
            .to include(:duo_cli_interactive, :duo_cli_run, :duo_cli_acp, :ide_extension)
        end

        context "with valid values" do
          it 'creates the workflow with the source persisted as source_type' do
            ::Ai::DuoWorkflows::Workflow::CLIENT_SOURCE_TYPES.keys.map(&:to_s).each do |action_source|
              request_params = params.merge(source: action_source)

              post api(path, user), params: request_params

              expect(response).to have_gitlab_http_status(:created)
              expect(Ai::DuoWorkflows::Workflow.find(json_response['id']).source_type).to eq(action_source)
            end
          end

          it 'tracks the session created event with source in additional_properties' do
            ::Ai::DuoWorkflows::Workflow::CLIENT_SOURCE_TYPES.keys.map(&:to_s).each do |action_source|
              request_params = params.merge(source: action_source)

              expect { post api(path, user), params: request_params }
                .to trigger_internal_events('agent_platform_session_created')
                      .with(
                        category: 'Ai::DuoWorkflows::CreateWorkflowService',
                        user: user,
                        project: project,
                        additional_properties: { source: action_source }
                      )
            end
          end
        end

        context 'with a server-only value' do
          it 'rejects it even though it is a valid source_type' do
            ::Ai::DuoWorkflows::Workflow::SERVER_SOURCE_TYPES.keys.map(&:to_s).each do |server_source|
              post api(path, user), params: params.merge(source: server_source)

              expect(response).to have_gitlab_http_status(:bad_request)
            end
          end
        end

        context 'with an invalid value' do
          let(:invalid_source) { 'invalid_source' }
          let(:params) { super().merge(source: invalid_source) }

          it 'does not create the workflow' do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:bad_request)
          end

          it 'does not track the session event with source in additional_properties' do
            expect { post api(path, user), params: params }
              .not_to trigger_internal_events('agent_platform_session_created')
                    .with(
                      category: 'Ai::DuoWorkflows::CreateWorkflowService',
                      user: user,
                      project: project,
                      additional_properties: { source: invalid_source }
                    )
          end
        end
      end

      context 'when source param is not an allowed value' do
        let(:params) { super().merge(source: 'not_a_valid_source') }

        it 'returns a bad request error' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:bad_request)
          expect(json_response['error']).to eq('source does not have a valid value')
        end
      end

      context 'when source param is not provided' do
        it 'tracks the session created event without source in additional_properties' do
          expect { post api(path, user), params: params }
            .to trigger_internal_events('agent_platform_session_created')
                  .with(
                    category: 'Ai::DuoWorkflows::CreateWorkflowService',
                    user: user,
                    project: project,
                    additional_properties: {}
                  )
        end
      end

      it_behaves_like 'issue and merge request association for workflows'

      include_examples 'container resolution for workflows'
    end

    context 'when failure' do
      shared_examples 'workflow access is forbidden' do
        it 'workflow access is forbidden' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:forbidden)
        end
      end

      context 'with a project where the user is not a developer' do
        let(:user) { create(:user, guest_of: project) }

        it_behaves_like 'workflow access is forbidden'
      end

      context 'when duo_features_enabled settings is turned off' do
        before do
          project.project_setting.update!(duo_features_enabled: false)
          project.reload
        end

        it_behaves_like 'workflow access is forbidden'
      end

      context 'when there are not enough credits' do
        before do
          allow_next_instance_of(Ai::UsageQuotaService) do |instance|
            allow(instance).to receive(:execute).and_return(
              ServiceResponse.error(message: "Usage quota exceeded", reason: :usage_quota_exceeded)
            )
          end
        end

        it_behaves_like 'workflow access is forbidden'
      end

      context 'with namespace-level workflow' do
        let(:container) { { namespace_id: group.id } }

        before do
          group.namespace_settings.update!(duo_features_enabled: false)
          group.reload
        end

        it_behaves_like 'workflow access is forbidden'
      end
    end

    context 'with Duo CLI session gating' do
      let(:cli_headers) { { 'X-Gitlab-Client-Name' => 'Duo CLI' } }

      before do
        ::Ai::Setting.for_organization(current_organization).update!(duo_cli_enabled: false)
      end

      context 'with a Duo CLI session' do
        it 'returns 403 with a message indicating Duo CLI has been disabled' do
          post api(path, user), params: params, headers: cli_headers

          expect(response).to have_gitlab_http_status(:forbidden)
          expect(json_response['message']).to match('Duo CLI has been disabled by your administrator')
        end

        it 'records an audit event' do
          expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
            hash_including(name: 'duo_cli_session_blocked', author: user)
          ).and_call_original

          post api(path, user), params: params, headers: cli_headers

          expect(response).to have_gitlab_http_status(:forbidden)
        end
      end

      context 'when the request is not from the Duo CLI' do
        it 'creates the workflow successfully without a client name header' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:created)
        end

        it 'creates the workflow successfully with a different client name header' do
          post api(path, user), params: params, headers: { 'X-Gitlab-Client-Name' => 'Other Client' }

          expect(response).to have_gitlab_http_status(:created)
        end
      end

      context 'when duo_cli_enabled is true' do
        before do
          ::Ai::Setting.for_organization(current_organization).update!(duo_cli_enabled: true)
        end

        it 'creates the workflow when the admin setting is enabled' do
          post api(path, user), params: params, headers: cli_headers

          expect(response).to have_gitlab_http_status(:created)
        end
      end
    end

    context 'when a flow starts a workflow with its composite identity token' do
      let_it_be(:human) { create(:user, developer_of: project) }
      let_it_be(:flow_service_account) do
        create(:user, :service_account, composite_identity_enforced: true, developer_of: project,
          provisioned_by_group: group)
      end

      let_it_be(:flow_token) do
        create(:oauth_access_token,
          organization: project.organization,
          application: create(:doorkeeper_application),
          resource_owner: flow_service_account,
          expires_in: 1.hour,
          scopes: ::Gitlab::Auth::AI_WORKFLOW_SCOPES + [::Gitlab::Auth::MCP_SCOPE, "user:#{human.id}"])
      end

      let_it_be(:parent_workflow) { create(:duo_workflows_workflow, user: human, project: project) }
      let(:headers) { { 'X-Gitlab-Duo-Workflow-Id' => parent_workflow.id.to_s } }

      before do
        allow(Gitlab::AiGateway).to receive(:public_headers).and_return({})
      end

      def post_workflow(headers: self.headers, request_params: params)
        post api(path, oauth_access_token: flow_token), params: request_params, headers: headers,
          env: mcp_tool_dispatch_env
      end

      context 'when ai_flow_trigger_chaining is enabled' do
        before do
          stub_feature_flags(ai_flow_trigger_chaining: group)
        end

        it 'creates the workflow as a child of the parent workflow', :aggregate_failures do
          expect { post_workflow }.to change { parent_workflow.child_workflows.count }.by(1)

          expect(response).to have_gitlab_http_status(:created)

          child = Ai::DuoWorkflows::Workflow.find(json_response['id'])
          expect(child.parent_workflow).to eq(parent_workflow)
          expect(child).to be_triggered_by_flow
        end

        context 'when the header is missing' do
          it 'rejects the request', :aggregate_failures do
            expect { post_workflow(headers: {}) }.not_to change { Ai::DuoWorkflows::Workflow.count }

            expect(response).to have_gitlab_http_status(:forbidden)
            expect(json_response['message'])
              .to include('An agent can only start a workflow from a workflow it is allowed to update')
          end
        end

        context 'when the header references a workflow that does not exist' do
          it 'rejects the request' do
            post_workflow(headers: { 'X-Gitlab-Duo-Workflow-Id' => non_existing_record_id.to_s })

            expect(response).to have_gitlab_http_status(:forbidden)
          end
        end

        context 'when the header references a workflow the user cannot update' do
          let_it_be(:other_user) { create(:user, developer_of: project) }
          let_it_be(:other_workflow) { create(:duo_workflows_workflow, user: other_user, project: project) }

          it 'rejects the request', :aggregate_failures do
            expect { post_workflow(headers: { 'X-Gitlab-Duo-Workflow-Id' => other_workflow.id.to_s }) }
              .not_to change { Ai::DuoWorkflows::Workflow.count }

            expect(response).to have_gitlab_http_status(:forbidden)
          end
        end

        context 'when the chain is already at the depth limit' do
          before do
            stub_const("#{Ai::FlowTriggers::CallerContext}::MAX_TRIGGER_DEPTH", 1)
          end

          it 'rejects the request', :aggregate_failures do
            post_workflow

            expect(response).to have_gitlab_http_status(:forbidden)
            expect(json_response['message']).to include('workflow chain is too deep')
          end
        end

        context 'when the parent belongs to a different top-level namespace' do
          let_it_be(:other_group) { create(:group) }
          let_it_be(:other_project) { create(:project, group: other_group, developers: [human, flow_service_account]) }
          let_it_be(:other_parent) { create(:duo_workflows_workflow, user: human, project: other_project) }

          before do
            allow(::Gitlab::Llm::StageCheck).to receive(:available?).with(other_project, :duo_workflow).and_return(true)
          end

          it 'rejects the request', :aggregate_failures do
            expect { post_workflow(headers: { 'X-Gitlab-Duo-Workflow-Id' => other_parent.id.to_s }) }
              .not_to change { Ai::DuoWorkflows::Workflow.count }

            expect(response).to have_gitlab_http_status(:forbidden)
            expect(json_response['message']).to include('parent workflow belongs to a different top-level namespace')
          end

          context 'when ai_flow_trigger_chaining_root_namespace_check is disabled' do
            before do
              stub_feature_flags(ai_flow_trigger_chaining_root_namespace_check: false)
            end

            it 'creates the workflow with the parent', :aggregate_failures do
              expect { post_workflow(headers: { 'X-Gitlab-Duo-Workflow-Id' => other_parent.id.to_s }) }
                .to change { Ai::DuoWorkflows::Workflow.count }.by(1)

              expect(response).to have_gitlab_http_status(:created)
              expect(Ai::DuoWorkflows::Workflow.last.parent_workflow).to eq(other_parent)
            end
          end
        end

        context 'when the parent has already started the maximum number of workflows' do
          before do
            stub_const("#{Ai::FlowTriggers::CallerContext}::MAX_CHILD_WORKFLOWS_PER_PARENT", 1)
            create(:duo_workflows_workflow, user: human, project: project, trigger_source: :flow,
              parent_workflow: parent_workflow)
          end

          it 'rejects the request', :aggregate_failures do
            post_workflow

            expect(response).to have_gitlab_http_status(:forbidden)
            expect(json_response['message']).to include('workflow started too many workflows')
          end
        end

        context 'when the chain was started autonomously' do
          let_it_be(:autonomous_workflow) do
            create(:duo_workflows_workflow, user: human, project: project, trigger_source: :system)
          end

          it 'rejects the request', :aggregate_failures do
            post_workflow(headers: { 'X-Gitlab-Duo-Workflow-Id' => autonomous_workflow.id.to_s })

            expect(response).to have_gitlab_http_status(:forbidden)
            expect(json_response['message']).to include('workflow chain was not started by a human user')
          end
        end

        context 'with a catalog workflow' do
          let_it_be(:flow) { create(:ai_catalog_flow, :public, project: project) }
          let_it_be(:consumer) do
            create(:ai_catalog_item_consumer, item: flow, project: project, pinned_version_prefix: nil)
          end

          let(:request_params) { params.merge(ai_catalog_item_consumer_id: consumer.id) }

          it 'passes the parent workflow to the flow execution' do
            expect(::Ai::Catalog::Flows::ExecuteService).to receive(:new)
              .with(project: project, current_user: human, params: hash_including(parent_workflow: parent_workflow))
              .and_return(instance_double(::Ai::Catalog::Flows::ExecuteService,
                execute: ServiceResponse.error(message: 'stop')))

            post_workflow(request_params: request_params)
          end

          it 'rejects the request when the header is missing' do
            expect(::Ai::Catalog::Flows::ExecuteService).not_to receive(:new)

            post_workflow(headers: {}, request_params: request_params)

            expect(response).to have_gitlab_http_status(:forbidden)
          end
        end

        context 'when a human starts the workflow with their own token' do
          it 'ignores the header and creates a workflow without a parent', :aggregate_failures do
            post api(path, human), params: params, headers: headers

            expect(response).to have_gitlab_http_status(:created)
            expect(Ai::DuoWorkflows::Workflow.find(json_response['id']).parent_workflow).to be_nil
          end
        end
      end

      context 'when ai_flow_trigger_chaining is disabled' do
        it 'creates a workflow without a parent, even without the header', :aggregate_failures do
          post_workflow(headers: {})

          expect(response).to have_gitlab_http_status(:created)
          expect(Ai::DuoWorkflows::Workflow.find(json_response['id']).parent_workflow).to be_nil
        end
      end
    end

    context 'when start_workflow is true' do
      before_all do
        project.project_setting.update!(duo_remote_flows_enabled: true)
      end

      shared_examples 'starts duo workflow execution in CI' do
        it 'creates a pipeline to run the workflow' do
          expect_next_instance_of(Ci::CreatePipelineService) do |pipeline_service|
            expect(pipeline_service).to receive(:execute).and_call_original
          end

          post api(path, user), params: params
          expect(json_response['id']).to eq(Ai::DuoWorkflows::Workflow.last.id)
          expect(json_response['web_url']).to eq(Ai::DuoWorkflows::Workflow.last.web_url)
          expect(json_response['workload']['id']).to eq(Ci::Workloads::Workload.last.id)
          expect(::Ci::Pipeline.last.project_id).to eq(project.id)
        end
      end

      shared_examples 'workflow execution blocked in CI' do
        it 'does not start a CI pipeline' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:forbidden)
          expect(json_response['message']).to eq('Can not execute workflow in CI')
        end
      end

      let(:params) do
        {
          project_id: project.id,
          root_namespace_id: group.id,
          workflow_definition: 'developer/v1',
          start_workflow: true,
          goal: 'Print hello world'
        }
      end

      before do
        allow_next_instance_of(::Ai::DuoWorkflow::DuoWorkflowService::Client) do |client|
          allow(client).to receive(:generate_token).and_return(
            ServiceResponse.success(payload: { token: "an-encrypted-token" })
          )
        end
        allow_next_instance_of(::Ai::DuoWorkflows::CreateOauthAccessTokenService) do |service|
          allow(service).to receive(:execute).and_return(
            ServiceResponse.success(
              payload: {
                oauth_access_token: instance_double(Doorkeeper::AccessToken, plaintext_token: 'oauth_token')
              }
            )
          )
        end
      end

      it_behaves_like 'starts duo workflow execution in CI'

      context 'when the Duo Developer feature is disabled' do
        before do
          create(:ai_feature_setting, feature: :duo_developer, provider: :disabled)
        end

        [false, true].each do |offline|
          context "with #{offline ? 'an offline' : 'an online'} cloud license" do
            before do
              license_trait = offline ? :offline : :online
              license = build(:license, data: build(:gitlab_license, license_trait).export)
              allow(License).to receive(:current).and_return(license)
            end

            it 'refuses the request and names the disabled feature', :aggregate_failures do
              post api(path, user), params: params

              expect(response).to have_gitlab_http_status(:bad_request)
              expect(json_response['message']).to include('The "Duo Developer" feature is not turned on')
            end
          end
        end
      end

      context 'when a foundational agent that needs no checkout is started outside MCP' do
        let(:params) { super().merge(workflow_definition: 'analytics_agent/v1') }
        let(:session) do
          create(:duo_workflows_workflow, user: user, project: project, workflow_definition: 'analytics_agent/v1')
        end

        before do
          stub_feature_flags(enforce_composite_identity_for_api_started_workflows: false)

          allow(::Ai::DuoWorkflows::CreateWorkflowService).to receive(:new).and_return(
            instance_double(::Ai::DuoWorkflows::CreateWorkflowService,
              execute: ServiceResponse.success(payload: { workflow: session }))
          )
        end

        it 'starts it in a CI job' do
          expect(::Ai::DuoWorkflows::ExecuteRunService).not_to receive(:new)
          expect(::Ai::DuoWorkflows::StartWorkflowService).to receive(:new).and_return(
            instance_double(::Ai::DuoWorkflows::StartWorkflowService,
              execute: ServiceResponse.success(payload: { workload_id: 124 }))
          )

          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:created)
          expect(json_response['workload']).to include('id' => 124)
        end
      end

      it 'uses find_request_namespace for workflow_metadata when namespace params are provided' do
        expect(Gitlab::DuoWorkflow::Client).to receive(:metadata)
          .with(user, namespace: group, project: project)
          .and_call_original

        post api(path, user), params: params

        expect(response).to have_gitlab_http_status(:created)
      end

      context 'when no namespace params are provided' do
        let(:params) do
          {
            project_id: project.id,
            workflow_definition: 'developer/v1',
            start_workflow: true,
            goal: 'Print hello world'
          }
        end

        it_behaves_like 'starts duo workflow execution in CI'

        it 'falls back to container root_ancestor for workflow_metadata namespace' do
          expect(Gitlab::DuoWorkflow::Client).to receive(:metadata)
            .with(user, namespace: project.root_ancestor, project: project)
            .and_call_original

          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:created)
        end
      end

      context 'when project_id is not provided' do
        let(:params) do
          {
            root_namespace_id: group.id,
            workflow_definition: 'developer/v1',
            start_workflow: true,
            goal: 'Print hello world'
          }
        end

        it 'passes nil as project in workflow_metadata' do
          expect(Gitlab::DuoWorkflow::Client).to receive(:metadata)
            .with(user, namespace: group, project: nil)
            .and_call_original

          post api(path, user), params: params

          # StartWorkflowService does not yet support group-level workflows,
          # but the metadata call with correct args is verified above.
          expect(response).to have_gitlab_http_status(:unprocessable_entity)
        end
      end

      context 'when tracking internal events for SAST vulnerability FP detection' do
        let_it_be(:vulnerability) { create(:vulnerability, project: project) }
        let(:params) do
          {
            project_id: project.id,
            start_workflow: true,
            goal: vulnerability.id.to_s,
            workflow_definition: ::Vulnerabilities::TriggerFalsePositiveDetectionWorkflowWorker::WORKFLOW_DEFINITION
          }
        end

        it 'tracks the event with correct properties' do
          allow(Gitlab::InternalEvents).to receive(:track_event).and_call_original

          expect(Gitlab::InternalEvents).to receive(:track_event).with(
            'trigger_sast_vulnerability_fp_detection_workflow',
            hash_including(
              project: project,
              additional_properties: {
                label: 'manual',
                value: vulnerability.id,
                property: vulnerability.severity,
                ref_type: 'default_branch'
              }
            )
          ).and_call_original

          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:created)
        end

        context 'when vulnerability does not exist' do
          let(:params) do
            {
              project_id: project.id,
              start_workflow: true,
              goal: non_existing_record_id.to_s,
              workflow_definition: ::Vulnerabilities::TriggerFalsePositiveDetectionWorkflowWorker::WORKFLOW_DEFINITION
            }
          end

          it 'does not track the event' do
            expect(Gitlab::InternalEvents).not_to receive(:track_event).with(
              'trigger_sast_vulnerability_fp_detection_workflow',
              anything
            )

            post api(path, user), params: params
          end
        end

        context 'when workflow_definition is not for SAST FP detection' do
          let(:params) do
            {
              project_id: project.id,
              start_workflow: true,
              goal: vulnerability.id.to_s,
              workflow_definition: 'software_development'
            }
          end

          it 'does not track the event' do
            expect(Gitlab::InternalEvents).not_to receive(:track_event).with(
              'trigger_sast_vulnerability_fp_detection_workflow',
              anything
            )

            post api(path, user), params: params
          end
        end

        context 'when start_workflow is not present' do
          let(:params) do
            {
              project_id: project.id,
              goal: vulnerability.id.to_s,
              workflow_definition: ::Vulnerabilities::TriggerFalsePositiveDetectionWorkflowWorker::WORKFLOW_DEFINITION
            }
          end

          it 'does not track the event' do
            expect(Gitlab::InternalEvents).not_to receive(:track_event).with(
              'trigger_sast_vulnerability_fp_detection_workflow',
              anything
            )

            post api(path, user), params: params
          end
        end
      end

      context 'when tracking internal events for SAST vulnerability resolution' do
        let_it_be(:vulnerability) { create(:vulnerability, project: project) }
        let(:params) do
          {
            project_id: project.id,
            start_workflow: true,
            goal: vulnerability.id.to_s,
            workflow_definition: ::Vulnerabilities::TriggerResolutionWorkflowWorker::WORKFLOW_DEFINITION
          }
        end

        it 'tracks the event with correct properties' do
          expect { post api(path, user), params: params }
            .to trigger_internal_events('trigger_sast_vulnerability_resolution_workflow')
                  .with(project: project,
                    category: 'InternalEventTracking',
                    additional_properties: {
                      label: 'manual',
                      value: vulnerability.id,
                      property: vulnerability.severity,
                      ref_type: 'default_branch'
                    }
                  )
                  .and increment_usage_metrics('counts.count_total_trigger_sast_vulnerability_resolution_workflow')

          expect(response).to have_gitlab_http_status(:created)
        end

        context 'when vulnerability does not exist' do
          let(:params) do
            {
              project_id: project.id,
              start_workflow: true,
              goal: non_existing_record_id.to_s,
              workflow_definition: ::Vulnerabilities::TriggerResolutionWorkflowWorker::WORKFLOW_DEFINITION
            }
          end

          it 'does not track the event' do
            expect { post api(path, user), params: params }
              .not_to trigger_internal_events('trigger_sast_vulnerability_resolution_workflow')
          end
        end

        context 'when workflow_definition is not for SAST resolution' do
          let(:params) do
            {
              project_id: project.id,
              start_workflow: true,
              goal: vulnerability.id.to_s,
              workflow_definition: 'software_development'
            }
          end

          it 'does not track the event' do
            expect { post api(path, user), params: params }
              .not_to trigger_internal_events('trigger_sast_vulnerability_resolution_workflow')
          end
        end

        context 'when start_workflow is not present' do
          let(:params) do
            {
              project_id: project.id,
              goal: vulnerability.id.to_s,
              workflow_definition: ::Vulnerabilities::TriggerResolutionWorkflowWorker::WORKFLOW_DEFINITION
            }
          end

          it 'does not track the event' do
            expect { post api(path, user), params: params }
              .not_to trigger_internal_events('trigger_sast_vulnerability_resolution_workflow')
          end
        end
      end

      context 'when starting a resolution of a vulnerability', :clean_gitlab_redis_shared_state do
        let_it_be(:vulnerability) do
          create(:vulnerability, project: project).tap do |vulnerability|
            vulnerability.vulnerability_finding.update!(vulnerability: vulnerability)
          end
        end

        let(:params) do
          {
            project_id: project.id,
            start_workflow: true,
            goal: vulnerability.id.to_s,
            workflow_definition: ::Vulnerabilities::TriggerResolutionWorkflowWorker::WORKFLOW_DEFINITION
          }
        end

        before do
          stub_licensed_features(security_dashboard: true)
        end

        it 'refuses a second start while the first session is live', :aggregate_failures do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:created)
          first_session = Ai::DuoWorkflows::Workflow.find(json_response['id'])

          expect { post api(path, user), params: params }.not_to change { Ai::DuoWorkflows::Workflow.count }

          expect(response).to have_gitlab_http_status(:conflict)
          expect(json_response['reason']).to eq('resolution_in_progress')
          expect(json_response['message']).to eq(
            'A session that resolves this vulnerability is already running. ' \
              "Wait for it to finish before you start another resolution. Session: #{first_session.web_url}"
          )
        end

        context 'when the branch the vulnerability was detected on was deleted' do
          before do
            allow_next_found_instance_of(Vulnerability) do |found|
              allow(found).to receive(:tracked_branch_deleted?).and_return(true)
            end
          end

          it 'returns 422 with reason branch_deleted without creating a session', :aggregate_failures do
            expect(::Ai::DuoWorkflows::CreateWorkflowService).not_to receive(:new)

            expect { post api(path, user), params: params }.not_to change { Ai::DuoWorkflows::Workflow.count }

            expect(response).to have_gitlab_http_status(:unprocessable_entity)
            expect(json_response['reason']).to eq('branch_deleted')
          end

          context 'when the caller cannot read the vulnerability' do
            before do
              stub_ability(user, vulnerability, read_vulnerability: false)
            end

            it 'does not reveal the branch state #security', :aggregate_failures do
              post api(path, user), params: params

              expect(response).to have_gitlab_http_status(:created)
              expect(json_response['reason']).not_to eq('branch_deleted')
            end
          end
        end

        context 'when the vulnerability has an open merge request from a resolution' do
          before_all do
            create(:vulnerabilities_merge_request_link, vulnerability: vulnerability,
              merge_request: create(:merge_request, :opened, :unique_branches, source_project: project),
              created_by_ai_workflow: true)
          end

          it 'refuses the start without creating a session', :aggregate_failures do
            expect { post api(path, user), params: params }.not_to change { Ai::DuoWorkflows::Workflow.count }

            expect(response).to have_gitlab_http_status(:conflict)
            expect(json_response['reason']).to eq('resolution_merge_request_open')
            expect(json_response['message']).to start_with(
              'This vulnerability already has an open merge request from a resolution.'
            )
          end
        end

        context 'when another request is starting a resolution' do
          before do
            Gitlab::ExclusiveLease.new("vulnerabilities:resolution_start:#{vulnerability.id}", timeout: 1.minute)
              .try_obtain
          end

          it 'refuses the start', :aggregate_failures do
            expect { post api(path, user), params: params }.not_to change { Ai::DuoWorkflows::Workflow.count }

            expect(response).to have_gitlab_http_status(:conflict)
            expect(json_response['reason']).to eq('resolution_in_progress')
          end
        end

        context 'when the session fails to start' do
          before do
            allow_next_instance_of(::Ai::DuoWorkflows::StartWorkflowService) do |service|
              allow(service).to receive(:execute).and_return(
                ServiceResponse.error(message: 'Workload failed', reason: :workload_failure)
              )
            end
          end

          it 'drops the session via UpdateWorkflowStatusService so the next start is not refused',
            :aggregate_failures do
            expect(::Ai::DuoWorkflows::UpdateWorkflowStatusService).to receive(:new).with(
              hash_including(status_event: 'drop', drop_reason: 'start_failed')
            ).and_call_original

            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:unprocessable_entity)
            expect(Ai::DuoWorkflows::Workflow.order(:id).last).to have_attributes(
              status_name: :failed, drop_reason: 'start_failed'
            )

            allow(::Ai::DuoWorkflows::StartWorkflowService).to receive(:new).and_call_original
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:created)
          end

          context 'when prevent_duplicate_sast_vulnerability_resolutions is disabled' do
            before do
              stub_feature_flags(prevent_duplicate_sast_vulnerability_resolutions: false)
            end

            it 'still drops the failed session', :aggregate_failures do
              expect(::Ai::DuoWorkflows::UpdateWorkflowStatusService).not_to receive(:new)

              post api(path, user), params: params

              expect(Ai::DuoWorkflows::Workflow.order(:id).last).to have_attributes(
                status_name: :failed, drop_reason: 'start_failed'
              )
            end
          end
        end

        context 'when starting the session raises' do
          before do
            allow_next_instance_of(::Ai::DuoWorkflows::StartWorkflowService) do |service|
              allow(service).to receive(:execute).and_raise(StandardError, 'Start failed')
            end
          end

          it 'drops the session before the error propagates', :aggregate_failures do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:internal_server_error)
            expect(Ai::DuoWorkflows::Workflow.order(:id).last).to have_attributes(
              status_name: :failed, drop_reason: 'start_failed'
            )
          end
        end

        context 'when the workflow token cannot be created' do
          where(:token_error, :status) do
            [
              ['workflow token creation failed', :bad_request],
              ['Consumer does not have sufficient credits for this request. Error code: USAGE_QUOTA_EXCEEDED',
                :forbidden]
            ]
          end

          with_them do
            before do
              allow_next_instance_of(::Ai::DuoWorkflows::WorkflowContextGenerationService) do |service|
                allow(service).to receive(:generate_workflow_token)
                  .and_return(ServiceResponse.error(message: token_error))
              end
            end

            it 'drops the session via UpdateWorkflowStatusService so the next start is not refused',
              :aggregate_failures do
              expect(::Ai::DuoWorkflows::UpdateWorkflowStatusService).to receive(:new).with(
                hash_including(status_event: 'drop', drop_reason: 'start_failed')
              ).and_call_original

              post api(path, user), params: params

              expect(response).to have_gitlab_http_status(status)
              expect(Ai::DuoWorkflows::Workflow.order(:id).last).to have_attributes(
                status_name: :failed, drop_reason: 'start_failed'
              )
            end
          end
        end

        context 'when the user cannot read the vulnerability' do
          before do
            stub_ability(user, vulnerability, read_vulnerability: false)
          end

          it 'does not check for a resolution in progress' do
            expect(::Vulnerabilities::ExclusiveResolutionService).not_to receive(:new)

            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:created)
          end
        end

        context 'when prevent_duplicate_sast_vulnerability_resolutions is disabled' do
          before do
            stub_feature_flags(prevent_duplicate_sast_vulnerability_resolutions: false)
          end

          it 'starts a second resolution' do
            post api(path, user), params: params
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:created)
          end
        end
      end

      context 'when tracking internal events for Secret Detection vulnerability FP detection' do
        let_it_be(:vulnerability) { create(:vulnerability, project: project) }
        let(:sd_workflow_definition) do
          ::Vulnerabilities::TriggerSecretDetectionFalsePositiveDetectionWorkflowWorker::WORKFLOW_DEFINITION
        end

        let(:params) do
          {
            project_id: project.id,
            start_workflow: true,
            goal: vulnerability.id.to_s,
            workflow_definition: sd_workflow_definition
          }
        end

        it 'tracks the event with correct properties' do
          event_name = 'trigger_secret_detection_vulnerability_fp_detection_workflow'
          metric_key = "counts.count_total_#{event_name}"

          expect { post api(path, user), params: params }
            .to trigger_internal_events(event_name)
                  .with(project: project,
                    category: 'InternalEventTracking',
                    additional_properties: {
                      label: 'manual',
                      value: vulnerability.id,
                      property: vulnerability.severity,
                      ref_type: 'default_branch'
                    }
                  )
                  .and increment_usage_metrics(metric_key)

          expect(response).to have_gitlab_http_status(:created)
        end

        context 'when vulnerability does not exist' do
          let(:params) do
            {
              project_id: project.id,
              start_workflow: true,
              goal: non_existing_record_id.to_s,
              workflow_definition: sd_workflow_definition
            }
          end

          it 'does not track the event' do
            expect { post api(path, user), params: params }
              .not_to trigger_internal_events('trigger_secret_detection_vulnerability_fp_detection_workflow')
          end
        end

        context 'when workflow_definition is not for Secret Detection FP detection' do
          let(:params) do
            {
              project_id: project.id,
              start_workflow: true,
              goal: vulnerability.id.to_s,
              workflow_definition: 'software_development'
            }
          end

          it 'does not track the event' do
            expect { post api(path, user), params: params }
              .not_to trigger_internal_events('trigger_secret_detection_vulnerability_fp_detection_workflow')
          end
        end

        context 'when start_workflow is not present' do
          let(:params) do
            {
              project_id: project.id,
              goal: vulnerability.id.to_s,
              workflow_definition: sd_workflow_definition
            }
          end

          it 'does not track the event' do
            expect { post api(path, user), params: params }
              .not_to trigger_internal_events('trigger_secret_detection_vulnerability_fp_detection_workflow')
          end
        end
      end

      # Only the AI catalog consumer path (which the MR widget uses) has a workflow to
      # attribute the event to. Without one we would emit a row with no project and no
      # merge request, so the event is skipped entirely here.
      context 'when resolve dependency bump is requested without a consumer' do
        let(:params) do
          {
            project_id: project.id,
            start_workflow: true,
            goal: 'https://gitlab.example.com/pipelines/1',
            workflow_definition: ::DependencyManagement::SecurityUpdate::
              TriggerResolveDependencyBumpWorkflowWorker::WORKFLOW_DEFINITION
          }
        end

        it 'does not track the event' do
          expect { post api(path, user), params: params }
            .not_to trigger_internal_events('trigger_resolve_dependency_bump_workflow')

          expect(response).to have_gitlab_http_status(:created)
        end
      end

      context 'when a code review flow is requested without a consumer' do
        let(:goal) { merge_request.iid.to_s }
        let(:params) do
          {
            project_id: project.id,
            start_workflow: true,
            goal: goal,
            workflow_definition: 'code_review/v1'
          }
        end

        before do
          ::Users::Internal.in_organization(project.organization_id).duo_code_review_bot
        end

        it 'accepts a merge request IID goal' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:created)
          expect(Ai::DuoWorkflows::Workflow.last.goal).to eq(merge_request.iid.to_s)
        end

        context 'when the goal is a merge request URL in the same project' do
          let(:goal) { Gitlab::Routing.url_helpers.project_merge_request_url(project, merge_request) }

          it 'normalizes the goal to the merge request IID' do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:created)
            expect(Ai::DuoWorkflows::Workflow.last.goal).to eq(merge_request.iid.to_s)
          end
        end

        context 'when the goal is a merge request URL with a trailing suffix' do
          let(:goal) do
            "#{Gitlab::Routing.url_helpers.project_merge_request_url(project, merge_request)}/diffs#note_123"
          end

          it 'normalizes the goal to the merge request IID' do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:created)
            expect(Ai::DuoWorkflows::Workflow.last.goal).to eq(merge_request.iid.to_s)
          end
        end

        context 'when the request has a namespace container' do
          let(:params) do
            {
              namespace_id: group.id,
              start_workflow: true,
              goal: goal,
              workflow_definition: 'code_review/v1'
            }
          end

          it 'returns 400' do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:bad_request)
            expect(json_response['message']).to include('require a project context')
          end
        end

        shared_examples 'rejects the code review goal' do
          it 'returns 400 without creating a workflow' do
            expect { post api(path, user), params: params }
              .not_to change { Ai::DuoWorkflows::Workflow.count }

            expect(response).to have_gitlab_http_status(:bad_request)
            expect(json_response['message']).to include('must be a merge request IID or a full merge request URL')
          end
        end

        context 'when the goal is not a merge request identifier' do
          let(:goal) { 'Review the changes in my merge request' }

          it_behaves_like 'rejects the code review goal'
        end

        context 'when the goal is an IID with no matching merge request' do
          let(:goal) { non_existing_record_iid.to_s }

          it_behaves_like 'rejects the code review goal'
        end

        context 'when the goal is a merge request URL in another project' do
          let(:goal) { "#{Gitlab.config.gitlab.url}/other/project/-/merge_requests/#{merge_request.iid}" }

          it_behaves_like 'rejects the code review goal'
        end

        context 'when the user cannot read merge requests in the project' do
          let(:goal) { non_existing_record_iid.to_s }

          before do
            allow(Ability).to receive(:allowed?).and_call_original
            allow(Ability).to receive(:allowed?).with(user, :read_merge_request, project).and_return(false)
          end

          it 'returns 400 with a generic message' do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:bad_request)
            expect(json_response['message']).to eq('400 Bad request - Invalid goal')
          end
        end

        context 'when the code_review_context surface is not a known value' do
          let(:params) { super().merge(additional_context: code_review_context(surface: 'branch')) }

          it 'returns 400 without creating a workflow' do
            expect { post api(path, user), params: params }
              .not_to change { Ai::DuoWorkflows::Workflow.count }

            expect(response).to have_gitlab_http_status(:bad_request)
            expect(json_response['message']).to include('code_review_context.surface must be one of')
          end
        end

        context 'when the code_review_context content is not a JSON object' do
          let(:goal) { 'the working tree' }
          let(:params) do
            super().merge(additional_context: [{ Category: 'code_review_context', Content: 'not json' }])
          end

          it 'applies the merge request goal rule' do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:bad_request)
            expect(json_response['message']).to include('must be a merge request IID or a full merge request URL')
          end
        end

        context 'when the surface is checkout' do
          let(:goal) { 'the working tree' }
          let(:params) do
            super().except(:start_workflow).merge(additional_context: code_review_context(surface: 'checkout'))
          end

          before do
            stub_application_setting(instance_level_ai_beta_features_enabled: true)
          end

          context 'when start_workflow is requested' do
            let(:params) { super().merge(start_workflow: true) }

            it 'returns 400 without creating or starting a workflow' do
              expect(::Ai::DuoWorkflows::StartWorkflowService).not_to receive(:new)

              expect { post api(path, user), params: params }
                .not_to change { Ai::DuoWorkflows::Workflow.count }

              expect(response).to have_gitlab_http_status(:bad_request)
              expect(json_response['message']).to include('cannot be started on the server')
            end
          end

          context 'when the Standard flow flag is disabled' do
            before do
              stub_feature_flags(duo_code_review_standard_flow: false)
              allow(Ability).to receive(:allowed?).and_call_original
              allow(Ability).to receive(:allowed?).with(user, :access_duo_agentic_chat, project).and_return(true)
            end

            it 'returns 400 without creating a workflow' do
              expect { post api(path, user), params: params }
                .not_to change { Ai::DuoWorkflows::Workflow.count }

              expect(response).to have_gitlab_http_status(:bad_request)
              expect(json_response['message']).to include('`duo_code_review_standard_flow` feature flag is disabled')
            end

            context 'when the user cannot read merge requests in the project' do
              before do
                allow(Ability).to receive(:allowed?).with(user, :read_merge_request, project).and_return(false)
              end

              it 'still names the reason' do
                post api(path, user), params: params

                expect(response).to have_gitlab_http_status(:bad_request)
                expect(json_response['message']).to include('`duo_code_review_standard_flow` feature flag is disabled')
              end
            end

            context 'when the user cannot use GitLab Duo Agent Platform in the project' do
              before do
                allow(Ability).to receive(:allowed?).with(user, :access_duo_agentic_chat, project).and_return(false)
              end

              it 'returns 400 with a generic message' do
                post api(path, user), params: params

                expect(response).to have_gitlab_http_status(:bad_request)
                expect(json_response['message']).to eq('400 Bad request - Invalid goal')
              end
            end
          end

          it 'accepts a free text goal and derives no merge request from it', :aggregate_failures do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:created)

            created_workflow = Ai::DuoWorkflows::Workflow.last
            expect(created_workflow.goal).to eq('the working tree')
            expect(created_workflow.merge_request).to be_nil
          end

          context 'when the goal is blank' do
            let(:goal) { ' ' }

            it 'returns 400 without creating a workflow' do
              expect { post api(path, user), params: params }
                .not_to change { Ai::DuoWorkflows::Workflow.count }

              expect(response).to have_gitlab_http_status(:bad_request)
              expect(json_response['message']).to include('must describe what to review')
            end
          end

          context 'when the client requests read-only privileges' do
            let(:read_only_privileges) do
              [
                ::Ai::DuoWorkflows::Workflow::AgentPrivileges::READ_ONLY_FILES,
                ::Ai::DuoWorkflows::Workflow::AgentPrivileges::READ_ONLY_GITLAB
              ]
            end

            let(:params) do
              super().merge(agent_privileges: read_only_privileges, pre_approved_agent_privileges: read_only_privileges)
            end

            it 'stores no privileges beyond the requested ones', :aggregate_failures do
              post api(path, user), params: params

              expect(response).to have_gitlab_http_status(:created)

              created_workflow = Ai::DuoWorkflows::Workflow.last
              expect(created_workflow.agent_privileges).to match_array(read_only_privileges)
              expect(created_workflow.pre_approved_agent_privileges - read_only_privileges).to be_empty
            end
          end

          context 'when an ungoverned IDE session sends no privileges' do
            let(:privileges) { ::Ai::DuoWorkflows::Workflow::AgentPrivileges }
            let(:params) { super().merge(environment: 'ide') }

            before do
              stub_feature_flags(duo_workflow_local_tool_governance: false)
            end

            it 'keeps the read pre-approvals', :aggregate_failures do
              post api(path, user), params: params

              expect(response).to have_gitlab_http_status(:created)

              created_workflow = Ai::DuoWorkflows::Workflow.last
              # RUN_MCP_TOOLS, in the platform defaults, is never capped.
              expect(created_workflow.agent_privileges).to match_array([
                privileges::READ_ONLY_GITLAB, privileges::READ_WRITE_GITLAB, privileges::RUN_COMMANDS,
                privileges::USE_GIT, privileges::READ_ONLY_FILES, privileges::RUN_MCP_TOOLS
              ])
              expect(created_workflow.pre_approved_agent_privileges)
                .to match_array([privileges::READ_ONLY_GITLAB, privileges::READ_ONLY_FILES])
            end
          end
        end
      end

      context 'when duo_remote_flows_enabled settings is turned off' do
        before do
          project.project_setting.update!(duo_remote_flows_enabled: false)
          project.reload
        end

        include_examples 'workflow execution blocked in CI'
      end

      context 'when ci pipeline could not be created' do
        let(:pipeline) do
          instance_double(Ci::Pipeline, created_successfully?: false, full_error_messages: 'full error messages')
        end

        let(:service_response) { ServiceResponse.error(message: 'Error in creating pipeline', payload: pipeline) }

        before do
          allow_next_instance_of(::Ci::CreatePipelineService) do |instance|
            allow(instance).to receive(:execute).and_return(service_response)
          end
        end

        it 'does not start a pipeline to execute workflow' do
          post api(path, user), params: params
          expect(response).to have_gitlab_http_status(:unprocessable_entity)
          expect(json_response['message']).to eq('Error in creating workload: full error messages')
        end
      end

      context 'when branch creation fails during CI execution' do
        let(:params) do
          {
            project_id: project.id,
            workflow_definition: 'developer/v1',
            start_workflow: true,
            goal: 'Print hello world',
            source_branch: 'feature-branch'
          }
        end

        before do
          allow_next_instance_of(Ci::Workloads::RunWorkloadService) do |service|
            allow(service).to receive(:execute).and_return(
              ServiceResponse.error(message: 'Error in git branch creation')
            )
          end
        end

        it 'returns error message about branch creation failure' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:unprocessable_entity)
          expect(json_response['message']).to eq('Error in git branch creation')
        end
      end

      context 'when create workflow service returns :unprocessable_entity error' do
        let(:params) do
          {
            project_id: project.id,
            workflow_definition: 'developer/v1',
            start_workflow: true,
            goal: 'Print hello world'
          }
        end

        before do
          allow_next_instance_of(::Ai::DuoWorkflows::CreateWorkflowService) do |service|
            allow(service).to receive(:execute).and_return(
              ServiceResponse.error(
                message: 'Unprocessable entity error',
                http_status: :unprocessable_entity # rubocop:disable Gitlab/ServiceResponse -- Preserve the actual behavior of the service response.
              )
            )
          end
        end

        it 'returns HTTP 422 status code' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:unprocessable_entity)
          expect(json_response['message']).to eq('Unprocessable entity error')
        end
      end

      context 'when a SAST FP detection session is already live for the vulnerability' do
        let_it_be(:vulnerability) { create(:vulnerability, project: project) }
        let(:workflow_definition) { ::Vulnerabilities::TriggerFalsePositiveDetectionWorkflowWorker::WORKFLOW_DEFINITION }
        let(:params) do
          { project_id: project.id, start_workflow: true, goal: vulnerability.id.to_s,
            workflow_definition: workflow_definition }
        end

        before do
          stub_licensed_features(security_dashboard: true)
          create(
            :duo_workflows_workflow,
            :running,
            project: project,
            user: user,
            goal: vulnerability.id.to_s,
            workflow_definition: workflow_definition,
            environment: :web
          )
        end

        it 'returns 409 with reason session_in_flight without creating a session', :aggregate_failures do
          expect { post api(path, user), params: params }.not_to change { Ai::DuoWorkflows::Workflow.count }

          expect(response).to have_gitlab_http_status(:conflict)
          expect(json_response).to eq(
            'message' => 'A session of this flow is already running for this resource.',
            'reason' => 'session_in_flight'
          )
        end
      end

      context 'when the instance concurrent session limit is reached' do
        let(:params) do
          {
            project_id: project.id,
            workflow_definition: 'developer/v1',
            start_workflow: true,
            goal: 'Print hello world'
          }
        end

        before do
          stub_application_setting(duo_agent_platform_concurrent_sessions_limit: 1)
          create(:duo_workflows_workflow, project: project, user: user)
        end

        it 'returns HTTP 429 with the refusal message and does not create a workflow', :aggregate_failures do
          expect { post api(path, user), params: params }.not_to change { Ai::DuoWorkflows::Workflow.count }

          expect(response).to have_gitlab_http_status(:too_many_requests)
          expect(json_response['message']).to eq(s_('DuoAgentPlatform|GitLab Duo Agent Platform has ' \
            'reached the maximum number of concurrent sessions for this instance. ' \
            'Try again later, or contact your administrator.'))
        end
      end

      context 'when an access check raises Gitlab::Access::AccessDeniedError' do
        let(:params) do
          {
            project_id: project.id,
            workflow_definition: 'developer/v1',
            start_workflow: true,
            goal: 'Print hello world'
          }
        end

        before do
          allow(Gitlab::ErrorTracking).to receive(:log_exception)
          allow_next_instance_of(::Ai::DuoWorkflows::CreateWorkflowService) do |service|
            allow(service).to receive(:execute).and_raise(Gitlab::Access::AccessDeniedError)
          end
        end

        it 'returns 403 with a reason and logs the error' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:forbidden)
          expect(json_response['message']).to eq('403 Forbidden - Access was denied while starting the session')
          expect(Gitlab::ErrorTracking).to have_received(:log_exception)
            .with(an_instance_of(Gitlab::Access::AccessDeniedError), { ::Labkit::Fields::GL_PROJECT_ID => project.id })
        end

        context 'with a namespace container' do
          let(:params) do
            {
              namespace_id: group.id,
              workflow_definition: 'developer/v1',
              start_workflow: true,
              goal: 'Print hello world'
            }
          end

          before do
            allow(Ability).to receive(:allowed?).and_call_original
            allow(Ability).to receive(:allowed?).with(user, :access_duo_agentic_chat, group).and_return(true)
          end

          it 'logs the namespace' do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:forbidden)
            log_fields = { ::Labkit::Fields::GL_NAMESPACE_ID => group.id }
            expect(Gitlab::ErrorTracking).to have_received(:log_exception)
              .with(an_instance_of(Gitlab::Access::AccessDeniedError), log_fields)
          end
        end

        context 'when the error is raised before the container is found' do
          let(:params) { { start_workflow: true, goal: 'Print hello world' } }

          before do
            allow_next_instance_of(::Ai::UserAuthorizer) do |authorizer|
              allow(authorizer).to receive(:default_duo_namespace).and_raise(Gitlab::Access::AccessDeniedError)
            end
          end

          it 'logs no container' do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:forbidden)
            expect(Gitlab::ErrorTracking).to have_received(:log_exception)
              .with(an_instance_of(Gitlab::Access::AccessDeniedError), {})
          end
        end
      end

      context 'when start workflow service returns :unprocessable_entity error' do
        let(:params) do
          {
            project_id: project.id,
            workflow_definition: 'developer/v1',
            start_workflow: true,
            goal: 'Print hello world'
          }
        end

        before do
          allow_next_instance_of(::Ai::DuoWorkflows::StartWorkflowService) do |service|
            allow(service).to receive(:execute).and_return(
              ServiceResponse.error(message: 'Unprocessable entity error', reason: :unprocessable_entity)
            )
          end
        end

        it 'returns HTTP 422 status code' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:unprocessable_entity)
          expect(json_response['message']).to eq('Unprocessable entity error')
          expect(Ai::DuoWorkflows::Workflow.last.status_name).to eq(:failed)
        end
      end

      context 'when start workflow service returns :repository_empty error' do
        let(:params) do
          {
            project_id: project.id,
            workflow_definition: 'developer/v1',
            start_workflow: true,
            goal: 'Print hello world'
          }
        end

        before do
          allow_next_instance_of(::Ai::DuoWorkflows::StartWorkflowService) do |service|
            allow(service).to receive(:execute).and_return(
              ServiceResponse.error(
                message: 'Repository is empty',
                reason: :repository_empty
              )
            )
          end
        end

        it 'returns HTTP 422 status code with the reason and message' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:unprocessable_entity)
          expect(json_response['message']).to eq('Repository is empty')
          expect(json_response['reason']).to eq('repository_empty')
          expect(Ai::DuoWorkflows::Workflow.last.status_name).to eq(:failed)
        end
      end

      context 'when StartWorkflowService raises an error' do
        let(:params) do
          {
            project_id: project.id,
            workflow_definition: 'developer/v1',
            start_workflow: true,
            goal: 'Print hello world'
          }
        end

        before do
          allow_next_instance_of(::Ai::DuoWorkflows::StartWorkflowService) do |service|
            allow(service).to receive(:execute).and_raise(StandardError, 'Start failed')
          end
        end

        it 'drops the created session to failed before the error propagates', :aggregate_failures do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:internal_server_error)
          expect(Ai::DuoWorkflows::Workflow.last).to have_attributes(status_name: :failed, drop_reason: 'start_failed')
        end
      end

      context 'when the project has an empty repository' do
        let_it_be(:empty_project) { create(:project, :empty_repo, group: group, developers: user) }
        let_it_be(:empty_project_issue) { create(:issue, project: empty_project) }

        let(:params) do
          {
            project_id: empty_project.id,
            workflow_definition: 'developer/v1',
            start_workflow: true,
            goal: 'Print hello world',
            issue_id: empty_project_issue.iid
          }
        end

        it 'returns 422 with reason repository_empty without creating a workflow or system note',
          :aggregate_failures do
          expect do
            post api(path, user), params: params
          end.to not_change { Ai::DuoWorkflows::Workflow.count }.and not_change { Note.system.count }

          expect(response).to have_gitlab_http_status(:unprocessable_entity)
          expect(json_response['reason']).to eq('repository_empty')
          expect(json_response['message']).to eq('Repository is empty')
        end
      end

      context 'when a governed flow starts on an empty repository' do
        let_it_be(:governed_empty_project, freeze: false) do
          create(:project, :empty_repo, group: group, developers: user)
        end

        let_it_be(:flow_service_account) do
          create(:user, :service_account, composite_identity_enforced: true, provisioned_by_group: group)
        end

        let_it_be(:developer_flow, freeze: false) do
          create(:ai_catalog_item, :flow, :public, foundational_flow_reference: 'developer/v1')
        end

        let(:params) do
          {
            project_id: governed_empty_project.id,
            workflow_definition: 'developer/v1',
            start_workflow: true,
            goal: 'Print hello world'
          }
        end

        before_all do
          governed_empty_project.update!(duo_features_enabled: true, duo_remote_flows_enabled: true)
          group_consumer = create(:ai_catalog_item_consumer, item: developer_flow, group: group,
            service_account: flow_service_account)
          create(:ai_catalog_item_consumer, item: developer_flow, project: governed_empty_project,
            parent_item_consumer: group_consumer)
          create(:ai_catalog_enabled_foundational_flow, :for_project, project: governed_empty_project,
            catalog_item: developer_flow)
          developer_flow.latest_version.update!(release_date: Time.current)
        end

        before do
          allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
          allow(::Ai::Catalog::FoundationalFlow.developer_v1).to receive(:catalog_item).and_return(developer_flow)
        end

        it 'resolves the service account, then returns 422 without writing anything', :aggregate_failures do
          expect(::Ai::Catalog::ItemConsumers::ResolveServiceAccountService).to receive(:new).and_call_original

          expect do
            post api(path, user), params: params
          end.to not_change { Member.count }
            .and not_change { Ai::DuoWorkflows::Workflow.count }
            .and not_change { Note.system.count }

          expect(response).to have_gitlab_http_status(:unprocessable_entity)
          expect(json_response['reason']).to eq('repository_empty')
        end
      end

      context 'when start workflow service returns :invalid_service_account' do
        let(:params) do
          {
            project_id: project.id,
            workflow_definition: 'developer/v1',
            start_workflow: true,
            goal: 'Print hello world'
          }
        end

        before do
          allow_next_instance_of(::Ai::DuoWorkflows::StartWorkflowService) do |service|
            allow(service).to receive(:execute).and_return(
              ServiceResponse.error(
                message: 'Service account is required but was not provided.',
                reason: :invalid_service_account
              )
            )
          end
        end

        it 'returns HTTP 403 status code' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:forbidden)
          expect(json_response['message']).to include('Service account is required')
        end
      end

      context 'when start workflow service returns unmapped error reason' do
        let(:params) do
          {
            project_id: project.id,
            workflow_definition: 'developer/v1',
            start_workflow: true,
            goal: 'Print hello world'
          }
        end

        before do
          allow_next_instance_of(::Ai::DuoWorkflows::StartWorkflowService) do |service|
            allow(service).to receive(:execute).and_return(
              ServiceResponse.error(message: 'Unknown error occurred', reason: :unknown_error)
            )
          end
        end

        it 'returns HTTP 500 status code as default fallback' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:internal_server_error)
          expect(json_response['message']).to eq('Unknown error occurred')
        end
      end

      context 'when valid additional_context is provided' do
        let(:params) do
          {
            project_id: project.id,
            workflow_definition: 'developer/v1',
            start_workflow: true,
            goal: 'valid additional context',
            additional_context: [
              {
                Category: "agent_user_environment",
                Content: "some content",
                Metadata: "{}"
              }
            ]
          }
        end

        it 'passes additional_context to StartWorkflowService' do
          expect(::Ai::DuoWorkflows::StartWorkflowService).to receive(:new).with(
            workflow: anything,
            params: hash_including(:additional_context)
          ).and_call_original

          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:created)
        end
      end

      context 'when invalid additional_context is provided' do
        let(:params) do
          {
            project_id: project.id,
            workflow_definition: 'developer/v1',
            start_workflow: true,
            goal: 'valid additional context',
            additional_context: "agent_user_environment"
          }
        end

        it 'passes additional_context to StartWorkflowService' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:bad_request)
          expect(json_response).to eq({
            "error" => "additional_context is invalid"
          })
        end
      end

      context 'when source_branch is provided' do
        let(:params) do
          {
            project_id: project.id,
            workflow_definition: 'developer/v1',
            start_workflow: true,
            goal: 'Print hello world',
            source_branch: 'feature-branch'
          }
        end

        it 'passes source_branch to StartWorkflowService' do
          expect(::Ai::DuoWorkflows::StartWorkflowService).to receive(:new).with(
            workflow: anything,
            params: hash_including(source_branch: 'feature-branch')
          ).and_call_original

          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:created)
        end
      end

      context 'when the goal names what a foundational flow runs against' do
        let_it_be(:goal_flow_group, freeze: false) { create(:group) }
        let_it_be_with_reload(:goal_flow_project) do
          create(:project, :repository, group: goal_flow_group, developers: user)
        end

        let_it_be_with_reload(:goal_flow_service_account) do
          create(:user, :service_account, composite_identity_enforced: true, provisioned_by_group: goal_flow_group)
        end

        let_it_be(:goal_merge_request) do
          create(:merge_request, source_project: goal_flow_project, target_project: goal_flow_project,
            source_branch: 'feature', target_branch: 'master')
        end

        let_it_be(:goal_pipeline) do
          create(:ci_pipeline, :failed, project: goal_flow_project, ref: goal_merge_request.source_branch,
            sha: goal_merge_request.diff_head_sha)
        end

        let_it_be(:goal_flow_items, freeze: false) do
          %w[fix_pipeline/v1 code_review/v1].index_with do |reference|
            item = create(:ai_catalog_item, :flow, :public, foundational_flow_reference: reference)
            service_account = if reference == 'fix_pipeline/v1'
                                goal_flow_service_account
                              else
                                create(:user, :service_account, composite_identity_enforced: true,
                                  provisioned_by_group: goal_flow_group)
                              end

            group_consumer = create(:ai_catalog_item_consumer, item: item, group: goal_flow_group,
              service_account: service_account)
            create(:ai_catalog_item_consumer, item: item, project: goal_flow_project,
              parent_item_consumer: group_consumer)
            create(:ai_catalog_enabled_foundational_flow, :for_project, project: goal_flow_project, catalog_item: item)
            item
          end
        end

        let(:goal) { Gitlab::UrlBuilder.build(goal_pipeline) }
        let(:params) do
          { project_id: goal_flow_project.id, workflow_definition: 'fix_pipeline/v1', goal: goal, start_workflow: true }
        end

        def start_params
          @start_params ||= begin
            captured = nil
            allow(::Ai::DuoWorkflows::StartWorkflowService).to receive(:new) do |params:, **|
              captured = params
              instance_double(::Ai::DuoWorkflows::StartWorkflowService,
                execute: ServiceResponse.success(payload: { workload_id: 1 }))
            end

            post api(path, user), params: params

            captured || raise("the session did not start: #{response.status} #{response.body}")
          end
        end

        def start_context
          Array(start_params[:additional_context]).to_h do |envelope|
            [envelope['Category'], Gitlab::Json::SafeParser.parse(envelope['Content'])]
          end
        end

        before_all do
          goal_flow_group.add_developer(user)
          goal_flow_project.update!(duo_features_enabled: true, duo_remote_flows_enabled: true)
          goal_flow_items.each_value { |item| item.latest_version.update!(release_date: Time.current) }
        end

        before do
          %i[duo_workflow foundational_flows ai_catalog].each do |feature|
            allow(::Gitlab::Llm::StageCheck).to receive(:available?).with(goal_flow_project, feature).and_return(true)
          end
          allow(::Ai::Catalog::FoundationalFlow.fix_pipeline_v1).to receive(:catalog_item)
            .and_return(goal_flow_items['fix_pipeline/v1'])
          allow(::Ai::Catalog::FoundationalFlow.code_review_v1).to receive(:catalog_item)
            .and_return(goal_flow_items['code_review/v1'])
          allow_next_instance_of(::Ai::Catalog::ItemConsumers::ResolveServiceAccountService) do |service|
            allow(service).to receive(:execute)
              .and_return(ServiceResponse.success(payload: { service_account: goal_flow_service_account }))
          end
        end

        it 'runs fix_pipeline on the branch of the pipeline in its goal, with the context a pipeline trigger sends' do
          expect(start_params[:source_branch]).to eq('feature')
          expect(start_context).to eq(
            'merge_request' => {
              'url' => Gitlab::UrlBuilder.build(goal_merge_request), 'author_id' => goal_merge_request.author_id.to_s
            },
            'pipeline' => { 'source_branch' => 'feature', 'source' => goal_pipeline.source }
          )
        end

        context 'when the caller sends the branch and context, as the UI does' do
          let(:params) do
            super().merge(source_branch: 'feature',
              additional_context: [{ Category: 'merge_request', Content: { url: 'sent-by-the-ui' }.to_json }])
          end

          it 'keeps what the caller sent' do
            expect(start_params[:source_branch]).to eq('feature')
            expect(start_context).to eq('merge_request' => { 'url' => 'sent-by-the-ui' })
          end
        end

        context 'when the caller sends only part of the context' do
          let(:params) do
            super().merge(additional_context: [{ Category: 'merge_request', Content: { url: 'sent' }.to_json }])
          end

          it 'keeps the category it sent and adds the one it left out' do
            expect(start_context).to eq(
              'merge_request' => { 'url' => 'sent' },
              'pipeline' => { 'source_branch' => 'feature', 'source' => goal_pipeline.source }
            )
          end
        end

        context 'when the caller cannot read the merge request the pipeline belongs to' do
          before do
            allow(Ability).to receive(:allowed?).and_call_original
            allow(Ability).to receive(:allowed?).with(user, :read_merge_request, goal_merge_request).and_return(false)
          end

          it 'sends an empty merge request URL, so the flow opens a merge request of its own' do
            expect(start_params[:source_branch]).to eq('feature')
            expect(start_context['merge_request']).to eq('url' => '')
          end
        end

        context 'when the goal is not a pipeline in the project' do
          let(:goal) { 'Fix the pipeline' }

          it 'still starts the session, as it did before, without a branch or context' do
            expect(start_params[:source_branch]).to be_nil
            expect(start_params[:additional_context]).to be_nil
          end
        end

        context 'when the caller cannot read the merge request code_review is named with' do
          let(:params) do
            super().merge(workflow_definition: 'code_review/v1', goal: Gitlab::UrlBuilder.build(goal_merge_request))
          end

          before do
            allow(Ability).to receive(:allowed?).and_call_original
            allow(Ability).to receive(:allowed?).with(user, :read_merge_request, goal_merge_request).and_return(false)
          end

          it 'leaves the branch unset, as if the merge request did not exist' do
            expect(start_params[:source_branch]).to be_nil
          end
        end

        context 'when the flow is code_review with a merge request URL' do
          let(:params) do
            super().merge(workflow_definition: 'code_review/v1', goal: Gitlab::UrlBuilder.build(goal_merge_request))
          end

          it 'runs on the merge request source branch, and adds no context' do
            expect(start_params[:source_branch]).to eq('feature')
            expect(start_params[:additional_context]).to be_nil
          end
        end
      end

      context 'when environment argument has invalid value' do
        let(:params) { super().merge(environment: 'invalid') }

        it 'returns bad request' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:bad_request)
          expect(json_response).to eq({ "error" => "environment does not have a valid value" })
        end
      end

      context 'when environment argument is external' do
        let(:params) { super().merge(environment: 'external') }

        it 'returns bad request' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:bad_request)
          expect(json_response).to eq({ "error" => "environment does not have a valid value" })
        end
      end

      it_behaves_like 'ai catalog item version workflow creation'

      context 'when foundational flow has no consumer configured' do
        let_it_be_with_reload(:no_consumer_project) { create(:project, :repository, developers: user) }
        let_it_be(:no_consumer_catalog_item) do
          create(:ai_catalog_item, :flow, :public, foundational_flow_reference: 'fix_pipeline/v1')
        end

        let_it_be(:foundational_flow_enabled) do
          create(:ai_catalog_enabled_foundational_flow, :for_project,
            project: no_consumer_project,
            catalog_item: no_consumer_catalog_item)
        end

        let(:params) do
          {
            project_id: no_consumer_project.id,
            workflow_definition: 'fix_pipeline/v1',
            goal: 'Fix the pipeline',
            start_workflow: true
          }
        end

        before do
          no_consumer_project.update!(duo_features_enabled: true, duo_remote_flows_enabled: true,
            duo_foundational_flows_enabled: true)
          allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_call_original
          allow(::Gitlab::Llm::StageCheck).to receive(:available?)
                                                .with(no_consumer_project, :duo_workflow).and_return(true)
          allow(::Gitlab::Llm::StageCheck).to receive(:available?)
                                                .with(no_consumer_project, :foundational_flows).and_return(true)
          allow(::Ai::Catalog::FoundationalFlow.fix_pipeline_v1).to receive(:catalog_item)
            .and_return(no_consumer_catalog_item)
        end

        it 'returns forbidden when no item consumer is configured' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:forbidden)
        end
      end

      include_examples 'foundational flow workflow creation'

      context 'when workflow_definition names no flow the workflow token can be bound to #security' do
        where(:definition) { %w[software_developer software_development secrets_fp_detection] }

        with_them do
          let(:params) do
            {
              project_id: project.id,
              workflow_definition: definition,
              goal: 'Implement a cool feature',
              start_workflow: true,
              image: 'registry.example.com/attacker/image:latest'
            }
          end

          it 'refuses to start it, before creating the workflow or minting any token', :aggregate_failures do
            expect(::Ai::DuoWorkflows::CreateWorkflowService).not_to receive(:new)
            expect(::Ai::DuoWorkflows::StartWorkflowService).not_to receive(:new)
            expect(::Ai::DuoWorkflow::DuoWorkflowService::Client).not_to receive(:new)

            expect { post api(path, user), params: params }.not_to change { Ai::DuoWorkflows::Workflow.count }

            expect(response).to have_gitlab_http_status(:forbidden)
            expect(json_response['message']).to eq('403 Forbidden - This flow is not available')
          end
        end

        context 'when workflow_definition is omitted' do
          let(:params) { { project_id: project.id, goal: 'Implement a cool feature', start_workflow: true } }

          it 'refuses to start the default flow' do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:forbidden)
          end
        end

        context 'when the workflow is only created' do
          let(:params) { { project_id: project.id, workflow_definition: 'software_developer' } }

          it 'still creates the workflow' do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:created)
          end
        end
      end

      include_examples 'ai catalog item consumer workflow execution'
      include_examples 'start workflow execution'

      context 'when ai_catalog_item_consumer_id is provided' do
        let_it_be(:consumer_group) { create(:group) }
        let_it_be(:flow_project) { create(:project, group: consumer_group) }
        let_it_be(:flow) { create(:ai_catalog_flow, :public, project: flow_project) }

        let_it_be(:consumer_service_account) do
          create(:user, :service_account,
            composite_identity_enforced: true,
            provisioned_by_group: consumer_group
          )
        end

        let_it_be(:group_consumer) do
          create(:ai_catalog_item_consumer,
            item: flow,
            group: consumer_group,
            service_account: consumer_service_account
          )
        end

        let_it_be_with_reload(:execution_project) do
          create(:project, :repository, group: consumer_group, developers: user)
        end

        let_it_be(:project_consumer) do
          create(:ai_catalog_item_consumer,
            item: flow,
            project: execution_project,
            parent_item_consumer: group_consumer
          )
        end

        before_all do
          consumer_group.add_developer(user)
          execution_project.update!(duo_features_enabled: true, duo_remote_flows_enabled: true)
          flow_project.update!(duo_features_enabled: true)
        end

        before do
          allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_call_original
          allow(::Gitlab::Llm::StageCheck).to receive(:available?)
                                                .with(flow_project, :ai_catalog).and_return(true)
          allow(::Gitlab::Llm::StageCheck).to receive(:available?)
                                                .with(execution_project, :ai_catalog).and_return(true)
          allow(::Gitlab::Llm::StageCheck).to receive(:available?)
                                                .with(execution_project, :duo_workflow).and_return(true)
        end

        context 'when the execute service returns an unprocessable_entity error' do
          let(:execute_service_double) do
            instance_double(
              Ai::Catalog::Flows::ExecuteService,
              execute: ServiceResponse.error(
                message: ['No eligible runner'],
                http_status: :unprocessable_entity, # rubocop:disable Gitlab/ServiceResponse -- Preserve the actual behavior of the service response.
                payload: { reason: :no_eligible_runner }
              )
            )
          end

          it 'returns 422 rather than a generic bad request' do
            allow(::Ai::Catalog::Flows::ExecuteService).to receive(:new).and_return(execute_service_double)

            post api("/ai/duo_workflows/workflows", user), params: {
              project_id: execution_project.id,
              ai_catalog_item_consumer_id: project_consumer.id,
              start_workflow: true,
              goal: 'Do the thing'
            }

            expect(response).to have_gitlab_http_status(:unprocessable_entity)
          end
        end

        context 'when the execute service returns a too_many_requests error' do
          let(:execute_service_double) do
            instance_double(
              Ai::Catalog::Flows::ExecuteService,
              execute: ServiceResponse.error(
                message: ['Session limit reached'],
                http_status: :too_many_requests # rubocop:disable Gitlab/ServiceResponse -- Preserve the actual behavior of the service response.
              )
            )
          end

          it 'returns 429 rather than a generic bad request' do
            allow(::Ai::Catalog::Flows::ExecuteService).to receive(:new).and_return(execute_service_double)

            post api("/ai/duo_workflows/workflows", user), params: {
              project_id: execution_project.id,
              ai_catalog_item_consumer_id: project_consumer.id,
              start_workflow: true,
              goal: 'Do the thing'
            }

            expect(response).to have_gitlab_http_status(:too_many_requests)
          end
        end

        context 'when a SAST false positive detection session fails to start' do
          def start_failing_session(
            workflow_definition: ::Vulnerabilities::TriggerFalsePositiveDetectionWorkflowWorker::WORKFLOW_DEFINITION
          )
            failed_workflow = create(:duo_workflows_workflow, :created, project: execution_project, user: user,
              workflow_definition: workflow_definition)
            execute_service_double = instance_double(
              Ai::Catalog::Flows::ExecuteService,
              execute: ServiceResponse.error(message: ['Error in creating workload'],
                payload: { workflow: failed_workflow })
            )
            allow(::Ai::Catalog::Flows::ExecuteService).to receive(:new).and_return(execute_service_double)

            post api("/ai/duo_workflows/workflows", user), params: {
              project_id: execution_project.id,
              ai_catalog_item_consumer_id: project_consumer.id,
              start_workflow: true,
              goal: 'Do the thing'
            }

            failed_workflow
          end

          it 'drops the session so the next start is not refused' do
            failed_workflow = start_failing_session

            expect(response).to have_gitlab_http_status(:bad_request)
            expect(failed_workflow.reload).to have_attributes(status_name: :failed, drop_reason: 'start_failed')
          end

          it 'leaves a session of another flow created' do
            failed_workflow = start_failing_session(workflow_definition: 'code_review/v1')

            expect(response).to have_gitlab_http_status(:bad_request)
            expect(failed_workflow.reload.status_name).to eq(:created)
          end

          context 'when sast_fp_detection_one_session_per_vulnerability is disabled' do
            before do
              stub_feature_flags(sast_fp_detection_one_session_per_vulnerability: false)
            end

            it 'leaves the session created' do
              failed_workflow = start_failing_session

              expect(response).to have_gitlab_http_status(:bad_request)
              expect(failed_workflow.reload.status_name).to eq(:created)
            end
          end
        end

        context 'when the execute service refuses the session because one is already live' do
          let(:execute_service_double) do
            instance_double(
              Ai::Catalog::Flows::ExecuteService,
              execute: ServiceResponse.error(
                message: ['A session of this flow is already running for this resource.'],
                reason: :session_in_flight,
                payload: { reason: :session_in_flight, workflow_id: non_existing_record_id }
              )
            )
          end

          it 'returns 409 with reason session_in_flight', :aggregate_failures do
            allow(::Ai::Catalog::Flows::ExecuteService).to receive(:new).and_return(execute_service_double)

            post api("/ai/duo_workflows/workflows", user), params: {
              project_id: execution_project.id,
              ai_catalog_item_consumer_id: project_consumer.id,
              start_workflow: true,
              goal: 'Do the thing'
            }

            expect(response).to have_gitlab_http_status(:conflict)
            expect(json_response['reason']).to eq('session_in_flight')
            expect(json_response['message']).to eq('A session of this flow is already running for this resource.')
          end
        end

        context 'when the execution project has an empty repository' do
          let_it_be(:empty_project_consumer) do
            empty_project = create(:project, :empty_repo, group: consumer_group, developers: user)
            empty_project.update!(duo_features_enabled: true, duo_remote_flows_enabled: true)

            create(:ai_catalog_item_consumer,
              item: flow,
              project: empty_project,
              parent_item_consumer: group_consumer
            )
          end

          def empty_execution_project
            empty_project_consumer.project
          end

          before do
            allow(::Gitlab::Llm::StageCheck).to receive(:available?)
                                                  .with(empty_execution_project, :ai_catalog).and_return(true)
            allow(::Gitlab::Llm::StageCheck).to receive(:available?)
                                                  .with(empty_execution_project, :duo_workflow).and_return(true)
            allow(Ability).to receive(:allowed?).and_call_original
            stub_execute_ai_catalog_item(true)
          end

          def stub_execute_ai_catalog_item(allowed)
            allow(Ability).to receive(:allowed?)
                                .with(user, :execute_ai_catalog_item, empty_project_consumer).and_return(allowed)
          end

          def empty_repo_params
            {
              project_id: empty_execution_project.id,
              ai_catalog_item_consumer_id: empty_project_consumer.id,
              start_workflow: true,
              goal: 'Do the thing'
            }
          end

          it 'returns 422 with reason repository_empty before the execute service runs', :aggregate_failures do
            expect(::Ai::Catalog::Flows::ExecuteService).not_to receive(:new)

            expect { post api("/ai/duo_workflows/workflows", user), params: empty_repo_params }
              .not_to change { Ai::DuoWorkflows::Workflow.count }

            expect(response).to have_gitlab_http_status(:unprocessable_entity)
            expect(json_response['reason']).to eq('repository_empty')
            expect(json_response['message']).to eq('Repository is empty')
          end

          context 'when the caller cannot execute the flow' do
            before do
              stub_execute_ai_catalog_item(false)
            end

            it 'returns the permission error instead of revealing the repository state', :aggregate_failures do
              post api("/ai/duo_workflows/workflows", user), params: empty_repo_params

              expect(response).to have_gitlab_http_status(:bad_request)
              expect(json_response['message']).to include('You have insufficient permissions')
              expect(json_response['reason']).to be_nil
            end
          end
        end

        context 'when the execute service returns a :repository_empty error' do
          approved_message =
            "This flow couldn't start because the project doesn't have a repository yet. " \
              'Add a repository to get started with flows.'

          let(:execute_service_double) do
            instance_double(
              Ai::Catalog::Flows::ExecuteService,
              execute: ServiceResponse.error(
                message: [approved_message],
                http_status: :unprocessable_entity, # rubocop:disable Gitlab/ServiceResponse -- Preserve the actual behavior of the service response.
                reason: :repository_empty
              )
            )
          end

          it 'returns 422 with the approved message and reason' do
            allow(::Ai::Catalog::Flows::ExecuteService).to receive(:new).and_return(execute_service_double)

            post api("/ai/duo_workflows/workflows", user), params: {
              project_id: execution_project.id,
              ai_catalog_item_consumer_id: project_consumer.id,
              start_workflow: true,
              goal: 'Do the thing'
            }

            expect(response).to have_gitlab_http_status(:unprocessable_entity)
            expect(json_response['message']).to eq(approved_message)
            expect(json_response['reason']).to eq('repository_empty')
          end
        end

        context 'when the execute service returns a forbidden, not found, payment required or unclassified error' do
          using RSpec::Parameterized::TableSyntax

          where(:http_status, :service_message, :expected_message) do
            :forbidden        | 'forbidden to access duo workflow' | 'forbidden to access duo workflow'
            :not_found        | 'ItemVersion not found'            | 'ItemVersion not found'
            :payment_required | 'Usage quota exceeded'             | 'session failed to start due to insufficient ' \
              'GitLab credits. Purchase more credits to continue.'
            nil               | 'You have insufficient permissions' | 'You have insufficient permissions'
          end

          with_them do
            let(:execute_service_double) do
              instance_double(
                Ai::Catalog::Flows::ExecuteService,
                execute: ServiceResponse.error(
                  message: [service_message],
                  http_status: http_status # rubocop:disable Gitlab/ServiceResponse -- Preserve the actual behavior of the service response.
                )
              )
            end

            it 'returns 400 with the message the route returns without a catalog flow' do
              allow(::Ai::Catalog::Flows::ExecuteService).to receive(:new).and_return(execute_service_double)

              post api("/ai/duo_workflows/workflows", user), params: {
                project_id: execution_project.id,
                ai_catalog_item_consumer_id: project_consumer.id,
                start_workflow: true,
                goal: 'Do the thing'
              }

              expect(response).to have_gitlab_http_status(:bad_request)
              expect(json_response).to eq('message' => "400 Bad request - #{expected_message}")
            end
          end
        end

        it_behaves_like 'an endpoint with mcp route setting', :create_duo_workflow,
          expected_params: [:project_id, :ai_catalog_item_consumer_id, :goal, :workflow_definition,
            :ai_catalog_item_version_id, :start_workflow, :environment],
          status: :created do
          subject do
            post api("/ai/duo_workflows/workflows", user), params: {
              project_id: execution_project.id,
              ai_catalog_item_consumer_id: project_consumer.id,
              start_workflow: true,
              goal: 'Do the thing'
            }
          end

          before do
            allow(::Ai::Catalog::Flows::ExecuteService).to receive(:new).and_return(
              instance_double(
                ::Ai::Catalog::Flows::ExecuteService,
                execute: ServiceResponse.success(
                  payload: {
                    workflow: build(:duo_workflows_workflow, user: user, project: execution_project),
                    workload_id: 124
                  }
                )
              )
            )
          end
        end

        # source_type is derived from a path check, so without this a change there would
        # silently start tagging every REST-created session as mcp.
        it 'leaves source_type nil for a plain REST create' do
          expect(::Ai::Catalog::Flows::ExecuteService).to receive(:new)
            .with(hash_including(params: hash_including(source_type: nil)))
            .and_return(
              instance_double(
                ::Ai::Catalog::Flows::ExecuteService,
                execute: ServiceResponse.success(
                  payload: {
                    workflow: build(:duo_workflows_workflow, user: user, project: execution_project),
                    workload_id: 124
                  }
                )
              )
            )

          post api("/ai/duo_workflows/workflows", user), params: {
            project_id: execution_project.id,
            ai_catalog_item_consumer_id: project_consumer.id,
            start_workflow: true,
            goal: 'Do the thing'
          }

          expect(response).to have_gitlab_http_status(:created)
        end

        # Every UI entry point creates through a catalog consumer, so this is the path
        # that must carry `source` for it to reach source_type and the tracking event.
        it 'forwards the source param as source_type' do
          expect(::Ai::Catalog::Flows::ExecuteService).to receive(:new)
            .with(hash_including(params: hash_including(source_type: 'fix_pipeline')))
            .and_return(
              instance_double(
                ::Ai::Catalog::Flows::ExecuteService,
                execute: ServiceResponse.success(
                  payload: {
                    workflow: build(:duo_workflows_workflow, user: user, project: execution_project),
                    workload_id: 124
                  }
                )
              )
            )

          post api("/ai/duo_workflows/workflows", user), params: {
            project_id: execution_project.id,
            ai_catalog_item_consumer_id: project_consumer.id,
            start_workflow: true,
            goal: 'Do the thing',
            source: 'fix_pipeline'
          }

          expect(response).to have_gitlab_http_status(:created)
        end

        context 'when noteable params are provided' do
          let(:execute_service_double) do
            fake_workflow = build(:duo_workflows_workflow, user: user, project: execution_project)
            instance_double(
              Ai::Catalog::Flows::ExecuteService,
              execute: ServiceResponse.success(payload: { workflow: fake_workflow, workload_id: 124 })
            )
          end

          it 'forwards merge_request_id to the execute service', :aggregate_failures do
            expect(::Ai::Catalog::Flows::ExecuteService).to receive(:new).with(
              project: execution_project,
              current_user: user,
              params: hash_including(merge_request_id: non_existing_record_iid)
            ).and_return(execute_service_double)

            post api("/ai/duo_workflows/workflows", user), params: {
              project_id: execution_project.id,
              ai_catalog_item_consumer_id: project_consumer.id,
              start_workflow: true,
              goal: 'Resolve the merge conflicts',
              merge_request_id: non_existing_record_iid
            }

            expect(response).to have_gitlab_http_status(:created)
          end

          it 'forwards issue_id to the execute service', :aggregate_failures do
            expect(::Ai::Catalog::Flows::ExecuteService).to receive(:new).with(
              project: execution_project,
              current_user: user,
              params: hash_including(issue_id: non_existing_record_iid)
            ).and_return(execute_service_double)

            post api("/ai/duo_workflows/workflows", user), params: {
              project_id: execution_project.id,
              ai_catalog_item_consumer_id: project_consumer.id,
              start_workflow: true,
              goal: 'Do the thing',
              issue_id: non_existing_record_iid
            }

            expect(response).to have_gitlab_http_status(:created)
          end
        end

        context 'when callback_hook_id is provided' do
          let_it_be(:catalog_hook) do
            create(:project_hook, project: execution_project, duo_flow_callback_enabled: true)
          end

          before do
            stub_feature_flags(duo_flow_callback_hooks: consumer_group)
          end

          it 'resolves the hook and forwards it to the execute service', :aggregate_failures do
            # ExecuteService is stubbed as in the sibling contexts: the real path needs
            # a running flow. That it forwards the context on to the workflow is covered
            # in ee/spec/services/ai/catalog/flows/execute_service_spec.rb.
            execute_service = instance_double(
              Ai::Catalog::Flows::ExecuteService,
              execute: ServiceResponse.success(payload: {
                workflow: build(:duo_workflows_workflow, user: user, project: execution_project),
                workload_id: 125
              })
            )

            expect(::Ai::Catalog::Flows::ExecuteService).to receive(:new).with(
              project: execution_project,
              current_user: user,
              params: hash_including(messaging_callback_context: {
                'adapter' => 'webhook',
                'hook_id' => catalog_hook.id,
                'client_reference' => 'catalog-run-1'
              })
            ).and_return(execute_service)

            post api("/ai/duo_workflows/workflows", user), params: {
              project_id: execution_project.id,
              ai_catalog_item_consumer_id: project_consumer.id,
              start_workflow: true,
              goal: 'Do the thing',
              callback_hook_id: catalog_hook.id,
              client_reference: 'catalog-run-1'
            }

            expect(response).to have_gitlab_http_status(:created)
          end

          context 'when the hook is not resolvable in the execution project' do
            let_it_be(:catalog_hook) { create(:project_hook, duo_flow_callback_enabled: true) }

            it 'returns bad request rather than a flow with no callback' do
              post api("/ai/duo_workflows/workflows", user), params: {
                project_id: execution_project.id,
                ai_catalog_item_consumer_id: project_consumer.id,
                start_workflow: true,
                goal: 'Do the thing',
                callback_hook_id: catalog_hook.id
              }

              expect(response).to have_gitlab_http_status(:bad_request)
            end
          end
        end

        context 'when the consumer is for the code review flow' do
          let_it_be(:code_review_project_consumer) do
            code_review_flow = create(:ai_catalog_flow, :public, project: flow_project,
              foundational_flow_reference: 'code_review/v1')
            code_review_service_account = create(:user, :service_account,
              composite_identity_enforced: true,
              provisioned_by_group: consumer_group
            )
            code_review_group_consumer = create(:ai_catalog_item_consumer,
              item: code_review_flow,
              group: consumer_group,
              service_account: code_review_service_account
            )
            create(:ai_catalog_item_consumer,
              item: code_review_flow,
              project: execution_project,
              parent_item_consumer: code_review_group_consumer
            )
          end

          let_it_be(:target_merge_request) { create(:merge_request, source_project: execution_project) }

          let(:goal) { target_merge_request.iid.to_s }
          let(:params) do
            {
              project_id: execution_project.id,
              ai_catalog_item_consumer_id: code_review_project_consumer.id,
              start_workflow: true,
              goal: goal
            }
          end

          let(:execute_service_double) do
            fake_workflow = build(:duo_workflows_workflow, user: user, project: execution_project)
            instance_double(
              Ai::Catalog::Flows::ExecuteService,
              execute: ServiceResponse.success(payload: { workflow: fake_workflow, workload_id: 124 })
            )
          end

          it 'forwards a merge request IID goal as the user prompt' do
            expect(::Ai::Catalog::Flows::ExecuteService).to receive(:new).with(
              project: execution_project,
              current_user: user,
              params: hash_including(user_prompt: target_merge_request.iid.to_s)
            ).and_return(execute_service_double)

            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:created)
          end

          context 'when the goal is a merge request URL in the same project' do
            let(:goal) do
              Gitlab::Routing.url_helpers.project_merge_request_url(execution_project, target_merge_request)
            end

            it 'normalizes the goal to the merge request IID' do
              expect(::Ai::Catalog::Flows::ExecuteService).to receive(:new).with(
                project: execution_project,
                current_user: user,
                params: hash_including(user_prompt: target_merge_request.iid.to_s)
              ).and_return(execute_service_double)

              post api(path, user), params: params

              expect(response).to have_gitlab_http_status(:created)
            end
          end

          shared_examples 'rejects the code review goal' do
            it 'returns 400 without executing the flow' do
              expect(::Ai::Catalog::Flows::ExecuteService).not_to receive(:new)

              post api(path, user), params: params

              expect(response).to have_gitlab_http_status(:bad_request)
              expect(json_response['message']).to include('must be a merge request IID or a full merge request URL')
            end
          end

          context 'when the goal is not a merge request identifier' do
            let(:goal) { 'Review the changes in my merge request' }

            it_behaves_like 'rejects the code review goal'
          end

          context 'when the goal is an IID with no matching merge request' do
            let(:goal) { non_existing_record_iid.to_s }

            it_behaves_like 'rejects the code review goal'
          end

          context 'when the goal is a merge request URL in another project' do
            let(:goal) { Gitlab::Routing.url_helpers.project_merge_request_url(project, merge_request) }

            it_behaves_like 'rejects the code review goal'
          end

          context 'when the checkout surface is requested' do
            let(:goal) { 'the working tree' }
            let(:params) { super().merge(additional_context: code_review_context(surface: 'checkout')) }

            it 'returns 400 without executing the flow' do
              expect(::Ai::Catalog::Flows::ExecuteService).not_to receive(:new)

              post api(path, user), params: params

              expect(response).to have_gitlab_http_status(:bad_request)
              expect(json_response['message']).to include('cannot be started on the server')
            end
          end

          context 'when the request uses a namespace container instead of a project' do
            let(:params) do
              {
                namespace_id: consumer_group.id,
                ai_catalog_item_consumer_id: code_review_project_consumer.id,
                start_workflow: true,
                goal: goal
              }
            end

            it 'returns 400' do
              post api(path, user), params: params

              expect(response).to have_gitlab_http_status(:bad_request)
            end
          end
        end

        context 'when the consumer is for the SAST vulnerability resolution flow', :clean_gitlab_redis_shared_state do
          let_it_be(:resolution_consumer) do
            resolution_flow = create(:ai_catalog_flow, :public, project: flow_project,
              foundational_flow_reference: 'resolve_sast_vulnerability/v1')
            resolution_group_consumer = create(:ai_catalog_item_consumer,
              item: resolution_flow,
              group: consumer_group,
              service_account: create(:user, :service_account,
                composite_identity_enforced: true,
                provisioned_by_group: consumer_group
              )
            )
            create(:ai_catalog_item_consumer,
              item: resolution_flow,
              project: execution_project,
              parent_item_consumer: resolution_group_consumer
            )
          end

          let_it_be(:vulnerability) do
            create(:vulnerability, project: execution_project).tap do |vulnerability|
              vulnerability.vulnerability_finding.update!(vulnerability: vulnerability)
            end
          end

          let_it_be(:started_workflow) do
            create(:duo_workflows_workflow, user: user, project: execution_project,
              workflow_definition: 'resolve_sast_vulnerability/v1')
          end

          let(:resolution_params) do
            {
              project_id: execution_project.id,
              ai_catalog_item_consumer_id: resolution_consumer.id,
              start_workflow: true,
              goal: vulnerability.id.to_s
            }
          end

          before do
            stub_licensed_features(security_dashboard: true)
            stub_ability(user, resolution_consumer, execute_ai_catalog_item: true)
            allow(::Ai::Catalog::Flows::ExecuteService).to receive(:new).and_return(
              instance_double(
                Ai::Catalog::Flows::ExecuteService,
                execute: ServiceResponse.success(payload: { workflow: started_workflow, workload_id: 124 })
              )
            )
          end

          it 'starts the flow and links its session to the vulnerability', :aggregate_failures do
            expect { post api("/ai/duo_workflows/workflows", user), params: resolution_params }
              .to change { ::Vulnerabilities::TriggeredWorkflow.count }.by(1)

            expect(response).to have_gitlab_http_status(:created)
          end

          context 'when the branch the vulnerability was detected on was deleted' do
            before do
              allow_next_found_instance_of(Vulnerability) do |found|
                allow(found).to receive(:tracked_branch_deleted?).and_return(true)
              end
            end

            it 'returns 422 with reason branch_deleted before the execute service runs', :aggregate_failures do
              expect(::Ai::Catalog::Flows::ExecuteService).not_to receive(:new)

              expect { post api("/ai/duo_workflows/workflows", user), params: resolution_params }
                .to not_change { Ai::DuoWorkflows::Workflow.count }
                .and not_change { ::Vulnerabilities::TriggeredWorkflow.count }

              expect(response).to have_gitlab_http_status(:unprocessable_entity)
              expect(json_response['reason']).to eq('branch_deleted')
            end
          end

          context 'when the caller cannot execute the flow' do
            before do
              stub_ability(user, resolution_consumer, execute_ai_catalog_item: false)
              allow(::Ai::Catalog::Flows::ExecuteService).to receive(:new).and_call_original
              allow_next_found_instance_of(Vulnerability) do |found|
                allow(found).to receive(:tracked_branch_deleted?).and_return(true)
              end
            end

            it 'returns the permission error instead of revealing the branch state', :aggregate_failures do
              post api("/ai/duo_workflows/workflows", user), params: resolution_params

              expect(response).to have_gitlab_http_status(:bad_request)
              expect(json_response['message']).to include('You have insufficient permissions')
              expect(json_response['reason']).to be_nil
            end
          end

          context 'when a resolution session is running' do
            before do
              create(:vulnerability_triggered_workflow, :resolve_sast_vulnerability,
                vulnerability_occurrence: vulnerability.vulnerability_finding,
                workflow: create(:duo_workflows_workflow, :running, user: user, project: execution_project))
            end

            it 'refuses the start without executing the flow', :aggregate_failures do
              expect(::Ai::Catalog::Flows::ExecuteService).not_to receive(:new)

              post api("/ai/duo_workflows/workflows", user), params: resolution_params

              expect(response).to have_gitlab_http_status(:conflict)
              expect(json_response['reason']).to eq('resolution_in_progress')
              expect(json_response['message']).to start_with(
                'A session that resolves this vulnerability is already running.'
              )
            end
          end
        end

        context 'when tracking internal events for Secret Detection vulnerability FP detection via consumer' do
          let_it_be(:sd_project_consumer) do
            sd_flow_item = create(:ai_catalog_flow, :public, project: flow_project,
              foundational_flow_reference: 'secrets_fp_detection/v1')
            sd_service_account = create(:user, :service_account,
              composite_identity_enforced: true,
              provisioned_by_group: consumer_group
            )
            sd_group_consumer = create(:ai_catalog_item_consumer,
              item: sd_flow_item,
              group: consumer_group,
              service_account: sd_service_account
            )
            create(:ai_catalog_item_consumer,
              item: sd_flow_item,
              project: execution_project,
              parent_item_consumer: sd_group_consumer
            )
          end

          let_it_be(:vulnerability) { create(:vulnerability, project: execution_project) }

          let(:sd_api_params) do
            {
              project_id: execution_project.id,
              ai_catalog_item_consumer_id: sd_project_consumer.id,
              start_workflow: true,
              goal: vulnerability.id.to_s
            }
          end

          before do
            fake_workflow = build(:duo_workflows_workflow, user: user, project: execution_project)

            allow(::Ai::Catalog::Flows::ExecuteService).to receive(:new).and_return(
              instance_double(
                Ai::Catalog::Flows::ExecuteService,
                execute: ServiceResponse.success(
                  payload: { workflow: fake_workflow, workload_id: 124 }
                )
              )
            )
          end

          it 'tracks the event with correct properties' do
            expect do
              post api("/ai/duo_workflows/workflows", user), params: sd_api_params
            end.to trigger_internal_events(
              'trigger_secret_detection_vulnerability_fp_detection_workflow'
            ).with(project: execution_project,
              category: 'InternalEventTracking',
              additional_properties: {
                label: 'manual',
                value: vulnerability.id,
                property: vulnerability.severity,
                ref_type: 'default_branch'
              }
            )

            expect(response).to have_gitlab_http_status(:created)
          end

          context 'when vulnerability does not exist' do
            it 'does not track the event' do
              expect do
                post api("/ai/duo_workflows/workflows", user),
                  params: sd_api_params.merge(goal: non_existing_record_id.to_s)
              end.not_to trigger_internal_events(
                'trigger_secret_detection_vulnerability_fp_detection_workflow'
              )
            end
          end

          context 'when consumer is not for a tracked workflow' do
            it 'does not track the event' do
              expect do
                post api("/ai/duo_workflows/workflows", user),
                  params: sd_api_params.merge(ai_catalog_item_consumer_id: project_consumer.id)
              end.not_to trigger_internal_events(
                'trigger_secret_detection_vulnerability_fp_detection_workflow'
              )
            end
          end
        end

        context 'when tracking internal events for resolve dependency bump via consumer' do
          let_it_be(:rdb_project_consumer) do
            rdb_flow_item = create(:ai_catalog_flow, :public, project: flow_project,
              foundational_flow_reference: 'resolve_dependency_bump/v1')
            rdb_service_account = create(:user, :service_account,
              composite_identity_enforced: true,
              provisioned_by_group: consumer_group
            )
            rdb_group_consumer = create(:ai_catalog_item_consumer,
              item: rdb_flow_item,
              group: consumer_group,
              service_account: rdb_service_account
            )
            create(:ai_catalog_item_consumer,
              item: rdb_flow_item,
              project: execution_project,
              parent_item_consumer: rdb_group_consumer
            )
          end

          let_it_be(:merge_request) do
            create(:merge_request, source_project: execution_project, target_project: execution_project)
          end

          let(:rdb_api_params) do
            {
              project_id: execution_project.id,
              ai_catalog_item_consumer_id: rdb_project_consumer.id,
              start_workflow: true,
              goal: 'https://gitlab.example.com/pipelines/1'
            }
          end

          before do
            fake_workflow = create(:duo_workflows_workflow, user: user, project: execution_project,
              merge_request: merge_request, workflow_definition: 'resolve_dependency_bump/v1')

            allow(::Ai::Catalog::Flows::ExecuteService).to receive(:new).and_return(
              instance_double(
                Ai::Catalog::Flows::ExecuteService,
                execute: ServiceResponse.success(
                  payload: { workflow: fake_workflow, workload_id: 124 }
                )
              )
            )
          end

          it 'tracks the event with correct properties' do
            expect do
              post api("/ai/duo_workflows/workflows", user), params: rdb_api_params
            end.to trigger_internal_events(
              'trigger_resolve_dependency_bump_workflow'
            ).with(project: execution_project,
              category: 'InternalEventTracking',
              additional_properties: {
                label: 'manual',
                value: merge_request.id,
                property: '1'
              }
            ).and increment_usage_metrics(
              'counts.count_total_trigger_resolve_dependency_bump_workflow_monthly',
              'counts.count_total_trigger_resolve_dependency_bump_workflow_weekly',
              'counts.count_total_trigger_resolve_dependency_bump_workflow'
            )

            expect(response).to have_gitlab_http_status(:created)
          end

          context 'when the catalog item still stores the old reference' do
            before do
              Ai::Catalog::Item.find(rdb_project_consumer.ai_catalog_item_id)
                .update!(foundational_flow_reference: 'resolve_dependency_bump/experimental')
            end

            it 'tracks the event' do
              expect do
                post api("/ai/duo_workflows/workflows", user), params: rdb_api_params
              end.to trigger_internal_events('trigger_resolve_dependency_bump_workflow')
            end
          end

          context 'when an earlier run on the merge request stored the old definition' do
            before do
              create(:duo_workflows_workflow, user: user, project: execution_project,
                merge_request: merge_request, workflow_definition: 'resolve_dependency_bump/experimental')
            end

            it 'counts it in the iteration' do
              expect do
                post api("/ai/duo_workflows/workflows", user), params: rdb_api_params
              end.to trigger_internal_events('trigger_resolve_dependency_bump_workflow').with(
                project: execution_project,
                category: 'InternalEventTracking',
                additional_properties: { label: 'manual', value: merge_request.id, property: '2' }
              )
            end
          end

          context 'when the workflow has no merge request' do
            before do
              fake_workflow = create(:duo_workflows_workflow, user: user, project: execution_project,
                workflow_definition: 'resolve_dependency_bump/v1')

              allow(::Ai::Catalog::Flows::ExecuteService).to receive(:new).and_return(
                instance_double(
                  Ai::Catalog::Flows::ExecuteService,
                  execute: ServiceResponse.success(
                    payload: { workflow: fake_workflow, workload_id: 124 }
                  )
                )
              )
            end

            it 'still tracks the event, without the merge request attribution' do
              expect do
                post api("/ai/duo_workflows/workflows", user), params: rdb_api_params
              end.to trigger_internal_events(
                'trigger_resolve_dependency_bump_workflow'
              ).with(project: execution_project,
                category: 'InternalEventTracking',
                additional_properties: { label: 'manual' }
              ).and increment_usage_metrics(
                'counts.count_total_trigger_resolve_dependency_bump_workflow_monthly',
                'counts.count_total_trigger_resolve_dependency_bump_workflow_weekly',
                'counts.count_total_trigger_resolve_dependency_bump_workflow'
              )

              expect(response).to have_gitlab_http_status(:created)
            end
          end
        end
      end

      context 'when ai_catalog_item_consumer_id is for a flow inherited from the top-level group' do
        let_it_be(:inheriting_group) { create(:group) }
        let_it_be(:project_developer) { create(:user) }
        let_it_be(:project_reporter) { create(:user) }
        let_it_be_with_reload(:inheriting_project) do
          create(:project, :small_repo, group: inheriting_group,
            developers: project_developer, reporters: project_reporter)
        end

        let_it_be(:flow) do
          create(:ai_catalog_flow, :public, project: create(:project, group: inheriting_group)) do |flow|
            flow.latest_version.update!(release_date: Time.current)
          end
        end

        let_it_be_with_reload(:inherited_service_account) do
          create(:user, :service_account, composite_identity_enforced: true, provisioned_by_group: inheriting_group)
        end

        let_it_be(:inheritance_consumer) do
          create(:ai_catalog_item_consumer, :inheritance,
            item: flow, group: inheriting_group, service_account: inherited_service_account)
        end

        let(:current_user) { project_developer }
        let(:params) do
          {
            project_id: inheriting_project.id,
            ai_catalog_item_consumer_id: inheritance_consumer.id,
            start_workflow: true,
            goal: 'Do the thing'
          }
        end

        before_all do
          inheriting_project.update!(duo_features_enabled: true, duo_remote_flows_enabled: true,
            allow_composite_identities_to_run_pipelines: true)
        end

        before do
          allow(::Gitlab::Llm::StageCheck).to receive(:available?)
            .with(inheriting_group, :ai_catalog).and_return(true)
          allow(::Gitlab::Llm::StageCheck).to receive(:available?)
            .with(inheriting_group, :ai_catalog_flows).and_return(true)
          allow(::Gitlab::Llm::StageCheck).to receive(:available?)
            .with(flow.project, :ai_catalog).and_return(true)
          allow(::Gitlab::Llm::StageCheck).to receive(:available?)
            .with(inheriting_project, :ai_catalog).and_return(true)
          allow(::Gitlab::Llm::StageCheck).to receive(:available?)
            .with(inheriting_project, :duo_workflow).and_return(true)
          allow(::Gitlab::Llm::StageCheck).to receive(:available?)
            .with(inheriting_project, :ai_catalog_flows).and_return(true)
        end

        shared_examples 'starts the inherited flow in the project' do
          it 'starts the flow with the inherited service account', :aggregate_failures do
            post api(path, current_user), params: params

            expect(response).to have_gitlab_http_status(:created)

            workflow = Ai::DuoWorkflows::Workflow.find(json_response['id'])
            expect(workflow).to have_attributes(
              project: inheriting_project,
              service_account: inherited_service_account,
              ai_catalog_item_version: inheritance_consumer.pinned_version
            )
            expect(json_response['workload']['id']).to eq(Ci::Workloads::Workload.last.id)
            expect(inheriting_project.team.member?(inherited_service_account)).to be(true)
          end
        end

        it_behaves_like 'starts the inherited flow in the project'

        context 'when the project is in a subgroup of the top-level group' do
          let_it_be_with_reload(:inheriting_project) do
            create(:project, :small_repo, group: create(:group, parent: inheriting_group),
              developers: project_developer)
          end

          before_all do
            inheriting_project.update!(duo_features_enabled: true, duo_remote_flows_enabled: true,
              allow_composite_identities_to_run_pipelines: true)
          end

          it_behaves_like 'starts the inherited flow in the project'
        end

        context 'when the consumer is a direct consumer on the top-level group' do
          let_it_be(:direct_group_consumer) do
            create(:ai_catalog_item_consumer, group: inheriting_group,
              item: create(:ai_catalog_flow, :public, project: flow.project))
          end

          let(:params) { super().merge(ai_catalog_item_consumer_id: direct_group_consumer.id) }

          it 'returns forbidden without executing the flow', :aggregate_failures do
            expect(::Ai::Catalog::Flows::ExecuteService).not_to receive(:new)

            post api(path, current_user), params: params

            expect(response).to have_gitlab_http_status(:forbidden)
            expect(json_response['message']).to include('Agent or flow is not enabled for this project')
          end
        end

        context 'when start_workflow is not set' do
          let(:params) { super().except(:start_workflow) }

          it 'does not add the inherited service account to the project', :aggregate_failures do
            post api(path, current_user), params: params

            expect(response).to have_gitlab_http_status(:created)
            expect(inheriting_project.team.member?(inherited_service_account)).to be(false)
          end
        end

        context 'when the inherited service account does not enforce composite identity' do
          before do
            inherited_service_account.update!(composite_identity_enforced: false)
          end

          it 'refuses to start the flow', :aggregate_failures do
            expect { post api(path, current_user), params: params }.not_to change { Ai::DuoWorkflows::Workflow.count }

            expect(response).to have_gitlab_http_status(:forbidden)
            expect(json_response['message']).to include(::API::Helpers::DuoWorkflowHelpers::COMPOSITE_IDENTITY_SERVICE_ACCOUNT_MESSAGE)
          end
        end

        context 'when the user cannot execute the flow in the project' do
          let(:current_user) { project_reporter }

          it 'returns the permission error rather than the composite identity error', :aggregate_failures do
            post api(path, current_user), params: params

            expect(response).to have_gitlab_http_status(:bad_request)
            expect(json_response['message']).to include(::Ai::Catalog::BaseService::INSUFFICIENT_PERMISSIONS_MESSAGE)
            expect(inheriting_project.team.member?(inherited_service_account)).to be(false)
          end
        end

        context 'when the inheritance consumer is on another top-level group' do
          let(:params) do
            super().merge(ai_catalog_item_consumer_id: create(:ai_catalog_item_consumer, :inheritance, item: flow).id)
          end

          it 'returns forbidden without executing the flow', :aggregate_failures do
            expect(::Ai::Catalog::Flows::ExecuteService).not_to receive(:new)

            post api(path, current_user), params: params

            expect(response).to have_gitlab_http_status(:forbidden)
            expect(json_response['message']).to include('Agent or flow is not enabled for this project')
          end
        end

        context 'when the ai_catalog_group_inherited_consumers feature flag is disabled' do
          before do
            stub_feature_flags(ai_catalog_group_inherited_consumers: false)
          end

          it 'returns forbidden without executing the flow', :aggregate_failures do
            expect(::Ai::Catalog::Flows::ExecuteService).not_to receive(:new)

            post api(path, current_user), params: params

            expect(response).to have_gitlab_http_status(:forbidden)
            expect(json_response['message']).to include('Agent or flow is not enabled for this project')
          end
        end
      end

      context 'when foundational flow resolves no flow_config_id' do
        let(:params) { super().merge(workflow_definition: 'developer/v1') }

        before do
          allow(::Ai::DuoWorkflows::FoundationalFlowStartParamsResolver).to receive(:call).and_return({})
        end

        it 'returns forbidden and drops the created session to failed', :aggregate_failures do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:forbidden)
          expect(json_response['message'])
            .to eq("403 Forbidden - #{::Ai::DuoWorkflows::FoundationalFlowBinding::UNBOUND_ERROR}")
          expect(Ai::DuoWorkflows::Workflow.last.status_name).to eq(:failed)
          expect(Ai::DuoWorkflows::Workflow.last.drop_reason).to eq('start_failed')
        end
      end

      context 'when OAuth token creation fails' do
        before do
          allow_next_instance_of(::Ai::DuoWorkflows::WorkflowContextGenerationService) do |service|
            allow(service).to receive(:generate_oauth_token_with_composite_identity_support)
              .and_return(ServiceResponse.error(message: 'OAuth token creation failed', http_status: :forbidden)) # rubocop:disable Gitlab/ServiceResponse -- Preserve the actual behavior of the service response.
          end
        end

        it 'returns api error' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:forbidden)
          expect(Ai::DuoWorkflows::Workflow.last.status_name).to eq(:failed)
        end
      end

      context 'when workflow token creation fails' do
        context 'with usage quota exceeded error code' do
          before do
            allow_next_instance_of(::Ai::DuoWorkflows::WorkflowContextGenerationService) do |service|
              allow(service).to receive(:generate_workflow_token)
                .and_return(ServiceResponse.error(message: 'Consumer does not have sufficient ' \
                                                    'credits for this request. Error code: USAGE_QUOTA_EXCEEDED'))
            end
          end

          it 'returns forbidden with specific message' do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:forbidden)
            expect(json_response['message']).to eq(
              "You don't have enough GitLab Credits to run this flow. Contact your " \
                "administrator for more credits."
            )
            expect(Ai::DuoWorkflows::Workflow.last.status_name).to eq(:failed)
          end
        end

        context 'with any other error' do
          before do
            allow_next_instance_of(::Ai::DuoWorkflows::WorkflowContextGenerationService) do |service|
              allow(service).to receive(:generate_workflow_token)
                                  .and_return(ServiceResponse.error(message: 'workflow token creation failed'))
            end
          end

          it 'returns api error' do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:bad_request)
            expect(Ai::DuoWorkflows::Workflow.last.status_name).to eq(:failed)
          end
        end
      end

      context 'when Langsmith-Trace header is provided' do
        it 'passes langsmith_trace to StartWorkflowService' do
          expect(::Ai::DuoWorkflows::StartWorkflowService).to receive(:new).with(
            workflow: anything,
            params: hash_including(langsmith_trace: 'trace-id-456')
          ).and_call_original

          post api(path, user), params: params, headers: { 'Langsmith-Trace' => 'trace-id-456' }

          expect(response).to have_gitlab_http_status(:created)
        end
      end

      context 'when Langsmith-Trace header is not provided' do
        it 'does not pass langsmith_trace to StartWorkflowService' do
          expect(::Ai::DuoWorkflows::StartWorkflowService).to receive(:new).with(
            workflow: anything,
            params: hash_not_including(:langsmith_trace)
          ).and_call_original

          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:created)
        end
      end

      it 'passes service_account from composite identity to StartWorkflowService' do
        expect(::Ai::DuoWorkflows::StartWorkflowService).to receive(:new).with(
          workflow: anything,
          params: hash_including(:service_account)
        ).and_call_original

        post api(path, user), params: params

        expect(response).to have_gitlab_http_status(:created)
      end

      it 'mints the composite oauth token with the workload credential lifetime' do
        expect_next_instance_of(::Ai::DuoWorkflows::WorkflowContextGenerationService) do |service|
          expect(service).to receive(:generate_oauth_token_with_composite_identity_support)
            .with(expires_in: ::Ai::DuoWorkflows::WorkloadCredential::EXPIRES_IN)
            .and_call_original
        end

        post api(path, user), params: params

        expect(response).to have_gitlab_http_status(:created)
      end

      context 'when composite identity does not resolve a service account' do
        before do
          stub_feature_flags(enforce_composite_identity_for_api_started_workflows: false)
          allow(::Gitlab::Auth::Identity).to receive(:resolve_composite_identity_actor)
            .with(user).and_return(user)
        end

        it 'falls back to the duo workflow service account' do
          expect(::Ai::DuoWorkflows::StartWorkflowService).to receive(:new).with(
            workflow: anything,
            params: hash_including(service_account: service_account)
          ).and_call_original

          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:created)
        end

        it 'ensures the duo workflow service account has project access' do
          expect(::Ai::ServiceAccountMemberAddService).to receive(:new)
            .with(project, service_account).and_call_original

          post api(path, user), params: params
        end

        context 'when duo workflow service account is also not configured' do
          before do
            ::Ai::Setting.for_organization(project.organization).update!(duo_workflow_service_account_user_id: nil)
          end

          it 'returns forbidden' do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:forbidden)
            expect(json_response['message']).to include('Service account is required')
          end
        end
      end

      context 'when the flow owns an additional_context_resolver (e.g. recommend_reviewers)' do
        let(:reviewer_data) { { "reviewers" => ["alice"] } }
        let(:params) do
          {
            project_id: project.id,
            workflow_definition: 'recommend_reviewers/v1',
            merge_request_id: merge_request.iid,
            start_workflow: true,
            goal: 'Recommend reviewers for this merge request'
          }
        end

        before do
          allow_next_instance_of(::Ai::Catalog::FoundationalFlow::RecommendReviewers::Context, merge_request) do |ctx|
            allow(ctx).to receive(:build).and_return(reviewer_data)
          end
        end

        it 'includes the flow envelope in the additional context built for the session' do
          expect(Ci::Workloads::RunWorkloadService)
            .to receive(:new).and_wrap_original do |method, **kwargs|
            variables = kwargs[:workload_definition].variables
            parsed_context = ::Gitlab::Json::SafeParser.parse(variables[:DUO_WORKFLOW_ADDITIONAL_CONTEXT_CONTENT])
            envelope = parsed_context.find { |ctx| ctx["Category"] == "agent_platform_recommend_reviewers_context" }

            expect(::Gitlab::Json::SafeParser.parse(envelope["Content"])).to eq(reviewer_data)
            method.call(**kwargs)
          end

          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:created)
        end
      end
    end

    context 'with callback_hook_id' do
      let_it_be(:group_hook) { create(:group_hook, group: group, duo_flow_callback_enabled: true) }
      let_it_be(:project_hook) { create(:project_hook, project: project, duo_flow_callback_enabled: true) }

      before do
        stub_licensed_features(group_webhooks: true)
        stub_feature_flags(duo_flow_callback_hooks: group)
        allow(Gitlab::AiGateway).to receive(:public_headers).and_return({})
      end

      shared_examples 'attaches the callback hook' do
        it 'persists the hook in messaging_callback_context' do
          post api(path, user), params: params.merge(callback_hook_id: hook.id)

          expect(response).to have_gitlab_http_status(:created)
          expect(Ai::DuoWorkflows::Workflow.last.messaging_callback_context).to include(
            'adapter' => 'webhook',
            'hook_id' => hook.id
          )
        end
      end

      shared_examples 'rejects the callback hook' do
        it 'returns bad request rather than a workflow with no callback' do
          post api(path, user), params: params.merge(callback_hook_id: hook.id)

          expect(response).to have_gitlab_http_status(:bad_request)
        end
      end

      context 'with a hook on the project itself' do
        let(:hook) { project_hook }

        it_behaves_like 'attaches the callback hook'
      end

      # The flow runs in a project, the hook lives on its group: the shape that
      # regressed when ancestor resolution was dropped from the finder.
      context 'with a hook on an ancestor group' do
        let(:hook) { group_hook }

        it_behaves_like 'attaches the callback hook'

        context 'when group webhooks are not licensed' do
          before do
            stub_licensed_features(group_webhooks: false)
          end

          it_behaves_like 'rejects the callback hook'
        end
      end

      context 'when client_reference is also provided' do
        it 'echoes it back through the callback context' do
          post api(path, user), params: params.merge(callback_hook_id: group_hook.id, client_reference: 'run-abc')

          expect(response).to have_gitlab_http_status(:created)
          expect(Ai::DuoWorkflows::Workflow.last.messaging_callback_context['client_reference']).to eq('run-abc')
        end
      end

      # client_reference is echoed into every callback payload, so it is bounded.
      context 'when client_reference is longer than the allowed limit' do
        it 'returns bad request' do
          post api(path, user), params: params.merge(callback_hook_id: group_hook.id, client_reference: 'a' * 256)

          expect(response).to have_gitlab_http_status(:bad_request)
        end
      end

      context 'when the hook does not have Duo flow callbacks enabled' do
        let(:hook) { create(:group_hook, group: group) }

        it_behaves_like 'rejects the callback hook'
      end

      context 'when the hook belongs to another hierarchy' do
        let(:hook) { create(:group_hook, duo_flow_callback_enabled: true) }

        it_behaves_like 'rejects the callback hook'
      end

      context 'when no hook has that id' do
        let(:hook) { instance_double(GroupHook, id: non_existing_record_id) }

        it_behaves_like 'rejects the callback hook'
      end

      # A silent 201 here would leave the client waiting for events that are
      # never sent, which is worse than an explicit failure.
      context 'when the feature flag is disabled' do
        before do
          stub_feature_flags(duo_flow_callback_hooks: false)
        end

        let(:hook) { group_hook }

        it_behaves_like 'rejects the callback hook'
      end

      context 'when the flag is enabled for a different namespace' do
        before do
          stub_feature_flags(duo_flow_callback_hooks: create(:group))
        end

        let(:hook) { group_hook }

        it_behaves_like 'rejects the callback hook'
      end

      context 'when Duo Agent Platform is unavailable' do
        before do
          allow(::Ai::DuoWorkflow).to receive(:duo_agent_platform_available?).and_return(false)
        end

        let(:hook) { group_hook }

        it_behaves_like 'rejects the callback hook'
      end

      context 'without a callback_hook_id' do
        it 'creates the workflow with no callback context' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:created)
          expect(Ai::DuoWorkflows::Workflow.last.messaging_callback_context).to be_blank
        end
      end

      # Everything above stops at the persisted callback context. This is the only
      # example that exercises the claim that delivery reuses the webhook stack.
      context 'when the flow reaches a terminal state', :sidekiq_inline do
        let_it_be(:delivery_hook) do
          create(:project_hook, project: project, duo_flow_callback_enabled: true,
            url: 'https://callbacks.example.com/duo')
        end

        let(:delivered) { [] }

        before do
          stub_full_request(delivery_hook.url, method: :post, port: 443).to_return do |request|
            delivered << request
            { status: 200, body: '' }
          end
        end

        it 'POSTs the lifecycle events through WebHookService and logs each delivery' do
          post api(path, user), params: params.merge(callback_hook_id: delivery_hook.id, client_reference: 'run-1')

          expect(response).to have_gitlab_http_status(:created)

          workflow = Ai::DuoWorkflows::Workflow.last
          # Keep the final message on the plain checkpoint rather than the
          # incremental blob store: checkpoint storage is not what is under test.
          workflow.update!(incremental_checkpoints_enabled: false)
          workflow.start!

          # flow.completed carries the agent's final message, which CallbackWorker
          # reads off the last checkpoint. Without one the flow reports no_response.
          create(:duo_workflows_checkpoint, workflow: workflow, project: project,
            checkpoint: { 'channel_values' => {
              'ui_chat_log' => [{ 'message_type' => 'agent', 'content' => 'All done!' }]
            } })

          workflow.finish!

          bodies = delivered.map { |request| Gitlab::Json::SafeParser.parse(request.body) }
          expect(bodies.map { |body| body['event'] }).to eq(%w[flow.started flow.completed])

          completed = bodies.last
          expect(completed).to include(
            'object_kind' => 'duo_workflow',
            'version' => '1',
            'client_reference' => 'run-1'
          )
          expect(completed['result']).to eq({ 'message' => 'All done!' })
          expect(completed['workflow']).to include('id' => workflow.id, 'status' => 'finished')
          expect(completed['project']).to include('id' => project.id)
          expect(completed['user']).to include('id' => user.id)

          # The signature headers are added by WebHookService, so finding them here
          # is the evidence that delivery went through the shared webhook stack.
          expect(delivered.last.headers).to include(
            'X-Gitlab-Event' => 'Duo Flow Callback',
            'Webhook-Id' => completed['event_id'],
            'Idempotency-Key' => completed['event_id']
          )
          expect(bodies.map { |body| body['event_id'] }.uniq.size).to eq(2)

          logs = WebHookLog.where(web_hook: delivery_hook)
          expect(logs.count).to eq(2)
          expect(logs.map { |log| log.request_data['event'] })
            .to contain_exactly('flow.started', 'flow.completed')
        end
      end
    end
  end
end

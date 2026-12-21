# frozen_string_literal: true

require 'spec_helper'
require 'gitlab/duo_workflow_service'

RSpec.describe API::Ai::DuoWorkflows::Workflows, :with_current_organization, feature_category: :runner_execution do # rubocop:disable RSpec/SpecFilePathFormat -- split from workflows_spec.rb by endpoint
  include_context 'with Duo Workflows API setup'

  describe 'POST /ai/duo_workflows/workflows/:workflow_id/resume' do
    let(:input_required_workflow) do
      create(:duo_workflows_workflow, user: user, project: project, status: 6)
    end

    let(:path) { "/ai/duo_workflows/workflows/#{input_required_workflow.id}/resume" }
    let(:params) { { human_approval: true, human_message: 'looks good' } }

    before do
      project.project_setting.update!(duo_remote_flows_enabled: true)
      allow_next_instance_of(::Ai::DuoWorkflow::DuoWorkflowService::Client) do |client|
        allow(client).to receive(:generate_token).and_return(
          ServiceResponse.success(payload: { token: 'an-encrypted-token' })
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
      allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)

      pipeline = create(:ci_pipeline, :success, project: project)
      workload = create(:ci_workload, pipeline: pipeline, project: project)
      input_required_workflow.workflows_workloads.create!(workload: workload, project: project)
    end

    context 'when workflow is not found' do
      let(:path) { "/ai/duo_workflows/workflows/#{non_existing_record_id}/resume" }

      it 'returns 404 without counting the request', :aggregate_failures do
        post api(path, user), params: params

        expect(response).to have_gitlab_http_status(:not_found)
        expect(Gitlab::ApplicationRateLimiter).not_to have_received(:throttled_request?)
          .with(anything, anything, :duo_workflow_session_resume, anything)
      end
    end

    it_behaves_like 'a per-user Duo session rate limit', :duo_workflow_session_resume do
      let(:rate_limited_request) { post api(path, user), params: params }
      let(:rate_limited_side_effect) { -> { input_required_workflow.reload.status } }
    end

    context 'when identity verification is required' do
      include_context 'when identity verification blocks the user'

      before do
        # find_workflow! only reaches the identity verification branch once the read ability has failed
        allow(Ability).to receive(:allowed?).and_call_original
        allow(Ability).to receive(:allowed?)
          .with(user, :read_duo_workflow, input_required_workflow).and_return(false)
      end

      it 'refuses to resume and names identity verification', :aggregate_failures do
        post api(path, user), params: params

        expect(response).to have_gitlab_http_status(:forbidden)
        expect(json_response['message']).to include('Identity verification is required')
      end
    end

    context 'when a Duo automation service account resumes its session with a personal access token' do
      include_context 'with scheduled triggers available'

      let_it_be(:automation_sa) do
        create(:service_account, composite_identity_enforced: false, developer_of: project)
      end

      let(:pat) { create(:personal_access_token, user: automation_sa, scopes: [:api]) }
      let(:input_required_workflow) do
        create(:duo_workflows_workflow, user: automation_sa, project: project, status: 6, trigger_source: :scheduled)
      end

      before do
        create(:ai_flow_trigger, :autonomous, project: project, autonomous_service_account: automation_sa)
      end

      it 'rejects the token' do
        post api(path, personal_access_token: pat), params: params

        expect(response).to have_gitlab_http_status(:unauthorized)
      end
    end

    context 'when workflow is not in input_required state' do
      let(:input_required_workflow) do
        create(:duo_workflows_workflow, user: user, project: project, status: 1)
      end

      it 'returns 403 for a decision' do
        post api(path, user), params: { human_approval: true }

        expect(response).to have_gitlab_http_status(:forbidden)
      end

      it 'returns 409 for a message, since the session is busy with a turn' do
        post api(path, user), params: params

        expect(response).to have_gitlab_http_status(:conflict)
      end
    end

    context 'when workflow is in input_required state but has no completed workload pipeline' do
      let(:input_required_workflow) do
        workflow = create(:duo_workflows_workflow, user: user, project: project, status: 6)
        pipeline = create(:ci_pipeline, project: project)
        workload = create(:ci_workload, pipeline: pipeline, project: project)
        workflow.workflows_workloads.create!(workload: workload, project: project)
        workflow
      end

      it 'returns 403' do
        post api(path, user), params: params

        expect(response).to have_gitlab_http_status(:forbidden)
      end
    end

    context 'when human_approval is missing' do
      it 'returns 400' do
        post api(path, user), params: params.except(:human_approval)

        expect(response).to have_gitlab_http_status(:bad_request)
      end
    end

    context 'when no catalog item is found for the workflow' do
      it 'returns 404' do
        post api(path, user), params: params

        expect(response).to have_gitlab_http_status(:not_found)
        expect(json_response['message']).to include('AI Catalog item not found for this workflow')
      end
    end

    context 'with a foundational chat agent workflow' do
      let_it_be(:default_organization) { create(:organization) }

      let(:input_required_workflow) do
        create(:duo_workflows_workflow, user: user, project: project, status: 6,
          workflow_definition: 'analytics_agent/v1')
      end

      let(:resume_service) do
        instance_double(
          ::Ai::DuoWorkflows::ResumeWorkflowService,
          execute: ServiceResponse.success(payload: { workflow: input_required_workflow, workload_id: 7 })
        )
      end

      before do
        allow(::Organizations::Organization).to receive(:default_organization).and_return(default_organization)
      end

      def resume_params_for(request_params)
        resume_params = nil
        allow(::Ai::DuoWorkflows::ResumeWorkflowService).to receive(:new) do |args|
          resume_params = args[:params]
          resume_service
        end

        post api(path, user), params: request_params

        expect(response).to have_gitlab_http_status(:created)
        resume_params
      end

      it 'sends an approval as the reply with no decision flag, since the executor rejects a message alongside one' do
        resume_params = resume_params_for(params)

        expect(resume_params).to include(goal: 'looks good')
        expect(resume_params).not_to include(:human_approval, :human_message)
        expect(json_response['id']).to eq(input_required_workflow.id)
      end

      it 'sends a generic reply when an approval carries no message' do
        expect(resume_params_for(human_approval: true)).to include(goal: 'Approved. Continue.')
      end

      context 'when the stored environment is local' do
        before do
          input_required_workflow.update!(environment: :chat)
        end

        it 'mints the resumed run on web rules, since it runs server-side' do
          expect(::Ai::DuoWorkflows::WorkflowContextGenerationService).to receive(:new)
            .with(hash_including(surface: ::Ai::ToolRules::GovernanceSurface::WEB)).and_call_original

          resume_params_for(params)
        end
      end

      it 'sends a rejection as a decision with its reason' do
        expect(resume_params_for(human_approval: false, human_message: 'no, stop'))
          .to include(human_approval: false, human_message: 'no, stop')
      end

      it 'sends a rejection without a reason as a decision' do
        expect(resume_params_for(human_approval: false)).to include(human_approval: false)
      end

      %i[plan_approval_required tool_call_approval_required].each do |status|
        context "when the workflow is waiting in #{status}" do
          let(:input_required_workflow) do
            create(:duo_workflows_workflow, status, user: user, project: project,
              workflow_definition: 'analytics_agent/v1')
          end

          it 'sends an approval without a message as a decision, not a goal' do
            resume_params = resume_params_for(human_approval: true)

            expect(resume_params).to include(human_approval: true)
            expect(resume_params).not_to include(:goal, :human_message)
          end

          it 'sends a rejection as a decision with its reason' do
            expect(resume_params_for(human_approval: false, human_message: 'no, stop'))
              .to include(human_approval: false, human_message: 'no, stop')
          end

          it 'sends a rejection without a reason as a decision' do
            expect(resume_params_for(human_approval: false)).to include(human_approval: false)
          end

          it 'refuses an approval with a message before creating any credentials', :aggregate_failures do
            expect(::Ai::DuoWorkflows::CreateOauthAccessTokenService).not_to receive(:new)
            expect(::Ai::DuoWorkflow::DuoWorkflowService::Client).not_to receive(:new)
            expect(::Ai::DuoWorkflows::ResumeWorkflowService).not_to receive(:new)

            post api(path, user), params: { human_approval: true, human_message: 'looks good' }

            expect(response).to have_gitlab_http_status(:bad_request)
            expect(json_response['message']).to include('human_message cannot be sent with human_approval=true')
          end
        end
      end

      it 'ignores start parameters the route does not declare' do
        resume_params = resume_params_for(
          human_approval: false, human_message: 'no, stop', goal: 'another goal', source_branch: 'feature'
        )

        expect(resume_params).not_to include(:goal, :source_branch, :additional_context)
      end

      it 'reads tool approval from the project rather than its top-level group' do
        project.project_setting.update!(tool_approval_for_session_enabled: true)
        group.namespace_settings.update!(tool_approval_for_session_enabled: false)

        metadata = Gitlab::Json::SafeParser.parse(resume_params_for(params)[:workflow_metadata])

        expect(metadata['tool_approval_for_session_enabled']).to be(true)
      end

      it 'resumes under the service account the session started with, not the one the request resolves to' do
        started_with = create(:user, :service_account, composite_identity_enforced: true)
        input_required_workflow.update!(service_account: started_with)

        expect(resume_params_for(params)).to include(service_account: started_with)
      end

      context 'when the session has no service account and the caller is not a composite identity' do
        before do
          allow(::Gitlab::Auth::Identity).to receive(:resolve_composite_identity_actor).with(user).and_return(nil)
        end

        it 'refuses to resume and starts no workload', :aggregate_failures do
          expect(input_required_workflow.service_account).to be_nil

          expect { post api(path, user), params: params }.not_to change { ::Ci::Workloads::Workload.count }

          expect(response).to have_gitlab_http_status(:forbidden)
          expect(json_response['message'])
            .to include(::API::Helpers::DuoWorkflowHelpers::COMPOSITE_IDENTITY_SERVICE_ACCOUNT_MESSAGE)
        end
      end

      it 'does not look for a catalog consumer' do
        expect(::Ai::Catalog::Flows::ExecuteService).not_to receive(:new)

        resume_params_for(params)
      end

      it 'resolves the flow config from the workflow definition' do
        expect(::Ai::DuoWorkflows::FoundationalFlowStartParamsResolver).to receive(:call).with(
          'analytics_agent/v1', project, hash_including(:user)
        ).and_call_original

        resume_params_for(params)
      end

      it 'resumes on the version the session runs' do
        input_required_workflow.update!(
          flow_metadata_json: { flow_id: 'analytics_agent', schema_version: 'v1', flow_version: '1.2.0',
                                flow_version_constraint: '^1.0.0' }.to_json
        )

        expect(resume_params_for(params)).to include(flow_config_id: 'analytics_agent', flow_version: '1.2.0')
      end
    end

    context 'with a foundational chat agent session started over MCP on Workhorse', :clean_gitlab_redis_shared_state do
      let(:status_trait) { :input_required }
      let(:session) do
        create(:duo_workflows_workflow, status_trait, user: user, project: project, environment: :ambient,
          workflow_definition: 'analytics_agent/v1', source_type: :mcp)
      end

      let(:path) { "/ai/duo_workflows/workflows/#{session.id}/resume" }

      let_it_be(:default_organization) { create(:organization) }

      before do
        allow(::Organizations::Organization).to receive(:default_organization).and_return(default_organization)
        allow(::Ai::Messaging::ServerSideTurnWorker).to receive(:perform_async)
      end

      def resume(request_params = params)
        post api(path, user), params: request_params
      end

      it 'continues it on Workhorse with the reply, and reports no workload', :aggregate_failures do
        expect(::Ai::DuoWorkflows::ResumeWorkflowService).not_to receive(:new)

        resume

        expect(response).to have_gitlab_http_status(:created)
        expect(json_response['id']).to eq(session.id)
        expect(json_response['workload']).to be_nil
        expect(::Ai::Messaging::ServerSideTurnWorker).to have_received(:perform_async)
          .with(session.id, nil, 'looks good', {})
      end

      it 'words a bare decision the way the CI path does', :aggregate_failures do
        resume(human_approval: true)
        expect(::Ai::Messaging::ServerSideTurnWorker).to have_received(:perform_async)
          .with(session.id, nil, 'Approved. Continue.', {})

        ::Ai::DuoWorkflows::TurnClaim.new(session.id).release
        resume(human_approval: false)
        expect(::Ai::Messaging::ServerSideTurnWorker).to have_received(:perform_async)
          .with(session.id, nil, 'Rejected. Do not proceed.', {})
      end

      context 'when it waits for a tool call approval' do
        let(:status_trait) { :tool_call_approval_required }

        it 'sends an approval as the decision itself' do
          resume(human_approval: true)

          expect(::Ai::Messaging::ServerSideTurnWorker).to have_received(:perform_async)
            .with(session.id, { 'approval' => {} }, nil, {})
        end

        it 'sends a rejection with its reason' do
          resume(human_approval: false, human_message: 'Too risky')

          expect(::Ai::Messaging::ServerSideTurnWorker).to have_received(:perform_async)
            .with(session.id, { 'rejection' => { 'message' => 'Too risky' } }, nil, {})
        end

        it 'refuses an approval with a message, as the CI path does, without taking the turn', :aggregate_failures do
          resume(human_approval: true, human_message: 'looks good')

          expect(response).to have_gitlab_http_status(:bad_request)
          expect(json_response['message']).to include('human_message cannot be sent with human_approval=true')
          expect(::Ai::Messaging::ServerSideTurnWorker).not_to have_received(:perform_async)
          expect(::Ai::DuoWorkflows::TurnClaim.new(session.id).obtain).to be(true)
        end
      end

      it 'refuses a second answer while the first turn is still queued', :aggregate_failures do
        resume
        expect(response).to have_gitlab_http_status(:created)

        resume(human_approval: false, human_message: 'Actually, stop')

        expect(response).to have_gitlab_http_status(:conflict)
        expect(json_response['message']).to include('already running a turn')
        expect(::Ai::Messaging::ServerSideTurnWorker).to have_received(:perform_async).once
      end

      it 'refuses an answer when the previous turn resumes after the session was read', :aggregate_failures do
        allow_next_instance_of(::Ai::DuoWorkflows::TurnClaim) do |claim|
          allow(claim).to receive(:obtain).and_wrap_original do |obtain|
            previous_turn = ::Ai::DuoWorkflows::Workflow.find(session.id)
            previous_turn.resume! if previous_turn.input_required?
            obtain.call
          end
        end

        resume

        expect(response).to have_gitlab_http_status(:conflict)
        expect(json_response['message']).to include('already running a turn')
        expect(::Ai::Messaging::ServerSideTurnWorker).not_to have_received(:perform_async)
        expect(::Ai::DuoWorkflows::TurnClaim.new(session.id).obtain).to be(true)
      end

      it 'checks the status again on the primary, which a lagging replica would not show' do
        lb_session = ::Gitlab::Database::LoadBalancing::SessionMap.current(::Ai::DuoWorkflows::Workflow.load_balancer)
        allow(::Gitlab::Database::LoadBalancing::SessionMap).to receive(:current).and_call_original
        allow(::Gitlab::Database::LoadBalancing::SessionMap)
          .to receive(:current).with(::Ai::DuoWorkflows::Workflow.load_balancer).and_return(lb_session)
        expect(lb_session).to receive(:use_primary).at_least(:once).and_call_original

        resume
      end

      context 'when the turn cannot be started' do
        before do
          allow_next_instance_of(::Ai::DuoWorkflows::ExecuteRunService) do |service|
            allow(service).to receive(:execute)
              .and_return(ServiceResponse.error(message: 'The event is invalid for this workflow'))
          end
        end

        it 'reports the error and lets the next answer through', :aggregate_failures do
          resume

          expect(response).to have_gitlab_http_status(:bad_request)
          expect(::Ai::DuoWorkflows::TurnClaim.new(session.id).obtain).to be(true)
        end
      end

      context 'when starting the turn raises' do
        before do
          allow_next_instance_of(::Ai::DuoWorkflows::ExecuteRunService) do |service|
            allow(service).to receive(:execute).and_raise(StandardError, 'Redis is down')
          end
        end

        it 'lets the next answer through', :aggregate_failures do
          resume

          expect(response).to have_gitlab_http_status(:internal_server_error)
          expect(::Ai::DuoWorkflows::TurnClaim.new(session.id).obtain).to be(true)
        end
      end
    end

    context 'with a catalog workflow' do
      let_it_be(:flow) { create(:ai_catalog_flow, :public, project: project) }
      let_it_be(:consumer) do
        create(:ai_catalog_item_consumer, item: flow, project: project, pinned_version_prefix: nil)
      end

      let(:input_required_workflow) do
        create(:duo_workflows_workflow, user: user, project: project, status: 6,
          ai_catalog_item: flow, ai_catalog_item_version: flow.latest_version)
      end

      it 'calls Flows::ExecuteService with resume_context' do
        expect(::Ai::Catalog::Flows::ExecuteService).to receive(:new).with(
          project: project,
          current_user: user,
          params: hash_including(
            resume_context: hash_including(
              existing_workflow: input_required_workflow,
              human_approval: true,
              human_message: 'looks good'
            )
          )
        ).and_return(
          instance_double(
            ::Ai::Catalog::Flows::ExecuteService,
            execute: ServiceResponse.success(payload: { workflow: input_required_workflow, workload_id: 123 })
          )
        )

        post api(path, user), params: params

        expect(response).to have_gitlab_http_status(:created)
        expect(json_response['id']).to eq(input_required_workflow.id)
      end

      context 'when the session runs a foundational flow' do
        let(:reads_inbox) { true }
        let(:status) { 9 }
        let(:params) { { human_approval: false, human_message: 'Where will this reply show up?' } }
        let(:input_required_workflow) do
          create(:duo_workflows_workflow, user: user, project: project, status: status,
            workflow_definition: 'developer/v1', ai_catalog_item: flow, ai_catalog_item_version: flow.latest_version,
            flow_metadata_json: ::Ai::DuoWorkflows::FlowMetadata.started(
              flow_config_id: 'developer', flow_config_schema_version: 'v1', flow_version: '^4.0.0',
              reads_inbox: reads_inbox
            ))
        end

        before do
          stub_application_setting(instance_level_ai_beta_features_enabled: true)
        end

        def resume_client_context
          client_context = :not_called
          expect(::Ai::Catalog::Flows::ExecuteService).to receive(:new) do |params:, **|
            client_context = params[:client_context]
            instance_double(
              ::Ai::Catalog::Flows::ExecuteService,
              execute: ServiceResponse.success(payload: { workflow: input_required_workflow, workload_id: 123 })
            )
          end

          post api(path, user), params: params
          client_context
        end

        context 'when it reads the inbox and the user writes to a resting session' do
          it 'tells the flow the reply comes from the session and replaces the situation of earlier turns' do
            expect(resume_client_context).to eq(
              'The user now writes to you directly in this session. Your final response appears in this session ' \
                'only and is not posted anywhere else. Earlier context in this conversation about where you were ' \
                'asked or where your answers go described earlier messages; it does not apply to this one.'
            )
          end
        end

        context 'when it reads the inbox and the user answers a paused turn with a message' do
          let(:status) { 6 }

          it 'sends none, because the turn still answers where it started' do
            expect(resume_client_context).to be_nil
          end
        end

        context 'when it reads the inbox and the user approves a tool' do
          let(:status) { 6 }
          let(:params) { { human_approval: true } }

          it 'sends none, because the paused turn still answers where it started' do
            expect(resume_client_context).to be_nil
          end
        end

        context 'when it reads one goal' do
          let(:reads_inbox) { false }

          it 'sends none' do
            expect(resume_client_context).to be_nil
          end
        end
      end

      context 'when the workflow has a service account' do
        let_it_be(:flow_service_account) { create(:user, :service_account) }

        let(:input_required_workflow) do
          create(:duo_workflows_workflow, user: user, project: project, status: 6,
            ai_catalog_item: flow, ai_catalog_item_version: flow.latest_version,
            service_account: flow_service_account, billing_subject: billing_subject)
        end

        before do
          allow(Gitlab::AiGateway).to receive(:public_headers).and_call_original
          allow_next_instance_of(::Ai::Catalog::Flows::ExecuteService) do |svc|
            allow(svc).to receive(:execute)
              .and_return(ServiceResponse.success(payload: { workflow: input_required_workflow, workload_id: 123 }))
          end
        end

        context 'when billed to the person' do
          let(:billing_subject) { :person }

          it 'bills the workflow user' do
            post api(path, user), params: params

            expect(Gitlab::AiGateway).to have_received(:public_headers).with(hash_including(subject: user))
          end
        end

        context 'when billed to the service account' do
          let(:billing_subject) { :service_account }

          it 'bills the service account' do
            post api(path, user), params: params

            expect(Gitlab::AiGateway).to have_received(:public_headers)
              .with(hash_including(subject: flow_service_account))
          end
        end
      end

      it_behaves_like 'an endpoint with the AI users per IP limit' do
        subject { post api(path, user), params: params }

        before do
          allow_next_instance_of(::Ai::Catalog::Flows::ExecuteService) do |service|
            allow(service).to receive(:execute).and_return(
              ServiceResponse.success(payload: { workflow: input_required_workflow, workload_id: 123 })
            )
          end
        end
      end

      %i[plan_approval_required tool_call_approval_required].each do |status|
        context "when the workflow is waiting in #{status}" do
          let(:input_required_workflow) do
            create(:duo_workflows_workflow, status, user: user, project: project,
              ai_catalog_item: flow, ai_catalog_item_version: flow.latest_version)
          end

          let(:params) { { human_approval: true } }

          it 'resumes the session' do
            allow_next_instance_of(::Ai::Catalog::Flows::ExecuteService) do |svc|
              allow(svc).to receive(:execute).and_return(
                ServiceResponse.success(payload: { workflow: input_required_workflow, workload_id: 123 })
              )
            end

            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:created)
          end
        end
      end

      it_behaves_like 'authorizing granular token permissions', :resume_duo_workflow do
        let(:boundary_object) { :user }
        let(:request) do
          post api(path, personal_access_token: pat), params: params
        end

        before do
          allow_next_instance_of(::Ai::Catalog::Flows::ExecuteService) do |svc|
            allow(svc).to receive(:execute).and_return(
              ServiceResponse.success(payload: { workflow: input_required_workflow, workload_id: 123 })
            )
          end
        end
      end

      # Backs the `send_duo_session_input` MCP tool, which calls this endpoint with an mcp-scoped token.
      it_behaves_like 'an endpoint with mcp route setting', :resume_duo_workflow,
        expected_params: [:workflow_id, :human_approval, :human_message], status: :created do
        subject { post api(path, user), params: params }

        before do
          # The shared example replays the request, so stub every instance rather than the next one.
          allow(::Ai::Catalog::Flows::ExecuteService).to receive(:new).and_return(
            instance_double(
              ::Ai::Catalog::Flows::ExecuteService,
              execute: ServiceResponse.success(payload: { workflow: input_required_workflow, workload_id: 123 })
            )
          )
        end
      end

      context 'when an approval of the flow question carries a message' do
        include Ai::Catalog::TestHelpers

        before do
          enable_ai_catalog
          allow(Ability).to receive(:allowed?).and_call_original
          allow(Ability).to receive(:allowed?).with(user, :execute_ai_catalog_item, anything).and_return(true)
        end

        it 'refuses it with a 400 before resuming the run', :aggregate_failures do
          expect(::Ai::DuoWorkflows::ResumeWorkflowService).not_to receive(:new)

          post api(path, user), params: { human_approval: true, human_message: 'looks good' }

          expect(response).to have_gitlab_http_status(:bad_request)
          expect(json_response['message']).to include('human_message cannot be sent with human_approval=true')
        end
      end

      context 'when workflow execution returns error' do
        before do
          allow_next_instance_of(::Ai::Catalog::Flows::ExecuteService) do |svc|
            allow(svc).to receive(:execute).and_return(
              ServiceResponse.error(message: 'Something went wrong', reason: :validation_error)
            )
          end
        end

        it 'returns 400' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:bad_request)
          expect(json_response['message']).to include('Something went wrong')
        end
      end
    end

    context 'with a message to a session resting between turns' do
      let_it_be(:flow) { create(:ai_catalog_flow, :public, project: project) }
      let_it_be(:consumer) do
        create(:ai_catalog_item_consumer, item: flow, project: project, pinned_version_prefix: nil)
      end

      let(:status) { :idle }
      let(:session) do
        create(:duo_workflows_workflow, status, user: user, project: project,
          ai_catalog_item: flow, ai_catalog_item_version: flow.latest_version)
      end

      let(:path) { "/ai/duo_workflows/workflows/#{session.id}/resume" }
      let(:params) { { human_approval: false, human_message: 'Also update the changelog' } }
      let(:execute_result) { ServiceResponse.success(payload: { workflow: session, workload_id: 123 }) }
      let(:execute_service) { instance_double(::Ai::Catalog::Flows::ExecuteService, execute: execute_result) }

      before do
        workload = create(:ci_workload, project: project, pipeline: create(:ci_pipeline, :success, project: project))
        session.workflows_workloads.create!(workload: workload, project: project)
        allow(::Ai::Catalog::Flows::ExecuteService).to receive(:new).and_return(execute_service)
      end

      context 'with a Duo Developer session and duo_developer_continuable_sessions off' do
        before do
          session.update!(workflow_definition: 'developer/v1')
          stub_feature_flags(duo_developer_continuable_sessions: false)
        end

        it 'returns a plain 403 and starts no turn', :aggregate_failures do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:forbidden)
          expect(json_response['message']).to eq('403 Forbidden')
          expect(::Ai::Catalog::Flows::ExecuteService).not_to have_received(:new)
        end

        context 'when the flag is on only for the user' do
          before do
            stub_feature_flags(duo_developer_continuable_sessions: user)
          end

          it 'returns a plain 403' do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:forbidden)
          end
        end

        context 'when the flag is on for the root namespace' do
          before do
            stub_feature_flags(duo_developer_continuable_sessions: project.root_ancestor)
            stub_application_setting(instance_level_ai_beta_features_enabled: true)
          end

          it 'starts the next turn' do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:created)
          end
        end
      end

      it 'starts the next turn with the message' do
        post api(path, user), params: params

        expect(response).to have_gitlab_http_status(:created)
        expect(::Ai::Catalog::Flows::ExecuteService).to have_received(:new).with(
          project: project, current_user: user,
          params: hash_including(resume_context: hash_including(
            existing_workflow: session, human_message: 'Also update the changelog'
          ))
        )
      end

      context 'when a turn already started' do
        # The shape the catalog path returns: Catalog::ExecuteWorkflowService wraps its message in a list.
        let(:execute_result) do
          ServiceResponse.error(message: [::Ai::DuoWorkflows::ExecuteRunService::TURN_IN_PROGRESS_ERROR],
            reason: :turn_in_progress)
        end

        it 'returns 409 with the reason as one sentence' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:conflict)
          expect(json_response['message']).to eq(::Ai::DuoWorkflows::ExecuteRunService::TURN_IN_PROGRESS_ERROR)
        end
      end

      context 'when the session was stopped before its reply was stored' do
        let(:execute_result) do
          ServiceResponse.error(message: [::Ai::DuoWorkflows::ExecuteRunService::SESSION_ENDED_ERROR],
            reason: :session_ended)
        end

        it 'returns 403 with the reason as one sentence' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:forbidden)
          expect(json_response['message'])
            .to eq("403 Forbidden - #{::Ai::DuoWorkflows::ExecuteRunService::SESSION_ENDED_ERROR}")
        end
      end

      context 'when the instance has reached its concurrent session limit' do
        let(:execute_result) do
          ServiceResponse.error(message: ['Limit reached.'], reason: :instance_concurrent_session_limit)
        end

        it 'returns 429 with the reason as one sentence' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:too_many_requests)
          expect(json_response['message']).to eq('Limit reached.')
        end
      end

      context 'with a decision and no message' do
        it 'returns 403 as before, since there is nothing to decide', :aggregate_failures do
          post api(path, user), params: { human_approval: true }

          expect(response).to have_gitlab_http_status(:forbidden)
          expect(::Ai::Catalog::Flows::ExecuteService).not_to have_received(:new)
        end
      end

      context 'when the session runs a turn' do
        let(:status) { :running }

        it 'returns 409 and starts no turn', :aggregate_failures do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:conflict)
          expect(::Ai::Catalog::Flows::ExecuteService).not_to have_received(:new)
        end
      end

      context 'when the session ended' do
        let(:status) { :failed }

        it 'returns 403 with the reason', :aggregate_failures do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:forbidden)
          expect(json_response['message']).to include('This session ended.')
        end
      end

      context 'when the policy refuses the message without a reason the user can act on' do
        before do
          stub_ability(user, session, send_duo_workflow_message: false)
        end

        it 'returns a plain 403 and starts no turn', :aggregate_failures do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:forbidden)
          expect(json_response['message']).to eq('403 Forbidden')
          expect(::Ai::Catalog::Flows::ExecuteService).not_to have_received(:new)
        end
      end

      context 'when a local client holds the session' do
        before do
          session.update!(execution_mode: :client)
        end

        it 'returns 403 and says to continue it there' do
          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:forbidden)
          expect(json_response['message']).to include('Continue it there.')
        end

        context 'when it runs a turn' do
          let(:status) { :running }

          it 'says to continue it there rather than that it is busy' do
            post api(path, user), params: params

            expect(response).to have_gitlab_http_status(:forbidden)
            expect(json_response['message']).to include('Continue it there.')
          end
        end
      end
    end

    context 'with a project-level catalog consumer with a parent group consumer' do
      let_it_be(:flow) { create(:ai_catalog_flow, :public, project: project) }
      let_it_be(:group_service_account) do
        create(:user, :service_account, composite_identity_enforced: true, provisioned_by_group: group)
      end

      let_it_be(:group_consumer) do
        create(:ai_catalog_item_consumer, item: flow, group: group, service_account: group_service_account)
      end

      let_it_be(:project_consumer) do
        create(:ai_catalog_item_consumer, item: flow, project: project, parent_item_consumer: group_consumer)
      end

      let(:input_required_workflow) do
        create(:duo_workflows_workflow, user: user, project: project, status: 6,
          ai_catalog_item: flow, ai_catalog_item_version: flow.latest_version)
      end

      before do
        allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
        project.project_setting.update!(duo_features_enabled: true)
      end

      # The resume runs as the session's service account, so only the consumer lookup matters here.
      it 'resumes through the project consumer of the parent group' do
        expect(::Ai::Catalog::Flows::ExecuteService).to receive(:new).with(
          project: project,
          current_user: user,
          params: hash_including(item_consumer: project_consumer)
        ).and_return(
          instance_double(
            ::Ai::Catalog::Flows::ExecuteService,
            execute: ServiceResponse.success(payload: { workflow: input_required_workflow, workload_id: 456 })
          )
        )

        post api(path, user), params: params

        expect(response).to have_gitlab_http_status(:created)
      end
    end

    context 'when the flow is inherited from the top-level group' do
      let_it_be(:flow) { create(:ai_catalog_flow, :public, project: project) }
      let_it_be(:group_service_account) do
        create(:user, :service_account, composite_identity_enforced: true, provisioned_by_group: group)
      end

      let_it_be(:inheritance_consumer) do
        create(:ai_catalog_item_consumer, :inheritance,
          item: flow, group: group, service_account: group_service_account)
      end

      let(:input_required_workflow) do
        create(:duo_workflows_workflow, user: user, project: project, status: 6,
          ai_catalog_item: flow, ai_catalog_item_version: flow.latest_version)
      end

      before do
        allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
        project.project_setting.update!(duo_features_enabled: true)
      end

      context 'when the ai_catalog_group_inherited_consumers feature flag is disabled' do
        before do
          stub_feature_flags(ai_catalog_group_inherited_consumers: false)
        end

        it 'returns 404 with consumer not found message' do
          expect(::Ai::Catalog::Flows::ExecuteService).not_to receive(:new)

          post api(path, user), params: params

          expect(response).to have_gitlab_http_status(:not_found)
          expect(json_response['message']).to include('AI Catalog consumer not found for this workflow')
        end
      end

      # The resume runs as the session's service account, so only the consumer lookup matters here.
      it 'resumes through the inherited group consumer' do
        expect(::Ai::Catalog::Flows::ExecuteService).to receive(:new).with(
          project: project,
          current_user: user,
          params: hash_including(item_consumer: inheritance_consumer)
        ).and_return(
          instance_double(
            ::Ai::Catalog::Flows::ExecuteService,
            execute: ServiceResponse.success(payload: { workflow: input_required_workflow, workload_id: 457 })
          )
        )

        post api(path, user), params: params

        expect(response).to have_gitlab_http_status(:created)
      end
    end

    context 'when catalog item exists but consumer is not found' do
      let_it_be(:flow) { create(:ai_catalog_flow, :public, project: project) }

      let(:input_required_workflow) do
        create(:duo_workflows_workflow, user: user, project: project, status: 6,
          ai_catalog_item: flow, ai_catalog_item_version: flow.latest_version)
      end

      it 'returns 404 with consumer not found message' do
        post api(path, user), params: params

        expect(response).to have_gitlab_http_status(:not_found)
        expect(json_response['message']).to include('AI Catalog consumer not found for this workflow')
      end
    end
  end

  describe 'POST /ai/duo_workflows/workflows/:workflow_id/restart' do
    let(:failed_workflow) { create(:duo_workflows_workflow, :failed, user: user, project: project) }
    let(:path) { "/ai/duo_workflows/workflows/#{failed_workflow.id}/restart" }

    before do
      project.project_setting.update!(duo_remote_flows_enabled: true)
      allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
    end

    context 'when workflow is not found' do
      let(:path) { "/ai/duo_workflows/workflows/#{non_existing_record_id}/restart" }

      it 'returns 404 without counting the request', :aggregate_failures do
        post api(path, user)

        expect(response).to have_gitlab_http_status(:not_found)
        expect(Gitlab::ApplicationRateLimiter).not_to have_received(:throttled_request?)
          .with(anything, anything, :duo_workflow_session_resume, anything)
      end
    end

    it_behaves_like 'a per-user Duo session rate limit', :duo_workflow_session_resume do
      let(:rate_limited_request) { post api(path, user) }
      let(:rate_limited_side_effect) { -> { Ai::DuoWorkflows::Workflow.count } }

      before do
        failed_workflow
      end
    end

    context 'when workflow is neither failed nor stopped' do
      let(:running_workflow) { create(:duo_workflows_workflow, :running, user: user, project: project) }
      let(:path) { "/ai/duo_workflows/workflows/#{running_workflow.id}/restart" }

      it 'returns 403' do
        post api(path, user)

        expect(response).to have_gitlab_http_status(:forbidden)
      end
    end

    context 'when no catalog item is found for the workflow' do
      it 'returns 404 without starting a new session', :aggregate_failures do
        failed_workflow

        expect { post api(path, user) }.not_to change { Ai::DuoWorkflows::Workflow.count }

        expect(response).to have_gitlab_http_status(:not_found)
        expect(json_response['message']).to include('AI Catalog item not found for this workflow')
        expect(failed_workflow.reload).to be_failed
      end
    end

    context 'with a catalog workflow inherited from the top-level group' do
      let_it_be(:flow) { create(:ai_catalog_flow, :public, project: project) }
      let_it_be(:inheritance_consumer) do
        create(:ai_catalog_item_consumer, :inheritance, item: flow, group: group, pinned_version_prefix: nil)
      end

      let(:failed_workflow) do
        create(:duo_workflows_workflow, :failed, user: user, project: project,
          ai_catalog_item: flow, ai_catalog_item_version: flow.latest_version)
      end

      let(:new_workflow) do
        create(:duo_workflows_workflow, :running, user: user, project: project,
          ai_catalog_item: flow, ai_catalog_item_version: flow.latest_version)
      end

      let(:execute_result) { ServiceResponse.success(payload: { workflow: new_workflow, workload_id: 123 }) }

      before do
        create(:duo_workflows_checkpoint, workflow: failed_workflow, project: project)
      end

      it 'starts a new session using the inheritance consumer' do
        expect(::Ai::Catalog::Flows::ExecuteService).to receive(:new).with(
          project: project,
          current_user: user,
          params: hash_including(
            item_consumer: inheritance_consumer,
            service_account: inheritance_consumer.service_account
          )
        ).and_return(instance_double(::Ai::Catalog::Flows::ExecuteService, execute: execute_result))

        post api(path, user)

        expect(response).to have_gitlab_http_status(:created)
      end

      context 'when the ai_catalog_group_inherited_consumers feature flag is disabled' do
        before do
          stub_feature_flags(ai_catalog_group_inherited_consumers: false)
        end

        it 'returns 404 with consumer not found message' do
          expect(::Ai::Catalog::Flows::ExecuteService).not_to receive(:new)

          post api(path, user)

          expect(response).to have_gitlab_http_status(:not_found)
          expect(json_response['message']).to include('AI Catalog consumer not found for this workflow')
        end
      end
    end

    context 'with a SAST vulnerability resolution workflow', :clean_gitlab_redis_shared_state do
      let_it_be(:flow) do
        create(:ai_catalog_flow, :public, project: project,
          foundational_flow_reference: 'resolve_sast_vulnerability/v1')
      end

      let_it_be(:consumer) do
        create(:ai_catalog_item_consumer, item: flow, project: project, pinned_version_prefix: nil)
      end

      let_it_be(:vulnerability) do
        create(:vulnerability, project: project).tap do |vulnerability|
          vulnerability.vulnerability_finding.update!(vulnerability: vulnerability)
        end
      end

      let(:failed_workflow) do
        create(:duo_workflows_workflow, :failed, user: user, project: project, goal: vulnerability.id.to_s,
          workflow_definition: 'resolve_sast_vulnerability/v1',
          ai_catalog_item: flow, ai_catalog_item_version: flow.latest_version)
      end

      let(:new_workflow) do
        create(:duo_workflows_workflow, :running, user: user, project: project, goal: vulnerability.id.to_s,
          workflow_definition: 'resolve_sast_vulnerability/v1',
          ai_catalog_item: flow, ai_catalog_item_version: flow.latest_version)
      end

      before do
        stub_licensed_features(security_dashboard: true)

        allow_next_instance_of(::Ai::Catalog::Flows::ExecuteService) do |service|
          allow(service).to receive(:execute)
            .and_return(ServiceResponse.success(payload: { workflow: new_workflow, workload_id: 123 }))
        end
      end

      it 'links the new session to the vulnerability', :aggregate_failures do
        expect { post api(path, user) }.to change { ::Vulnerabilities::TriggeredWorkflow.count }.by(1)

        expect(response).to have_gitlab_http_status(:created)
        expect(::Vulnerabilities::TriggeredWorkflow.order(:id).last).to have_attributes(
          workflow_id: new_workflow.id,
          vulnerability_occurrence_id: vulnerability.vulnerability_finding.id
        )
      end

      context 'when a resolution session is running' do
        before do
          create(:vulnerability_triggered_workflow, :resolve_sast_vulnerability,
            vulnerability_occurrence: vulnerability.vulnerability_finding,
            workflow: create(:duo_workflows_workflow, :running, user: user, project: project))
        end

        it 'refuses the restart without starting a session', :aggregate_failures do
          expect(::Ai::Catalog::Flows::ExecuteService).not_to receive(:new)

          post api(path, user)

          expect(response).to have_gitlab_http_status(:conflict)
          expect(json_response['reason']).to eq('resolution_in_progress')
        end
      end

      context 'when the branch the vulnerability was detected on was deleted' do
        before do
          allow_next_found_instance_of(Vulnerability) do |found|
            allow(found).to receive(:tracked_branch_deleted?).and_return(true)
          end
        end

        it 'returns 422 with reason branch_deleted without starting a session', :aggregate_failures do
          failed_workflow
          expect(::Ai::Catalog::Flows::ExecuteService).not_to receive(:new)

          expect { post api(path, user) }.not_to change { Ai::DuoWorkflows::Workflow.count }

          expect(response).to have_gitlab_http_status(:unprocessable_entity)
          expect(json_response['reason']).to eq('branch_deleted')
        end
      end

      context 'when prevent_duplicate_sast_vulnerability_resolutions is disabled' do
        before do
          stub_feature_flags(prevent_duplicate_sast_vulnerability_resolutions: false)
        end

        it 'restarts without linking the new session', :aggregate_failures do
          expect { post api(path, user) }.not_to change { ::Vulnerabilities::TriggeredWorkflow.count }

          expect(response).to have_gitlab_http_status(:created)
        end

        context 'when the branch the vulnerability was detected on was deleted' do
          before do
            allow_next_found_instance_of(Vulnerability) do |found|
              allow(found).to receive(:tracked_branch_deleted?).and_return(true)
            end
          end

          it 'returns 422 with reason branch_deleted without starting a session', :aggregate_failures do
            failed_workflow
            expect(::Ai::Catalog::Flows::ExecuteService).not_to receive(:new)

            expect { post api(path, user) }.not_to change { Ai::DuoWorkflows::Workflow.count }

            expect(response).to have_gitlab_http_status(:unprocessable_entity)
            expect(json_response['reason']).to eq('branch_deleted')
          end
        end
      end

      context 'when the restart fails' do
        before do
          allow_next_instance_of(::Ai::Catalog::Flows::ExecuteService) do |service|
            allow(service).to receive(:execute)
              .and_return(ServiceResponse.error(message: 'Flow failed', reason: :unprocessable_entity))
          end
        end

        it 'does not link a session to the vulnerability', :aggregate_failures do
          expect { post api(path, user) }.not_to change { ::Vulnerabilities::TriggeredWorkflow.count }

          expect(response).to have_gitlab_http_status(:bad_request)
        end
      end
    end

    context 'with a SAST false positive detection workflow' do
      let(:workflow_definition) { ::Vulnerabilities::TriggerFalsePositiveDetectionWorkflowWorker::WORKFLOW_DEFINITION }

      let_it_be(:flow) do
        create(:ai_catalog_flow, :public, project: project, foundational_flow_reference: 'sast_fp_detection/v1')
      end

      let_it_be(:consumer) do
        create(:ai_catalog_item_consumer, item: flow, project: project, pinned_version_prefix: nil)
      end

      let_it_be(:vulnerability) do
        create(:vulnerability, project: project).tap do |vulnerability|
          vulnerability.vulnerability_finding.update!(vulnerability: vulnerability)
        end
      end

      let(:failed_workflow) do
        create(:duo_workflows_workflow, :failed, user: user, project: project, goal: vulnerability.id.to_s,
          workflow_definition: workflow_definition, ai_catalog_item: flow, ai_catalog_item_version: flow.latest_version)
      end

      let(:new_workflow) do
        create(:duo_workflows_workflow, :running, user: user, project: project, goal: vulnerability.id.to_s,
          workflow_definition: workflow_definition, ai_catalog_item: flow, ai_catalog_item_version: flow.latest_version)
      end

      before do
        stub_licensed_features(security_dashboard: true)

        allow_next_instance_of(::Ai::Catalog::Flows::ExecuteService) do |service|
          allow(service).to receive(:execute)
            .and_return(ServiceResponse.success(payload: { workflow: new_workflow, workload_id: 123 }))
        end
      end

      it 'links the new session to the vulnerability', :aggregate_failures do
        expect { post api(path, user) }.to change { ::Vulnerabilities::TriggeredWorkflow.count }.by(1)

        expect(response).to have_gitlab_http_status(:created)
        expect(::Vulnerabilities::TriggeredWorkflow.order(:id).last).to have_attributes(
          workflow_id: new_workflow.id,
          vulnerability_occurrence_id: vulnerability.vulnerability_finding.id
        )
      end

      context 'when sast_fp_detection_one_session_per_vulnerability is disabled' do
        before do
          stub_feature_flags(sast_fp_detection_one_session_per_vulnerability: false)
        end

        it 'restarts without linking the new session', :aggregate_failures do
          expect { post api(path, user) }.not_to change { ::Vulnerabilities::TriggeredWorkflow.count }

          expect(response).to have_gitlab_http_status(:created)
        end
      end
    end

    context 'with a catalog workflow' do
      let_it_be(:flow) { create(:ai_catalog_flow, :public, project: project) }
      let_it_be(:consumer) do
        create(:ai_catalog_item_consumer, item: flow, project: project, pinned_version_prefix: nil)
      end

      let_it_be(:issue) { create(:issue, project: project) }

      let(:failed_workflow) do
        create(:duo_workflows_workflow, :failed, user: user, project: project, goal: 'Fix the bug', issue: issue,
          summary: 'It broke', ai_catalog_item: flow, ai_catalog_item_version: flow.latest_version)
      end

      let(:new_workflow) do
        create(:duo_workflows_workflow, :running, user: user, project: project, goal: 'Fix the bug', issue: issue,
          ai_catalog_item: flow, ai_catalog_item_version: flow.latest_version)
      end

      let(:execute_result) { ServiceResponse.success(payload: { workflow: new_workflow, workload_id: 123 }) }

      before do
        create(:duo_workflows_checkpoint, workflow: failed_workflow, project: project)

        allow_next_instance_of(::Ai::Catalog::Flows::ExecuteService) do |svc|
          allow(svc).to receive(:execute).and_return(execute_result)
        end
      end

      it 'starts a new session with the same flow, goal and noteable', :aggregate_failures do
        expect(::Ai::Catalog::Flows::ExecuteService).to receive(:new).with(
          project: project,
          current_user: user,
          params: hash_including(
            item_consumer: consumer,
            user_prompt: 'Fix the bug',
            issue_id: issue.iid,
            event_type: 'api_execution'
          )
        ).and_return(instance_double(::Ai::Catalog::Flows::ExecuteService, execute: execute_result))

        post api(path, user)

        expect(response).to have_gitlab_http_status(:created)
        expect(json_response['id']).to eq(new_workflow.id)
        expect(json_response['status']).to eq('running')
        expect(json_response['workload']['id']).to eq(123)
      end

      context 'when the workflow has a service account' do
        let_it_be(:flow_service_account) { create(:user, :service_account) }

        let(:failed_workflow) do
          create(:duo_workflows_workflow, :failed, user: user, project: project, goal: 'Fix the bug', issue: issue,
            ai_catalog_item: flow, ai_catalog_item_version: flow.latest_version,
            service_account: flow_service_account, billing_subject: billing_subject)
        end

        before do
          allow(Gitlab::AiGateway).to receive(:public_headers).and_call_original
        end

        context 'when billed to the person' do
          let(:billing_subject) { :person }

          it 'bills the workflow user' do
            post api(path, user)

            expect(Gitlab::AiGateway).to have_received(:public_headers).with(hash_including(subject: user))
          end
        end

        context 'when billed to the service account' do
          let(:billing_subject) { :service_account }

          it 'bills the service account' do
            post api(path, user)

            expect(Gitlab::AiGateway).to have_received(:public_headers)
              .with(hash_including(subject: flow_service_account))
          end
        end
      end

      it_behaves_like 'an endpoint with the AI users per IP limit' do
        subject { post api(path, user) }
      end

      it 'leaves the original workflow untouched', :aggregate_failures do
        post api(path, user)

        failed_workflow.reload
        expect(failed_workflow).to be_failed
        expect(failed_workflow.summary).to eq('It broke')
        expect(failed_workflow.checkpoints.count).to eq(1)
      end

      it 'links the new session back to the restarted workflow' do
        expect { post api(path, user) }.to change { Ai::DuoWorkflows::WorkflowWorkflow.count }.by(1)

        expect(response).to have_gitlab_http_status(:created)
        link = Ai::DuoWorkflows::WorkflowWorkflow.last
        expect(link).to have_attributes(
          workflow: new_workflow,
          linked_workflow: failed_workflow,
          project_id: project.id,
          link_type: 'source'
        )
      end

      it_behaves_like 'authorizing granular token permissions', :restart_duo_workflow do
        let(:boundary_object) { :user }
        let(:request) do
          post api(path, personal_access_token: pat)
        end
      end

      context 'when identity verification is required' do
        include_context 'when identity verification blocks the user'

        it 'returns 403 without starting a new session', :aggregate_failures do
          expect(::Ai::Catalog::Flows::ExecuteService).not_to receive(:new)

          expect { post api(path, user) }.not_to change { Ai::DuoWorkflows::Workflow.count }

          expect(response).to have_gitlab_http_status(:forbidden)
          expect(json_response['message']).to include('Identity verification is required')
        end
      end

      context 'when the restart service denies the request' do
        before do
          allow_next_instance_of(::Ai::DuoWorkflows::RestartWorkflowService) do |svc|
            allow(svc).to receive(:execute).and_return(
              ServiceResponse.error(message: 'Can not restart workflow', reason: :forbidden)
            )
          end
        end

        it 'returns 403' do
          post api(path, user)

          expect(response).to have_gitlab_http_status(:forbidden)
        end
      end

      context 'when the flow is refused because a concurrent session limit is reached' do
        let(:execute_result) do
          ServiceResponse.error(
            message: ['Session limit reached'],
            http_status: :too_many_requests # rubocop:disable Gitlab/ServiceResponse -- Preserve the actual behavior of the service response.
          )
        end

        it 'returns 429 rather than a generic bad request', :aggregate_failures do
          post api(path, user)

          expect(response).to have_gitlab_http_status(:too_many_requests)
          expect(json_response['message']).to eq('Session limit reached')
        end
      end

      context 'when the flow rejects the goal' do
        before do
          allow_next_instance_of(::Ai::DuoWorkflows::RestartWorkflowService) do |svc|
            allow(svc).to receive(:execute).and_return(
              ServiceResponse.error(message: 'The merge request is not open', reason: :invalid_goal)
            )
          end
        end

        it 'returns 400 with the goal message' do
          post api(path, user)

          expect(response).to have_gitlab_http_status(:bad_request)
          expect(json_response['message']).to eq('400 Bad request - The merge request is not open')
        end

        context 'when the user cannot read merge requests' do
          before do
            project.project_feature.update!(merge_requests_access_level: ProjectFeature::DISABLED)
          end

          it 'returns 400 with a constant message' do
            post api(path, user)

            expect(response).to have_gitlab_http_status(:bad_request)
            expect(json_response['message']).to eq('400 Bad request - Invalid goal')
          end
        end
      end

      context 'when a restart of the same workflow is already in progress' do
        before do
          allow_next_instance_of(Gitlab::ExclusiveLease) do |lease|
            allow(lease).to receive(:try_obtain).and_return(nil)
          end
        end

        it 'returns 409' do
          post api(path, user)

          expect(response).to have_gitlab_http_status(:conflict)
        end
      end

      context 'when a session of the flow is already live for the resource' do
        before do
          allow_next_instance_of(::Ai::DuoWorkflows::RestartWorkflowService) do |svc|
            allow(svc).to receive(:execute).and_return(
              ServiceResponse.error(
                message: ['A session of this flow is already running for this resource.'],
                reason: :session_in_flight
              )
            )
          end
        end

        it 'returns 409 with the session_in_flight reason', :aggregate_failures do
          post api(path, user)

          expect(response).to have_gitlab_http_status(:conflict)
          expect(json_response['reason']).to eq('session_in_flight')
          expect(json_response['message']).to eq('A session of this flow is already running for this resource.')
        end
      end

      context 'when starting the new session returns an error' do
        let(:execute_result) { ServiceResponse.error(message: 'Something went wrong', reason: :validation_error) }

        it 'returns 400 and leaves the original workflow untouched', :aggregate_failures do
          post api(path, user)

          expect(response).to have_gitlab_http_status(:bad_request)
          expect(json_response['message']).to include('Something went wrong')
          expect(failed_workflow.reload).to be_failed
        end
      end

      context 'when the new SAST false positive detection session fails to start' do
        let(:new_workflow) do
          create(:duo_workflows_workflow, :created, project: project, user: user,
            workflow_definition: ::Vulnerabilities::TriggerFalsePositiveDetectionWorkflowWorker::WORKFLOW_DEFINITION)
        end

        let(:execute_result) do
          ServiceResponse.error(message: 'Error in creating workload', payload: { workflow: new_workflow })
        end

        it 'drops the new session so the next start is not refused' do
          post api(path, user)

          expect(response).to have_gitlab_http_status(:bad_request)
          expect(new_workflow.reload).to have_attributes(status_name: :failed, drop_reason: 'start_failed')
        end

        context 'when sast_fp_detection_one_session_per_vulnerability is disabled' do
          before do
            stub_feature_flags(sast_fp_detection_one_session_per_vulnerability: false)
          end

          it 'leaves the new session created' do
            post api(path, user)

            expect(response).to have_gitlab_http_status(:bad_request)
            expect(new_workflow.reload.status_name).to eq(:created)
          end
        end
      end
    end
  end
end

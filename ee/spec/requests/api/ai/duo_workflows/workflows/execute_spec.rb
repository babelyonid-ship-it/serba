# frozen_string_literal: true

require 'spec_helper'
require 'gitlab/duo_workflow_service'

RSpec.describe API::Ai::DuoWorkflows::Workflows, :with_current_organization, feature_category: :runner_execution do # rubocop:disable RSpec/SpecFilePathFormat -- split from workflows_spec.rb by endpoint
  include_context 'with Duo Workflows API setup'

  describe 'POST /ai/duo_workflows/workflows/:workflow_id/execute' do
    let_it_be(:executed_workflow) { create(:duo_workflows_workflow, user: user, project: project) }

    let(:workflow_id) { executed_workflow.id }
    let(:path) { "/ai/duo_workflows/workflows/#{workflow_id}/execute" }
    let(:request_params) { {} }

    include_context 'workhorse headers'
    include_context 'with user governing namespace' do
      let(:governing_namespace) { group }
    end

    subject(:execute_request) { post api(path, user), headers: workhorse_headers, params: request_params }

    before do
      allow_next_instance_of(::Ai::DuoWorkflows::CreateOauthAccessTokenService) do |service|
        allow(service).to receive(:execute).and_return(
          ServiceResponse.success(payload: {
            oauth_access_token: instance_double(Doorkeeper::AccessToken, plaintext_token: 'oauth_token')
          })
        )
      end

      allow(Gitlab::DuoWorkflow::Client).to receive_messages(
        self_hosted_url: nil,
        default_service_url: 'cloud.gitlab.com:50052',
        secure?: true
      )

      allow(Gitlab.config.duo_workflow).to receive(:service_url).and_return(duo_workflow_service_url)

      allow(::CloudConnector::Tokens).to receive(:get).and_return('token')
    end

    context 'for the mailbox capability', :aggregate_failures do
      it 'is declared for a session with a mailbox message' do
        create(:duo_workflows_event, :mailbox_message, workflow: executed_workflow, project: project)

        execute_request

        expect(response).to have_gitlab_http_status(:ok)
        expect(json_response['DuoWorkflow']['ServerCapabilities']).to include('mailbox')
      end

      it 'is not declared for a session without one' do
        execute_request

        expect(response).to have_gitlab_http_status(:ok)
        expect(json_response['DuoWorkflow']['ServerCapabilities']).not_to include('mailbox')
      end
    end

    describe 'web_search server capability' do
      let_it_be_with_reload(:executed_workflow) do
        create(:duo_workflows_workflow, user: user, project: project, web_search_enabled: true)
      end

      let(:server_capabilities) { json_response['DuoWorkflow']['ServerCapabilities'] }

      before do
        allow(::Ai::DuoWorkflow).to receive(:web_search_allowed?).with(project).and_return(true)
      end

      it 'grants web_search when the session opted in and the group allows it', :aggregate_failures do
        execute_request

        expect(response).to have_gitlab_http_status(:ok)
        expect(server_capabilities).to include('web_search')
      end

      context 'when the session did not opt in to web search' do
        before do
          executed_workflow.update!(web_search_enabled: false)
        end

        it 'does not grant web_search' do
          execute_request

          expect(server_capabilities).not_to include('web_search')
        end
      end

      context 'when the group or instance does not allow web search' do
        before do
          allow(::Ai::DuoWorkflow).to receive(:web_search_allowed?).with(project).and_return(false)
        end

        it 'does not grant web_search' do
          execute_request

          expect(server_capabilities).not_to include('web_search')
        end
      end
    end

    context 'when the caller owns the workflow' do
      it 'returns the connection details Workhorse needs', :aggregate_failures do
        execute_request

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.media_type).to eq(Gitlab::Workhorse::INTERNAL_API_CONTENT_TYPE)

        config = json_response['DuoWorkflow']
        expect(config['Service']['URI']).to eq(duo_workflow_service_url)
        expect(config['Service']['Secure']).to be(true)
        expect(config['GitlabToken']).to eq('oauth_token')
        expect(config['Service']['Headers']).not_to have_key('x-gitlab-oauth-token')
        expect(config['Service']['Headers']).to include(
          'authorization' => 'Bearer token',
          'x-gitlab-unidirectional-streaming' => 'enabled'
        )
        expect(config['LockConcurrentFlow']).to be(true)
      end

      context 'when the session is client-executed' do
        let_it_be(:executed_workflow) do
          create(:duo_workflows_workflow, user: user, project: project, environment: :ide, execution_mode: :client)
        end

        it 'refuses to run it server-side', :aggregate_failures do
          execute_request

          expect(response).to have_gitlab_http_status(:forbidden)
          expect(json_response['message']).to eq('403 Forbidden - Client-executed sessions cannot run server-side')
        end
      end

      context 'when the session is background' do
        let_it_be(:executed_workflow) do
          create(:duo_workflows_workflow, user: user, project: project, environment: :web, execution_mode: :background)
        end

        it 'runs it' do
          execute_request

          expect(response).to have_gitlab_http_status(:ok)
        end
      end

      context 'with the duo_workflow_target_tool_governance feature flag' do
        let(:pushed_flags) { json_response['DuoWorkflow']['Service']['Headers']['x-gitlab-enabled-feature-flags'].to_s }

        it 'is pushed when enabled for the top-level group of the session' do
          stub_feature_flags(duo_workflow_target_tool_governance: executed_workflow.resource_parent.root_ancestor)

          execute_request

          expect(pushed_flags).to include('duo_workflow_target_tool_governance')
        end

        it 'is not pushed when enabled only for another top-level group' do
          stub_feature_flags(duo_workflow_target_tool_governance: create(:group))

          execute_request

          expect(pushed_flags).not_to include('duo_workflow_target_tool_governance')
        end
      end

      context 'with internal AI usage pilot membership', :saas_gitlab_com_subscriptions do
        before do
          stub_feature_flags(internal_ai_usage: group)
        end

        it 'propagates internal_ai_usage in the execution headers', :aggregate_failures do
          execute_request

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response.dig('DuoWorkflow', 'Service', 'Headers', 'x-gitlab-enabled-feature-flags').split(','))
            .to include('internal_ai_usage')
        end
      end

      # Workhorse authorizes nothing itself, so the ID it starts the flow with has
      # to come from here rather than from the caller's request body.
      it 'pins the workflow ID for Workhorse' do
        execute_request

        expect(json_response['DuoWorkflow']['WorkflowID']).to eq(executed_workflow.id.to_s)
      end

      it 'does not run the flow detached' do
        execute_request

        expect(json_response['DuoWorkflow']).not_to have_key('Detached')
      end

      context 'when the caller selected an effort level' do
        let(:request_params) { { user_selected_effort: 'high' } }

        it 'passes the level to the model metadata service' do
          expect(::Ai::DuoWorkflows::DuoAgentPlatformModelMetadataService).to receive(:new)
            .with(hash_including(user_selected_effort: 'high'))
            .and_call_original

          execute_request

          expect(response).to have_gitlab_http_status(:ok)
        end
      end

      context 'when the selected effort level is not a provider level name' do
        where(:effort) { ['High!', ''] }

        with_them do
          let(:request_params) { { user_selected_effort: effort } }

          it 'runs the request without the level' do
            expect(::Ai::DuoWorkflows::DuoAgentPlatformModelMetadataService).to receive(:new)
              .with(hash_including(user_selected_effort: nil))
              .and_call_original

            execute_request

            expect(response).to have_gitlab_http_status(:ok)
          end
        end
      end

      context 'when the caller asks for a detached run' do
        let(:request_params) { { detached: true } }

        it 'tells Workhorse to run the flow detached' do
          execute_request

          expect(json_response['DuoWorkflow']['Detached']).to be(true)
        end

        context 'when duo_workflow_detached_server_side_execution is disabled' do
          before do
            stub_feature_flags(duo_workflow_detached_server_side_execution: false)
          end

          it 'does not run the flow detached' do
            execute_request

            expect(json_response['DuoWorkflow']).not_to have_key('Detached')
          end
        end
      end

      # This endpoint reaches the same flag push as :ws, through the shared
      # duo_workflow_connection_config, and it is the path Workhorse actually calls.
      # Covered here so decoupling the two call sites cannot silently drop the flag.
      describe 'pushing duo_developer_model_routing' do
        let(:feature_setting_name) { 'duo_developer' }

        subject(:pushed_flags) do
          post api(path, user),
            headers: workhorse_headers.merge(
              'X-Gitlab-Agent-Platform-Feature-Setting-Name' => feature_setting_name
            ),
            params: request_params

          expect(response).to have_gitlab_http_status(:ok)

          json_response.dig('DuoWorkflow', 'Service', 'Headers', 'x-gitlab-enabled-feature-flags').to_s.split(',')
        end

        before do
          stub_feature_flags(duo_developer_model_routing: user)
          stub_application_setting(instance_level_ai_beta_features_enabled: true, auto_model_routing_enabled: true)
        end

        it 'pushes the flag for the duo_developer flow' do
          expect(pushed_flags).to include('duo_developer_model_routing')
        end

        context 'when the session is for another flow' do
          let(:feature_setting_name) { 'duo_agent_platform' }

          it 'does not push the flag' do
            expect(pushed_flags).not_to include('duo_developer_model_routing')
          end
        end
      end

      context 'when picking the identity of the token' do
        using RSpec::Parameterized::TableSyntax

        let_it_be(:flow_service_account) do
          create(:user, :service_account, composite_identity_enforced: true, developer_of: project)
        end

        where(:header, :with_service_account, :namespace_level, :last_runtime, :flows_allowed, :token) do
          nil           | true  | false | :workhorse | true  | :composite
          'code_review' | true  | false | :workhorse | true  | :composite
          'code_review' | true  | false | :ci        | true  | :refused
          'code_review' | true  | false | :workhorse | false | :refused
          'code_review' | false | false | :workhorse | true  | :user
          'code_review' | true  | true  | :workhorse | true  | :refused
        end

        with_them do
          let(:executed_workflow) do
            create(:duo_workflows_workflow, user: user, trigger_source: :system,
              **(namespace_level ? { namespace: group } : { project: project }),
              service_account: (flow_service_account if with_service_account))
          end

          before do
            project.project_setting.update!(duo_remote_flows_enabled: flows_allowed)
            allow_next_found_instance_of(::Ai::DuoWorkflows::Workflow) do |workflow|
              allow(workflow).to receive(:last_runtime).and_return(last_runtime)
            end
          end

          it 'mints the composite identity token for a Workhorse run that acts as the service account, ' \
            'and refuses one that cannot' do
            expect(::Ai::ServiceAccountMemberAddService).not_to receive(:new)

            if token == :composite
              allow(::Ai::DuoWorkflows::WorkflowContextGenerationService).to receive(:new).and_call_original
              expect(::Ai::DuoWorkflows::WorkflowContextGenerationService).to receive(:new)
                .with(hash_including(service_account: flow_service_account, trigger_source: 'system')).and_call_original
              expect_next_instance_of(
                ::Ai::DuoWorkflows::CreateCompositeOauthAccessTokenService,
                hash_including(service_account: flow_service_account, container: project)
              ) do |service|
                expect(service).to receive(:execute).and_return(
                  ServiceResponse.success(
                    payload: { oauth_access_token: instance_double(Doorkeeper::AccessToken, plaintext_token: 'composite') }
                  )
                )
              end
            else
              expect(::Ai::DuoWorkflows::CreateCompositeOauthAccessTokenService).not_to receive(:new)
            end

            post api(path, user),
              headers: workhorse_headers.merge({ described_class::FEATURE_SETTING_NAME_HEADER => header }.compact)

            if token == :refused
              expect(response).to have_gitlab_http_status(:forbidden)
            else
              expected_token = token == :composite ? 'composite' : 'oauth_token'
              expect(json_response.dig('DuoWorkflow', 'GitlabToken')).to eq(expected_token)
            end
          end
        end
      end

      context 'when the service account can no longer act in the project' do
        let(:service_account) { create(:user, :service_account, composite_identity_enforced: true) }
        let(:executed_workflow) do
          create(:duo_workflows_workflow, user: user, trigger_source: :system, project: project,
            service_account: service_account)
        end

        before do
          project.project_setting.update!(duo_remote_flows_enabled: true)
          allow_next_found_instance_of(::Ai::DuoWorkflows::Workflow) do |workflow|
            allow(workflow).to receive(:last_runtime).and_return(:workhorse)
          end
        end

        it 'refuses a blocked service account', :aggregate_failures do
          project.add_developer(service_account)
          service_account.block!

          expect(::Ai::DuoWorkflows::CreateCompositeOauthAccessTokenService).not_to receive(:new)

          post api(path, user), headers: workhorse_headers

          expect(response).to have_gitlab_http_status(:forbidden)
        end

        it 'refuses a service account that is not a member, without adding it', :aggregate_failures do
          expect(::Ai::DuoWorkflows::CreateCompositeOauthAccessTokenService).not_to receive(:new)
          expect(::Ai::ServiceAccountMemberAddService).not_to receive(:new)

          post api(path, user), headers: workhorse_headers

          expect(response).to have_gitlab_http_status(:forbidden)
        end
      end

      context 'when the request token is already scoped for AI workflows' do
        let_it_be(:already_scoped_token) do
          create(:oauth_access_token, user: user,
            scopes: ::Gitlab::Auth::AI_WORKFLOW_SCOPES + [::Gitlab::Auth::MCP_SCOPE])
        end

        it 'returns the bearer token from the request' do
          post api(path, oauth_access_token: already_scoped_token), headers: workhorse_headers

          expect(json_response.dig('DuoWorkflow', 'GitlabToken')).to eq(already_scoped_token.plaintext_token)
        end
      end

      context 'when the token cannot be minted' do
        before do
          allow_next_instance_of(::Ai::DuoWorkflows::CreateOauthAccessTokenService) do |service|
            allow(service).to receive(:execute).and_return(
              ServiceResponse.error(message: 'Failed to generate OAuth token', http_status: :unauthorized) # rubocop:disable Gitlab/ServiceResponse -- Preserve the actual behavior of the service response.
            )
          end
        end

        it 'returns the error' do
          execute_request

          expect(response).to have_gitlab_http_status(:unauthorized)
          expect(json_response['message']).to eq('Failed to generate OAuth token')
        end
      end

      # The definition selects the MCP tool set and the minted token's feature, and the
      # workflow is already pinned, so the body must not be able to swap in another flow's.
      context 'when the request body carries a different workflow definition' do
        let(:request_params) { { workflow_definition: 'chat' } }

        it 'builds the MCP config from the workflow record' do
          expect(::Ai::DuoWorkflows::McpConfigService).to receive(:new)
            .with(user, anything, hash_including(workflow_definition: 'software_development'))
            .and_call_original

          execute_request

          expect(response).to have_gitlab_http_status(:ok)
        end

        it 'mints the token for the workflow record definition' do
          expect(::Ai::DuoWorkflows::WorkflowContextGenerationService).to receive(:new)
            .with(hash_including(workflow_definition: 'software_development'))
            .and_call_original

          execute_request

          expect(response).to have_gitlab_http_status(:ok)
        end
      end

      # Factory default environment is :ide, so a body naming web must not move the surface.
      context 'when the request body carries a different environment' do
        let(:request_params) { { environment: 'web' } }

        it 'mints the token with the surface of the workflow record environment' do
          expect(::Ai::DuoWorkflows::WorkflowContextGenerationService).to receive(:new)
            .with(hash_including(surface: :ide))
            .and_call_original

          execute_request

          expect(response).to have_gitlab_http_status(:ok)
        end
      end

      context 'when the workflow is a Slack assistant session' do
        let_it_be(:slack_workflow) do
          create(:duo_workflows_workflow, user: user, project: project, environment: :ambient,
            workflow_definition: 'slack_assistant/v1', source_type: :slack)
        end

        let(:workflow_id) { slack_workflow.id }

        it 'mints the token with the messaging surface' do
          expect(::Ai::DuoWorkflows::WorkflowContextGenerationService).to receive(:new)
            .with(hash_including(surface: ::Ai::ToolRules::GovernanceSurface::MESSAGING))
            .and_call_original

          execute_request

          expect(response).to have_gitlab_http_status(:ok)
        end
      end

      it_behaves_like 'an endpoint with the AI users per IP limit' do
        subject { execute_request }
      end

      context 'when the workflow is not found' do
        let(:workflow_id) { non_existing_record_id }

        it_behaves_like 'an endpoint with the AI users per IP limit' do
          subject { execute_request }
        end
      end

      it_behaves_like 'authorizing granular token permissions', :read_duo_workflow_websocket do
        let(:boundary_object) { :user }
        let(:request) do
          post api(path, personal_access_token: pat), headers: workhorse_headers, params: request_params
        end
      end
    end

    # Workhorse drives this path, so the workflow is always resolved from the URL.
    context 'when the requested namespace differs from the executed workflow namespace' do
      let_it_be(:permissive_group) { create(:group, developers: user) }
      let_it_be(:web_workflow) do
        create(:duo_workflows_workflow, user: user, project: project, environment: :web)
      end

      # environment :web so the deny rule below is read off web_access; the factory
      # default is :ide, which resolves to the local surface instead.
      let(:workflow_id) { web_workflow.id }
      let(:request_params) { { root_namespace_id: permissive_group.id } }

      before do
        create(:ai_tool_rule, namespace: group, tool_name: 'list_issues', web_access: :deny)
      end

      it "resolves governance from the workflow's own namespace, not the requested one" do
        expect(::CloudConnector::Tokens).to receive(:get).with(
          hash_including(
            extra_claims: hash_including(
              tool_access_policies: satisfy('denies list_issues') { |json|
                ::Gitlab::Json::SafeParser.parse(json)['deny'].include?('list_issues')
              }
            )
          )
        ).and_return('token')

        execute_request

        expect(response).to have_gitlab_http_status(:ok)
      end

      it 'binds the minted token to that workflow' do
        expect(::CloudConnector::Tokens).to receive(:get).with(
          hash_including(extra_claims: hash_including(workflow_id: web_workflow.id.to_s))
        ).and_return('token')

        execute_request

        expect(response).to have_gitlab_http_status(:ok)
      end
    end

    context 'when the workflow belongs to another user' do
      let_it_be(:other_user) { create(:user, maintainer_of: project) }
      let_it_be(:other_workflow) { create(:duo_workflows_workflow, user: other_user, project: project) }

      let(:workflow_id) { other_workflow.id }

      it 'returns not found' do
        execute_request

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'when the workflow does not exist' do
      let(:workflow_id) { non_existing_record_id }

      it 'returns not found' do
        execute_request

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'when the request does not come through Workhorse' do
      it 'is forbidden', :aggregate_failures do
        post api(path, user), params: request_params

        expect(response).to have_gitlab_http_status(:forbidden)
        expect(json_response['message']).to include('Request should be executed via GitLab Workhorse')
      end
    end

    # The tag opts out of the harness that injects a valid Workhorse JWT into
    # every request spec, so the JWT guard itself is exercised.
    context 'when the Workhorse JWT is missing', :verify_workhorse_jwt do
      it 'is forbidden' do
        post api(path, user), headers: { 'GitLab-Workhorse' => '1.0' }, params: request_params

        expect(response).to have_gitlab_http_status(:forbidden)
      end
    end

    context 'when unauthenticated' do
      it 'is unauthorized' do
        post api(path), headers: workhorse_headers, params: request_params

        expect(response).to have_gitlab_http_status(:unauthorized)
      end
    end

    context 'when authenticated with a token that has the ai_workflows scope' do
      it 'is allowed' do
        post api(path, oauth_access_token: ai_workflows_oauth_token), headers: workhorse_headers,
          params: request_params

        expect(response).to have_gitlab_http_status(:ok)
      end
    end

    context 'when authenticated with a token that lacks the ai_workflows scope' do
      let_it_be(:read_api_oauth_token) { create(:oauth_access_token, user: user, scopes: [:read_api]) }

      it 'is forbidden' do
        post api(path, oauth_access_token: read_api_oauth_token), headers: workhorse_headers,
          params: request_params

        expect(response).to have_gitlab_http_status(:forbidden)
      end
    end

    context 'when current_user is a composite identity user' do
      let_it_be(:composite_scopes) { ::Gitlab::Auth::AI_WORKFLOW_SCOPES + ['api'] + ["user:#{user.id}"] }
      let_it_be(:composite_token) do
        create(:oauth_access_token, resource_owner: service_account, scopes: composite_scopes)
      end

      # The token belongs to the service account, but the workflow belongs to the
      # linked human user: authorization has to resolve to the latter.
      it 'authorizes against the linked user' do
        post api(path, oauth_access_token: composite_token), headers: workhorse_headers,
          params: request_params.merge(project_id: project.id)

        expect(response).to have_gitlab_http_status(:ok)
        expect(json_response['DuoWorkflow']['WorkflowID']).to eq(executed_workflow.id.to_s)
      end

      context 'and the workflow belongs to a user the token is not linked to' do
        let_it_be(:unlinked_user) { create(:user, maintainer_of: project) }
        let_it_be(:unlinked_workflow) do
          create(:duo_workflows_workflow, user: unlinked_user, project: project)
        end

        let(:workflow_id) { unlinked_workflow.id }

        it 'returns not found' do
          post api(path, oauth_access_token: composite_token), headers: workhorse_headers,
            params: request_params.merge(project_id: project.id)

          expect(response).to have_gitlab_http_status(:not_found)
        end
      end
    end

    context 'when identity verification is required' do
      include_context 'when identity verification blocks the user'

      it 'refuses the request and names identity verification', :aggregate_failures do
        execute_request

        expect(response).to have_gitlab_http_status(:forbidden)
        expect(json_response['message']).to include('Identity verification is required')
      end
    end

    context 'when the group restricts access by IP address' do
      let(:refusal_header) { Ai::DuoWorkflows::RefusalReason::HEADER }

      before do
        stub_licensed_features(group_ip_restriction: true)
        create(:ip_restriction, group: group, range: '192.168.0.0/24')
      end

      it 'refuses the request and says the IP restriction refused it', :aggregate_failures do
        execute_request

        expect(response).to have_gitlab_http_status(:forbidden)
        expect(response.headers[refusal_header]).to eq('ip_restricted')
        expect(json_response).to eq(
          'message' => '403 Forbidden - Access to this group is restricted by IP address',
          'reason' => 'ip_restricted'
        )
      end

      context 'when the request comes from a globally allowed address' do
        before do
          stub_application_setting(globally_allowed_ips: '127.0.0.1')
        end

        it 'does not refuse the request' do
          execute_request

          expect(response).to have_gitlab_http_status(:ok)
        end
      end

      context 'when the workflow is namespace-level' do
        let(:workflow_id) do
          create(:duo_workflows_workflow, user: user, project: nil, namespace: group).id
        end

        it 'refuses the request and says the IP restriction refused it', :aggregate_failures do
          execute_request

          expect(response).to have_gitlab_http_status(:forbidden)
          expect(response.headers[refusal_header]).to eq('ip_restricted')
        end
      end
    end

    context 'with a signed client IP' do
      let(:client_ip) { '192.168.0.5' }
      let(:signed_ip) { Ai::DuoWorkflows::ExecuteClientIp.sign(ip: client_ip, workflow: executed_workflow) }

      subject(:execute_request) do
        post api(path, user),
          headers: workhorse_headers.merge(Ai::DuoWorkflows::ExecuteClientIp::HEADER => signed_ip),
          params: request_params
      end

      it 'passes the IP to Workhorse for the calls it makes during the run', :aggregate_failures do
        execute_request

        expect(response).to have_gitlab_http_status(:ok)
        expect(json_response['DuoWorkflow']['ClientIP']).to eq(client_ip)
      end

      context 'when the group restricts access by IP address' do
        before do
          stub_licensed_features(group_ip_restriction: true)
          create(:ip_restriction, group: group, range: '192.168.0.0/24')
        end

        it 'checks the signed IP rather than the address the request came from' do
          execute_request

          expect(response).to have_gitlab_http_status(:ok)
        end

        context 'when the signed IP is outside the allowed range' do
          let(:client_ip) { '10.0.0.1' }

          it 'refuses the request and says the IP restriction refused it', :aggregate_failures do
            execute_request

            expect(response).to have_gitlab_http_status(:forbidden)
            expect(response.headers[Ai::DuoWorkflows::RefusalReason::HEADER]).to eq('ip_restricted')
          end
        end
      end

      shared_examples 'refuses the signed client IP' do |reason|
        it 'refuses the request and logs why', :aggregate_failures do
          allow(Gitlab::AppLogger).to receive(:warn).and_call_original
          expect(Gitlab::AppLogger).to receive(:warn).with(hash_including(
            message: 'Refused a Duo Workflow execute request with an invalid signed client IP',
            Labkit::Fields::ERROR_TYPE => reason,
            Labkit::Fields::DUO_WORKFLOW_ID => executed_workflow.id
          ))

          execute_request

          expect(response).to have_gitlab_http_status(:unauthorized)
        end
      end

      context 'when the signature was tampered with' do
        let(:signed_ip) { "#{Ai::DuoWorkflows::ExecuteClientIp.sign(ip: client_ip, workflow: executed_workflow)}x" }

        it_behaves_like 'refuses the signed client IP', :invalid
      end

      context 'when the header is a plain IP' do
        let(:signed_ip) { client_ip }

        it_behaves_like 'refuses the signed client IP', :invalid
      end

      context 'when it was signed for another workflow' do
        let(:signed_ip) do
          Ai::DuoWorkflows::ExecuteClientIp.sign(ip: client_ip, workflow: build_stubbed(:duo_workflows_workflow,
            id: non_existing_record_id, user: user))
        end

        it_behaves_like 'refuses the signed client IP', :workflow_mismatch
      end

      context 'when it was signed for another user' do
        let(:signed_ip) do
          Ai::DuoWorkflows::ExecuteClientIp.sign(ip: client_ip, workflow: build_stubbed(:duo_workflows_workflow,
            id: executed_workflow.id, user: create(:user)))
        end

        it_behaves_like 'refuses the signed client IP', :user_mismatch
      end

      context 'when it has expired' do
        it 'refuses the request' do
          signed_ip

          travel_to((Ai::DuoWorkflows::ExecuteClientIp::EXPIRES_IN + 1.second).from_now) do
            execute_request
          end

          expect(response).to have_gitlab_http_status(:unauthorized)
        end
      end
    end

    context 'without a signed client IP' do
      it 'does not pass an IP to Workhorse' do
        execute_request

        expect(json_response['DuoWorkflow']).not_to have_key('ClientIP')
      end
    end

    context 'when the caller cannot read the workflow for another reason' do
      before do
        allow(Ability).to receive(:allowed?).and_call_original
        allow(Ability).to receive(:allowed?).with(user, :read_duo_workflow, executed_workflow).and_return(false)
      end

      it 'refuses the request without a refusal reason', :aggregate_failures do
        execute_request

        expect(response).to have_gitlab_http_status(:forbidden)
        expect(response.headers).not_to have_key(Ai::DuoWorkflows::RefusalReason::HEADER)
        expect(json_response).not_to have_key('reason')
      end
    end

    context 'when the workflow belongs to a project outside any group' do
      let_it_be(:personal_project) { create(:project, namespace: create(:user, :with_namespace).namespace) }
      let_it_be(:personal_workflow) { create(:duo_workflows_workflow, user: user, project: personal_project) }

      let(:workflow_id) { personal_workflow.id }

      before do
        allow(Ability).to receive(:allowed?).and_call_original
        allow(Ability).to receive(:allowed?).with(user, :read_duo_workflow, personal_workflow).and_return(false)
      end

      it 'refuses the request without a refusal reason', :aggregate_failures do
        execute_request

        expect(response).to have_gitlab_http_status(:forbidden)
        expect(response.headers).not_to have_key(Ai::DuoWorkflows::RefusalReason::HEADER)
      end
    end

    context 'when rate limited' do
      it 'throttles on the session bootstrap limit, keyed by the caller', :aggregate_failures do
        expect(Gitlab::ApplicationRateLimiter).to receive(:throttled_request?)
          .with(anything, anything, :duo_workflow_direct_access, scope: { user: have_attributes(id: user.id) })
          .and_return(true)

        execute_request

        expect(response).to have_gitlab_http_status(:too_many_requests)
        expect(response.headers)
          .to include('Retry-After' => Gitlab::ApplicationRateLimiter.period_for(:duo_workflow_direct_access))
      end
    end
  end
end

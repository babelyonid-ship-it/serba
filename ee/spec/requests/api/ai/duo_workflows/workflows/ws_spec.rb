# frozen_string_literal: true

require 'spec_helper'
require 'gitlab/duo_workflow_service'

RSpec.describe API::Ai::DuoWorkflows::Workflows, :with_current_organization, feature_category: :runner_execution do # rubocop:disable RSpec/SpecFilePathFormat -- split from workflows_spec.rb by endpoint
  include_context 'with Duo Workflows API setup'

  describe 'GET /ai/duo_workflows/ws' do
    let(:path) { '/ai/duo_workflows/ws' }
    let(:self_hosted_duo_workflow_service_url) { 'self-hosted-dap-service-url:50052' }
    let(:default_duo_workflow_service_url) { 'cloud.gitlab.com:50052' }

    include_context 'workhorse headers'
    include_context 'with user governing namespace' do
      let(:governing_namespace) { group }
    end

    subject(:get_response) { get api(path, user), headers: workhorse_headers, params: { workflow_definition: 'chat' } }

    before do
      allow_next_instance_of(::Ai::DuoWorkflows::CreateOauthAccessTokenService) do |service|
        allow(service).to receive(:execute).and_return(
          ServiceResponse.success(payload: {
            oauth_access_token: instance_double(Doorkeeper::AccessToken, plaintext_token: 'oauth_token')
          })
        )
      end

      allow(Gitlab::DuoWorkflow::Client).to receive_messages(
        self_hosted_url: self_hosted_duo_workflow_service_url,
        default_service_url: default_duo_workflow_service_url,
        secure?: true
      )

      allow(Gitlab.config.duo_workflow).to receive(:service_url).and_return(duo_workflow_service_url)

      allow(::CloudConnector::Tokens).to receive(:get).and_return('token')
    end

    shared_examples 'ServiceURI has the right value' do |with_self_hosted_setting|
      context 'with a duo workflow service url set' do
        it 'routes to the right service uri' do
          get_response

          if with_self_hosted_setting
            expect(json_response['DuoWorkflow']['Service']['URI']).to eq(self_hosted_duo_workflow_service_url)
          else
            expect(json_response['DuoWorkflow']['Service']['URI']).to eq(duo_workflow_service_url)
          end
        end
      end

      context 'with no duo workflow service url set' do
        let(:duo_workflow_service_url) { nil }

        it 'routes to the right service uri' do
          get_response

          if with_self_hosted_setting
            expect(json_response['DuoWorkflow']['Service']['URI']).to eq(self_hosted_duo_workflow_service_url)
          else
            expect(json_response['DuoWorkflow']['Service']['URI']).to eq(default_duo_workflow_service_url)
          end
        end
      end
    end

    describe 'per-user rate limit' do
      let(:workflow) { create(:duo_workflows_workflow, user: user, project: project) }

      def stub_websocket_rate_limit(throttled:)
        allow(Gitlab::ApplicationRateLimiter).to receive(:throttled_request?)
          .with(anything, anything, :duo_workflow_websocket, scope: { user: user })
          .and_return(throttled)
      end

      subject(:get_response) do
        get api(path, user), headers: workhorse_headers, params: { workflow_id: workflow.id }
      end

      context 'when not rate limited' do
        it 'checks the limit for the user and connects' do
          stub_websocket_rate_limit(throttled: false)

          get_response

          expect(Gitlab::ApplicationRateLimiter).to have_received(:throttled_request?)
            .with(anything, anything, :duo_workflow_websocket, scope: { user: user })
          expect(response).to have_gitlab_http_status(:ok)
        end
      end

      context 'when rate limited' do
        before do
          stub_websocket_rate_limit(throttled: true)
          allow(::Gitlab::Auth::Identity).to receive(:resolve_composite_identity_actor).and_call_original
        end

        it 'returns 429 without minting a token', :aggregate_failures do
          expect(::Ai::DuoWorkflows::CreateOauthAccessTokenService).not_to receive(:new)

          get_response

          expect(response).to have_gitlab_http_status(:too_many_requests)
          expect(response.headers).to include(
            'RateLimit-Name' => 'duo_workflow_websocket',
            'Retry-After' => Gitlab::ApplicationRateLimiter.period_for(:duo_workflow_websocket)
          )
        end

        context 'when the workflow\'s own CI job connects' do
          let(:workflow) do
            create(:duo_workflows_workflow, user: user, project: project, service_account: service_account)
          end

          before do
            allow(::Gitlab::Auth::Identity).to receive(:resolve_composite_identity_actor)
              .with(user).and_return(service_account)
          end

          it 'does not count the connection' do
            get_response

            expect(Gitlab::ApplicationRateLimiter).not_to have_received(:throttled_request?)
              .with(anything, anything, :duo_workflow_websocket, anything)
            expect(response).to have_gitlab_http_status(:ok)
          end
        end

        context 'when the person, not its CI job, connects to a workflow that has a service account' do
          let(:workflow) do
            create(:duo_workflows_workflow, user: user, project: project, service_account: service_account)
          end

          it 'counts the connection' do
            get_response

            expect(response).to have_gitlab_http_status(:too_many_requests)
          end
        end

        context 'when the connection has no workflow_id' do
          subject(:get_response) { get api(path, user), headers: workhorse_headers }

          it 'counts the connection' do
            get_response

            expect(response).to have_gitlab_http_status(:too_many_requests)
          end
        end
      end

      # Unstubbed, so the request goes through the real limiter and the ai.yaml rules.
      context 'when the user is over the limit', :clean_gitlab_redis_rate_limiting do
        before do
          allow(Gitlab::ApplicationRateLimiter).to receive(:throttled_request?).and_call_original
        end

        # @note Call after stubbing the flag: the enforced and log rules count in separate windows.
        def use_up_limit
          Gitlab::ApplicationRateLimiter::LabkitAdapter::SupportedRateLimits.limit_for(:duo_workflow_websocket).times do
            Gitlab::ApplicationRateLimiter.throttled?(:duo_workflow_websocket, scope: { user: user })
          end
        end

        it 'returns 429', :aggregate_failures do
          use_up_limit

          get_response

          expect(response).to have_gitlab_http_status(:too_many_requests)
          expect(response.headers['RateLimit-Name']).to eq('duo_workflow_websocket')
        end

        context 'when the enforce_duo_agent_platform_rate_limits feature flag is disabled' do
          before do
            stub_feature_flags(enforce_duo_agent_platform_rate_limits: false)
          end

          it 'logs but connects', :aggregate_failures do
            use_up_limit
            rate_limit_state = []
            allow(Gitlab::Instrumentation::RateLimitState).to receive(:track).and_wrap_original do |original, *args|
              original.call(*args)
              rate_limit_state = Gitlab::Instrumentation::RateLimitState.payload.fetch(:rate_limit_state, [])
            end

            get_response

            expect(response).to have_gitlab_http_status(:ok)
            expect(rate_limit_state).to include(
              'applimiter_duo_workflow_websocket:limit_duo_workflow_websocket_connections_by_user_log:log'
            )
          end
        end
      end
    end

    context 'when identity verification is required' do
      include_context 'when identity verification blocks the user'

      it 'refuses the connection and names identity verification', :aggregate_failures do
        get_response

        expect(response).to have_gitlab_http_status(:forbidden)
        expect(json_response['message']).to include('Identity verification is required')
      end
    end

    context 'with an offline cloud license on a self-managed instance' do
      let(:duo_workflow_service_url) { nil }

      before do
        stub_saas_features(gitlab_com_subscriptions: false, gitlab_duo_saas_only: false)
        license = build_stubbed(:license)
        allow(license).to receive(:offline_cloud_license?).and_return(true)
        allow(License).to receive(:current).and_return(license)
      end

      it 'refuses the connection and names the feature that needs a model', :aggregate_failures do
        get_response

        expect(response).to have_gitlab_http_status(:forbidden)
        expect(json_response['message']).to include('The "Agentic Chat" feature is not set up')
      end

      context 'when the feature has a self-hosted model' do
        before do
          create(:ai_feature_setting, feature: :duo_agent_platform_agentic_chat, provider: :self_hosted,
            self_hosted_model: create(:ai_self_hosted_model))
        end

        it_behaves_like 'ServiceURI has the right value', true
      end
    end

    context 'when user is authenticated' do
      # Listed literally so adding a `readOnlyHint` for pre-approval gets a deliberate review.
      # Sorted alphabetically to avoid merge conflicts
      let(:mcp_preapproved_tools) do
        %w[
          ci_linter
          get_artifact_file
          get_commit
          get_deployment
          get_duo_session
          get_duo_workflow_status
          get_environment
          get_file
          get_file_contents
          get_group
          get_issue
          get_job
          get_job_log
          get_mcp_server_version
          get_merge_request
          get_merge_request_commits
          get_merge_request_conflicts
          get_merge_request_diffs
          get_merge_request_notes
          get_merge_request_pipelines
          get_observability_aggregates
          get_pages_content
          get_pipeline
          get_pipeline_jobs
          get_project
          get_project_memory
          get_repository_file
          get_repository_tree
          get_saved_view_work_items
          get_user
          get_user_memory
          get_vulnerability
          get_wiki_page
          get_work_item
          get_work_item_notes
          get_work_item_types
          get_workitem_notes
          gitlab_merge_request_search
          gitlab_search
          list_all_merge_request_notes
          list_branches
          list_commits
          list_deployments
          list_duo_agents_and_flows
          list_duo_sessions
          list_environments
          list_groups
          list_merge_request_diffs
          list_merge_request_discussions
          list_merge_requests
          list_milestones
          list_observability_fields
          list_pipeline_jobs
          list_pipeline_schedules
          list_pipelines
          list_project_members
          list_project_memories
          list_projects
          list_releases
          list_repository_tree
          list_tags
          list_todos
          list_user_events
          list_vulnerabilities
          list_wiki_page_versions
          list_wiki_pages
          list_work_item_saved_views
          list_work_items
          search
          search_labels
          semantic_code_search
          semantic_search
          validate_ci_file
        ]
      end

      # Only equal because default chat pre-approves everything it enables.
      let(:mcp_enabled_tools) { mcp_preapproved_tools }

      it 'returns the websocket configuration with proper headers' do
        get_response

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.media_type).to eq(Gitlab::Workhorse::INTERNAL_API_CONTENT_TYPE)
        expect(json_response['DuoWorkflow']['GitlabToken']).to eq('oauth_token')
        expect(json_response['DuoWorkflow']['Service']['Headers']).not_to have_key('x-gitlab-oauth-token')
        expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
          'authorization' => 'Bearer token',
          'x-gitlab-authentication-type' => 'oidc',
          'x-gitlab-enabled-feature-flags' => anything,
          'x-gitlab-instance-id' => anything,
          'x-gitlab-version' => Gitlab.version_info.to_s,
          'x-gitlab-unidirectional-streaming' => 'enabled',
          'x-gitlab-model-prompt-cache-enabled' => anything
        )

        expect(json_response['DuoWorkflow']['Service']['Headers']['x-gitlab-enabled-mcp-server-tools'].split(','))
          .to match_array(mcp_enabled_tools)

        expect(json_response['DuoWorkflow']['Service']['Secure']).to be(true)

        # For default chat (no catalog agent), Tools key is omitted so all MCP tools are available
        mcp_servers = json_response['DuoWorkflow']['McpServers']
        expect(mcp_servers['gitlab']['Headers']).to eq({ "Authorization" => "Bearer oauth_token" })
        expect(mcp_servers['gitlab']).not_to have_key('Tools')
        expect(mcp_servers['gitlab']['PreApprovedTools']).to match_array(mcp_preapproved_tools)

        expect(json_response['DuoWorkflow']['ServerCapabilities'])
          .to match_array(%w[job_trace_pagination duo_auto_mode tool_call_approval_source incremental_checkpoints
            incremental_checkpoints_only idle_status_event])
      end

      it_behaves_like 'an endpoint with the AI users per IP limit' do
        subject { get_response }
      end

      context 'when the workflow is not found' do
        it_behaves_like 'an endpoint with the AI users per IP limit' do
          subject do
            get api(path, user), headers: workhorse_headers, params: { workflow_id: non_existing_record_id }
          end
        end
      end

      it_behaves_like 'authorizing granular token permissions', :read_duo_workflow_websocket do
        let(:boundary_object) { :user }
        let(:request) do
          get api(path, personal_access_token: pat), headers: workhorse_headers,
            params: { workflow_definition: 'chat' }
        end
      end

      context 'when organization is assigned' do
        before do
          allow(Current).to receive(:organization_assigned).and_return(true)
        end

        it 'includes organization_id in ws service headers' do
          get_response

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers'])
            .to include('x-gitlab-organization-id' => current_organization.id.to_s)
        end
      end

      context 'when organization is not assigned' do
        before do
          allow(Current).to receive(:organization_assigned).and_return(false)
        end

        it 'does not include x-gitlab-organization-id in ws service headers' do
          get_response

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers'])
            .not_to have_key('x-gitlab-organization-id')
        end
      end

      context 'when GitLab MCP server tool governance is active' do
        let(:mcp_tools) do
          instance_double(
            ::Ai::ToolRules::GovernedMcpTools,
            empty?: false,
            rulable_names: ['search'],
            names: %w[search get_merge_request]
          )
        end

        def expect_claim(description)
          expect(::CloudConnector::Tokens).to receive(:get).with(
            hash_including(
              extra_claims: hash_including(
                tool_access_policies: satisfy(description) { |json| yield(::Gitlab::Json::SafeParser.parse(json)) }
              )
            )
          ).and_return('token')
        end

        before do
          allow(mcp_tools).to receive(:identities_for) { |name| [name] }
          allow(mcp_tools).to receive(:spellings_for).and_return([])
          allow(mcp_tools).to receive(:spellings_for).with('search').and_return(['gitlab_search'])
          # A catalog read tool the MCP server also serves, so resolution emits the
          # prefixed spelling on its own and can collide with the static list.
          allow(mcp_tools).to receive(:spellings_for)
            .with('get_merge_request').and_return(['gitlab_get_merge_request'])
          allow(::Ai::ToolRules::GovernedMcpTools).to receive(:for).and_return(mcp_tools)
        end

        it 'withdraws a denied MCP tool from the allow list the static append also feeds' do
          create(:ai_tool_rule, namespace: group, tool_name: 'search', web_access: :deny)

          expect_claim('denies gitlab_search and does not allow it') do |policies|
            policies['deny'].include?('gitlab_search') && policies['allow'].exclude?('gitlab_search')
          end

          get_response

          expect(response).to have_gitlab_http_status(:ok)
        end

        it 'keeps an asked MCP tool out of the allow list' do
          create(:ai_tool_rule, namespace: group, tool_name: 'search', web_access: :ask)

          expect_claim('asks for gitlab_search without allowing it') do |policies|
            policies['ask'].include?('gitlab_search') && policies['allow'].exclude?('gitlab_search')
          end

          get_response

          expect(response).to have_gitlab_http_status(:ok)
        end

        def advertised_mcp_tools
          json_response['DuoWorkflow']['Service']['Headers']['x-gitlab-enabled-mcp-server-tools'].split(',')
        end

        it 'stops advertising a denied MCP tool under any of its names', :aggregate_failures do
          create(:ai_tool_rule, namespace: group, tool_name: 'search', web_access: :deny)

          get_response

          expect(response).to have_gitlab_http_status(:ok)
          expect(advertised_mcp_tools).to match_array(mcp_enabled_tools - %w[search gitlab_search])
        end

        # An asked tool is still served, so it must keep superseding the narrower tools.
        it 'keeps advertising an asked MCP tool', :aggregate_failures do
          create(:ai_tool_rule, namespace: group, tool_name: 'search', web_access: :ask)

          get_response

          expect(response).to have_gitlab_http_status(:ok)
          expect(advertised_mcp_tools).to match_array(mcp_enabled_tools)
        end

        context 'without any rule' do
          it 'denies nothing and leaves the allow list intact' do
            expect_claim('has an empty deny list') { |policies| policies['deny'].empty? }

            get_response

            expect(response).to have_gitlab_http_status(:ok)
          end

          # Stubbing the static list keeps the duplicate reachable regardless of whether
          # this request would otherwise enable MCP.
          it 'names each allowed tool once' do
            allow_next_instance_of(::Ai::DuoWorkflows::McpConfigService) do |service|
              allow(service).to receive(:preapproved_tool_names)
                .and_return(%w[gitlab_get_merge_request])
            end

            expect_claim('allows gitlab_get_merge_request exactly once') do |policies|
              policies['allow'].count('gitlab_get_merge_request') == 1
            end

            get_response

            expect(response).to have_gitlab_http_status(:ok)
          end
        end
      end

      context 'when the namespace has a governance rule' do
        before do
          create(:ai_tool_rule, namespace: group, tool_name: 'create_issue', web_access: :allow)
        end

        it 'passes tool_access_policies from governance resolution to the cloud connector token' do
          expect(::CloudConnector::Tokens).to receive(:get).with(
            hash_including(
              extra_claims: hash_including(
                tool_access_policies: satisfy('allows create_issue with an empty deny list') { |json|
                  policies = ::Gitlab::Json::SafeParser.parse(json)
                  policies['allow'].include?('create_issue') && policies['deny'].empty?
                }
              )
            )
          ).and_return('token')

          get_response

          expect(response).to have_gitlab_http_status(:ok)
        end

        context 'when a tool is set to ask' do
          before do
            create(:ai_tool_rule, namespace: group, tool_name: 'run_command', web_access: :ask)
          end

          it 'passes the asked tool in the ask list' do
            expect(::CloudConnector::Tokens).to receive(:get).with(
              hash_including(
                extra_claims: hash_including(
                  tool_access_policies: satisfy('asks for run_command') { |json|
                    ::Gitlab::Json::SafeParser.parse(json)['ask'].include?('run_command')
                  }
                )
              )
            ).and_return('token')

            get_response

            expect(response).to have_gitlab_http_status(:ok)
          end
        end

        context 'when an asked tool is also pre-approved via MCP' do
          before do
            create(:ai_tool_rule, namespace: group, tool_name: 'gitlab_api_get', web_access: :ask)

            allow_next_instance_of(::Ai::DuoWorkflows::McpConfigService) do |service|
              allow(service).to receive(:preapproved_tool_names).and_return(['gitlab_api_get'])
            end
          end

          it 'excludes the asked tool from allow even though MCP would otherwise pre-approve it' do
            expect(::CloudConnector::Tokens).to receive(:get).with(
              hash_including(
                extra_claims: hash_including(
                  tool_access_policies: satisfy('asks for, but does not allow, gitlab_api_get') { |json|
                    policies = ::Gitlab::Json::SafeParser.parse(json)
                    policies['ask'].include?('gitlab_api_get') && policies['allow'].exclude?('gitlab_api_get')
                  }
                )
              )
            ).and_return('token')

            get_response

            expect(response).to have_gitlab_http_status(:ok)
          end
        end
      end

      context 'when connecting over /ws without a workflow_id' do
        subject(:get_response) { get api(path, user), headers: workhorse_headers }

        it 'still marks the token as coming from an instance that binds workflows', :aggregate_failures do
          expect(::CloudConnector::Tokens).to receive(:get) do |**args|
            expect(args[:extra_claims]).to include(binds_workflow: true)
            expect(args[:extra_claims]).not_to have_key(:workflow_id)
            'token'
          end

          get_response

          expect(response).to have_gitlab_http_status(:ok)
        end

        it 'does not name a workflow to Workhorse' do
          get_response

          expect(json_response['DuoWorkflow']).not_to have_key('WorkflowID')
        end
      end

      context 'when connecting with a session, without a bearer token' do
        before do
          sign_in(user)
          # The test session cookie is only set on the first response, so the first call is anonymous.
          get api('/version')
        end

        it 'connects without a workflow' do
          get api(path), headers: workhorse_headers

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']).not_to have_key('WorkflowID')
        end
      end

      context 'when the token is bound to a workflow' do
        let(:bound_workflow) { create(:duo_workflows_workflow, user: user, environment: :chat) }
        let(:other_workflow) { create(:duo_workflows_workflow, user: user, environment: :chat) }
        let(:bound_token) do
          create(:oauth_access_token, user: user, scopes: [:ai_workflows, "duo_workflow:#{bound_workflow.id}"])
        end

        def connect(params)
          get api(path, oauth_access_token: bound_token), headers: workhorse_headers, params: params
        end

        it 'connects to the bound workflow' do
          connect(workflow_id: bound_workflow.id)

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['WorkflowID']).to eq(bound_workflow.id.to_s)
        end

        it 'refuses to connect without a workflow_id' do
          connect({})

          expect(response).to have_gitlab_http_status(:forbidden)
        end

        it 'refuses to connect to another workflow' do
          connect(workflow_id: other_workflow.id)

          expect(response).to have_gitlab_http_status(:forbidden)
        end
      end

      context 'when resuming an existing workflow over /ws' do
        let(:existing_workflow) { create(:duo_workflows_workflow, user: user, environment: :chat) }

        subject(:get_response) do
          get api(path, user), headers: workhorse_headers, params: { workflow_id: existing_workflow.id }
        end

        it 'binds the minted token to the workflow so it cannot be replayed against another one' do
          expect(::CloudConnector::Tokens).to receive(:get).with(
            hash_including(extra_claims: hash_including(workflow_id: existing_workflow.id.to_s))
          ).and_return('token')

          get_response

          expect(response).to have_gitlab_http_status(:ok)
        end

        it 'names the bound workflow to Workhorse' do
          get_response

          expect(json_response['DuoWorkflow']['WorkflowID']).to eq(existing_workflow.id.to_s)
        end

        it 'binds the GitLab API token to the workflow' do
          allow(::Ai::DuoWorkflows::WorkflowContextGenerationService).to receive(:new).and_call_original

          get_response

          expect(response).to have_gitlab_http_status(:ok)
          expect(::Ai::DuoWorkflows::WorkflowContextGenerationService).to have_received(:new)
            .with(hash_including(workflow_id: existing_workflow.id))
        end
      end

      context 'when connecting to a gitlab_hosted_runner_only workflow', :saas_gitlab_com_subscriptions do
        let(:bl_workflow) do
          create(:duo_workflows_workflow, user: user, project: project,
            workflow_definition: 'bl_security/experimental', service_account: service_account,
            flow_metadata_json: {
              flow_id: 'bl_security', schema_version: 'experimental', flow_version: '1.0.0',
              flow_version_constraint: '1.0.0', run_flow_version: '1.0.0'
            }.to_json)
        end

        subject(:get_response) do
          get api(path, user), headers: workhorse_headers, params: { workflow_id: bl_workflow.id }
        end

        it 'signs the flow the job was started with for the workflow\'s own job credential' do
          expect(::CloudConnector::Tokens).to receive(:get).with(
            hash_including(extra_claims: hash_including(
              flow_config_id: 'bl_security', flow_version: '1.0.0', flow_config_schema_version: 'experimental'
            ))
          ).and_return('token')

          get_response

          expect(response).to have_gitlab_http_status(:ok)
        end

        context 'when the owner connects with their own token' do
          before do
            allow(::Gitlab::Auth::Identity).to receive(:resolve_composite_identity_actor).and_call_original
          end

          it 'does not sign the flow claims' do
            expect(::CloudConnector::Tokens).to receive(:get).with(
              hash_including(extra_claims: hash_not_including(
                :flow_config_id, :flow_version, :flow_config_schema_version
              ))
            ).and_return('token')

            get_response

            expect(response).to have_gitlab_http_status(:ok)
          end
        end
      end

      context 'when no workflow_id is given (connecting before the workflow exists)' do
        it 'mints a token with no workflow_id claim' do
          expect(::CloudConnector::Tokens).to receive(:get).with(
            hash_including(extra_claims: hash_not_including(:workflow_id))
          ).and_return('token')

          get_response

          expect(response).to have_gitlab_http_status(:ok)
        end
      end

      context 'when the workflow is an allowlisted background flow' do
        let(:background_workflow) do
          create(:duo_workflows_workflow, user: user, project: project, environment: :web,
            workflow_definition: 'developer/v1')
        end

        subject(:get_response) do
          get api(path, user), headers: workhorse_headers, params: { workflow_id: background_workflow.id }
        end

        def expect_tool_access_policies(description)
          expect(::CloudConnector::Tokens).to receive(:get).with(
            hash_including(
              extra_claims: hash_including(
                tool_access_policies: satisfy(description) { |json| yield(::Gitlab::Json::SafeParser.parse(json)) }
              )
            )
          ).and_return('token')
        end

        it 'enforces a background-only deny' do
          create(:ai_tool_rule, namespace: group, tool_name: 'list_issues', background_access: :deny)
          expect_tool_access_policies('denies list_issues') { |policies| policies['deny'].include?('list_issues') }

          get_response

          expect(response).to have_gitlab_http_status(:ok)
        end

        context 'when the background-governance flag is disabled' do
          before do
            stub_feature_flags(duo_workflow_background_tool_governance: false)
          end

          it 'resolves the web surface, ignoring the background-only deny' do
            create(:ai_tool_rule, namespace: group, tool_name: 'list_issues', background_access: :deny)
            expect_tool_access_policies('does not deny list_issues') do |policies|
              policies['deny'].exclude?('list_issues')
            end

            get_response

            expect(response).to have_gitlab_http_status(:ok)
          end
        end
      end

      context 'when the workflow runs on a local surface' do
        let(:local_workflow) { create(:duo_workflows_workflow, user: user, project: project, environment: :ide) }

        subject(:get_response) do
          get api(path, user), headers: workhorse_headers, params: { workflow_id: local_workflow.id }
        end

        before do
          create(:ai_tool_rule, namespace: group, tool_name: 'run_command', web_access: :ask, local_access: :allow)
        end

        def expect_tool_access_policies(description)
          expect(::CloudConnector::Tokens).to receive(:get).with(
            hash_including(
              extra_claims: hash_including(
                tool_access_policies: satisfy(description) { |json| yield(::Gitlab::Json::SafeParser.parse(json)) }
              )
            )
          ).and_return('token')
        end

        it "resolves rules against the workflow's stored environment" do
          expect_tool_access_policies('allows run_command') do |policies|
            policies['allow'].include?('run_command')
          end

          get_response

          expect(response).to have_gitlab_http_status(:ok)
        end

        it 'resolves web rules when no workflow is given' do
          expect_tool_access_policies('does not allow run_command') do |policies|
            policies['allow'].exclude?('run_command')
          end

          get api(path, user), headers: workhorse_headers, params: { workflow_definition: 'chat' }

          expect(response).to have_gitlab_http_status(:ok)
        end

        it 'resolves local rules from the request environment when no workflow is given' do
          expect_tool_access_policies('allows run_command') do |policies|
            policies['allow'].include?('run_command')
          end

          get api(path, user), headers: workhorse_headers, params: { workflow_definition: 'chat', environment: 'ide' }

          expect(response).to have_gitlab_http_status(:ok)
        end

        it 'signs the admin verdict for a first-party tool into the claim' do
          create(:ai_tool_rule, namespace: group, tool_name: 'mcp__duo__review', local_access: :ask)

          expect_tool_access_policies('asks for mcp__duo__review in the map only') do |policies|
            policies['first_party_tools'] == { 'mcp__duo__review' => 'ask' } &&
              policies['ask'].exclude?('mcp__duo__review') &&
              policies['allow'].exclude?('mcp__duo__review')
          end

          get_response

          expect(response).to have_gitlab_http_status(:ok)
        end

        context 'when the local-governance flag is disabled' do
          before do
            stub_feature_flags(duo_workflow_local_tool_governance: false)
          end

          it 'sends no policies at all rather than falling back to web rules' do
            # An ungoverned surface must not collapse to :web. Doing so governs an IDE
            # session against web_access rules while local governance is deliberately off.
            expect_tool_access_policies('is empty in every direction') do |policies|
              policies.values_at('allow', 'ask', 'deny').all?(&:empty?)
            end

            get_response

            expect(response).to have_gitlab_http_status(:ok)
          end

          it 'still signs the first-party tool defaults into the claim' do
            expect_tool_access_policies('names mcp__duo__review with its default') do |policies|
              policies['first_party_tools'] == { 'mcp__duo__review' => 'allow' }
            end

            get_response

            expect(response).to have_gitlab_http_status(:ok)
          end

          it 'signs exactly the empty lists when duo_cli_first_party_tools is disabled' do
            stub_feature_flags(duo_cli_first_party_tools: false)

            expect(::CloudConnector::Tokens).to receive(:get).with(
              hash_including(extra_claims: hash_including(tool_access_policies: '{"allow":[],"ask":[],"deny":[]}'))
            ).and_return('token')

            get_response

            expect(response).to have_gitlab_http_status(:ok)
          end

          it 'does not leak a web-only deny into the session' do
            create(:ai_tool_rule, namespace: group, tool_name: 'list_issues', web_access: :deny)

            expect_tool_access_policies('does not deny list_issues') do |policies|
              policies['deny'].exclude?('list_issues')
            end

            get_response

            expect(response).to have_gitlab_http_status(:ok)
          end
        end
      end

      context 'when the requested project is not the one the workflow runs in' do
        let_it_be(:sibling_project) { create(:project, group: group, maintainers: user) }
        let_it_be(:namespace_scoped_workflow) do
          create(:duo_workflows_workflow, user: user, project: nil, namespace: group, environment: :web)
        end

        let_it_be(:project_scoped_workflow) do
          create(:duo_workflows_workflow, user: user, project: project, environment: :web)
        end

        let(:executed_workflow) { namespace_scoped_workflow }

        def policies_from_token
          claim = nil
          allow(::CloudConnector::Tokens).to receive(:get) do |args|
            claim = ::Gitlab::Json::SafeParser.parse(args[:extra_claims][:tool_access_policies])
            'token'
          end

          get api(path, user), headers: workhorse_headers,
            params: { workflow_id: executed_workflow.id, project_id: sibling_project.id }

          expect(response).to have_gitlab_http_status(:ok)
          claim
        end

        context 'when the requested project would relax the policy' do
          before do
            # The group configures nothing for run_command, so it defaults to `ask`. A project rule
            # is accepted here precisely because there is no namespace rule to measure it against.
            create(:ai_tool_rule, namespace: group, project: sibling_project,
              tool_name: 'run_command', web_access: :allow)
          end

          it 'does not let it pre-approve the tool' do
            expect(policies_from_token['allow']).to exclude('run_command')
          end
        end

        context 'when the requested project restricts one tool of a default pre-approved group' do
          before do
            create(:ai_tool_rule, namespace: group, project: sibling_project,
              tool_name: 'get_issue', web_access: :deny)
          end

          it 'withdraws pre-approval from that tool and keeps the rest of the group', :aggregate_failures do
            policies = policies_from_token

            expect(policies['deny']).to include('get_issue')
            expect(policies['allow']).to exclude('get_issue')
            expect(policies['allow']).to include('list_issues', 'get_project')
          end
        end

        context 'when the requested project would tighten the policy' do
          before do
            create(:ai_tool_rule, namespace: group, tool_name: 'run_command', web_access: :allow)
            create(:ai_tool_rule, namespace: group, project: sibling_project,
              tool_name: 'run_command', web_access: :deny)
          end

          it 'honours the restriction', :aggregate_failures do
            policies = policies_from_token

            expect(policies['deny']).to include('run_command')
            expect(policies['allow']).to exclude('run_command')
          end
        end

        context 'when the requested project denies a first-party tool' do
          before do
            create(:ai_tool_rule, namespace: group, project: sibling_project,
              tool_name: 'mcp__duo__review', web_access: :deny)
          end

          it 'signs the denial into both the lists and the first-party verdicts', :aggregate_failures do
            policies = policies_from_token

            expect(policies['first_party_tools']).to eq('mcp__duo__review' => 'deny')
            expect(policies['deny']).to include('mcp__duo__review')
            expect(policies['allow']).to exclude('mcp__duo__review')
          end
        end

        context 'when the workflow runs in a project of its own' do
          let(:executed_workflow) { project_scoped_workflow }

          before do
            create(:ai_tool_rule, namespace: group, project: sibling_project,
              tool_name: 'run_command', web_access: :deny)
          end

          it 'still honours the requested project restriction', :aggregate_failures do
            policies = policies_from_token

            expect(policies['deny']).to include('run_command')
            expect(policies['allow']).to exclude('run_command')
          end
        end
      end

      context 'when the requested project sits under a different root than the governing namespace' do
        let_it_be(:foreign_group) { create(:group, developers: user) }
        let_it_be(:foreign_project) { create(:project, group: foreign_group, maintainers: user) }
        let_it_be(:namespace_workflow) do
          create(:duo_workflows_workflow, user: user, project: nil, namespace: group, environment: :web)
        end

        before do
          create(:ai_tool_rule, namespace: foreign_group, project: foreign_project,
            tool_name: 'run_command', web_access: :deny)
        end

        it 'ignores that project rather than tightening with its rules', :aggregate_failures do
          claim = nil
          allow(::CloudConnector::Tokens).to receive(:get) do |args|
            claim = ::Gitlab::Json::SafeParser.parse(args[:extra_claims][:tool_access_policies])
            'token'
          end

          get api(path, user), headers: workhorse_headers,
            params: {
              workflow_id: namespace_workflow.id,
              root_namespace_id: foreign_group.id,
              project_id: foreign_project.id
            }

          expect(response).to have_gitlab_http_status(:ok)
          expect(claim['deny']).to exclude('run_command')
        end
      end

      context 'when the requested namespace differs from the executed workflow namespace' do
        let_it_be(:permissive_group) { create(:group, developers: user) }
        let_it_be(:governed_workflow) do
          create(:duo_workflows_workflow, user: user, project: project, environment: :web)
        end

        before do
          create(:ai_tool_rule, namespace: group, tool_name: 'list_issues', web_access: :deny)
        end

        subject(:get_response) do
          get api(path, user),
            headers: workhorse_headers,
            params: { workflow_id: governed_workflow.id, root_namespace_id: permissive_group.id }
        end

        context 'when the workflow is scoped to a namespace rather than a project' do
          let_it_be(:namespace_workflow) do
            create(:duo_workflows_workflow, user: user, project: nil, namespace: group, environment: :web)
          end

          it "resolves governance from the workflow's namespace" do
            expect(::CloudConnector::Tokens).to receive(:get).with(
              hash_including(
                extra_claims: hash_including(
                  tool_access_policies: satisfy('denies list_issues') { |json|
                    ::Gitlab::Json::SafeParser.parse(json)['deny'].include?('list_issues')
                  }
                )
              )
            ).and_return('token')

            get api(path, user),
              headers: workhorse_headers,
              params: { workflow_id: namespace_workflow.id, root_namespace_id: permissive_group.id }

            expect(response).to have_gitlab_http_status(:ok)
          end
        end

        context 'when governance resolution fails' do
          before do
            allow_next_instance_of(::Ai::ToolRules::ResolutionService) do |service|
              allow(service).to receive(:execute).and_return(ServiceResponse.error(message: 'boom'))
            end
          end

          it 'refuses the connection rather than minting empty policies', :aggregate_failures do
            expect(::CloudConnector::Tokens).not_to receive(:get)
            allow(::Gitlab::ErrorTracking).to receive(:track_exception)

            get_response

            expect(response).to have_gitlab_http_status(:internal_server_error)
            expect(::Gitlab::ErrorTracking).to have_received(:track_exception)
              .with(instance_of(::Ai::ToolRules::ResolutionService::UnresolvedError))
          end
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

          get_response

          expect(response).to have_gitlab_http_status(:ok)
        end
      end

      context 'when the Knowledge Graph service is configured' do
        let(:orbit_tools) do
          %w[
            list_commands invoke_command query_graph get_graph_schema
            get_response_format get_orbit_skill get_orbit_context
          ]
        end

        before do
          stub_config(knowledge_graph: { 'enabled' => true })
          stub_licensed_features(orbit: true)
          create(:gitlab_subscription_add_on_purchase, :orbit_promo, :self_managed)
        end

        it 'includes orbit MCP server in the DWS config alongside gitlab' do
          get_response

          expect(response).to have_gitlab_http_status(:ok)

          mcp_servers = json_response['DuoWorkflow']['McpServers']

          expect(mcp_servers).to have_key('orbit')
          expect(mcp_servers['orbit']['Headers']).to eq({ "Authorization" => "Bearer oauth_token" })
          expect(mcp_servers['orbit']).not_to have_key('Tools')
          expect(mcp_servers['orbit']['PreApprovedTools']).to match_array(orbit_tools)

          expect(mcp_servers).to have_key('gitlab')
        end

        it 'includes prefixed orbit MCP pre-approved tools in the tool_access_policies allow list' do
          prefixed_orbit_tools = orbit_tools.map { |tool| "orbit_#{tool}" }

          expect(::CloudConnector::Tokens).to receive(:get).with(
            hash_including(
              extra_claims: hash_including(
                tool_access_policies: satisfy('allows the prefixed orbit MCP tools') { |json|
                  (prefixed_orbit_tools - ::Gitlab::Json::SafeParser.parse(json)['allow']).empty?
                }
              )
            )
          ).and_return('token')

          get_response

          expect(response).to have_gitlab_http_status(:ok)
        end
      end

      context 'when duo_agentic_chat_prefer_mcp_tools feature flag is enabled for root namespace' do
        before do
          stub_feature_flags(duo_agentic_chat_prefer_mcp_tools: group)
        end

        it 'includes duo_agentic_chat_prefer_mcp_tools in x-gitlab-enabled-feature-flags header' do
          get api(path, user), headers: workhorse_headers, params: { root_namespace_id: group.id }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']['x-gitlab-enabled-feature-flags'])
            .to include('duo_agentic_chat_prefer_mcp_tools')
        end
      end

      context 'when duo_agentic_chat_prefer_mcp_tools feature flag is disabled for root namespace' do
        before do
          stub_feature_flags(duo_agentic_chat_prefer_mcp_tools: false)
        end

        it 'does not include duo_agentic_chat_prefer_mcp_tools in x-gitlab-enabled-feature-flags header' do
          get api(path, user), headers: workhorse_headers, params: { root_namespace_id: group.id }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']['x-gitlab-enabled-feature-flags'])
            .not_to include('duo_agentic_chat_prefer_mcp_tools')
        end
      end

      context 'with the duo_workflow_target_tool_governance feature flag' do
        let_it_be(:other_group) { create(:group, developers: user) }
        let_it_be(:namespace_workflow) do
          create(:duo_workflows_workflow, user: user, project: nil, namespace: group, environment: :web)
        end

        let(:pushed_flags) { json_response['DuoWorkflow']['Service']['Headers']['x-gitlab-enabled-feature-flags'] }

        def get_session_config(params)
          get api(path, user), headers: workhorse_headers, params: params

          expect(response).to have_gitlab_http_status(:ok)
        end

        it 'is pushed when enabled for the top-level group of the session' do
          stub_feature_flags(duo_workflow_target_tool_governance: group)

          get_session_config(workflow_id: namespace_workflow.id, root_namespace_id: other_group.id)

          expect(pushed_flags).to include('duo_workflow_target_tool_governance')
        end

        it 'is not pushed when enabled only for the requested namespace of an existing session' do
          stub_feature_flags(duo_workflow_target_tool_governance: other_group)

          get_session_config(workflow_id: namespace_workflow.id, root_namespace_id: other_group.id)

          expect(pushed_flags).not_to include('duo_workflow_target_tool_governance')
        end

        it 'is pushed for the requested namespace before the session exists' do
          stub_feature_flags(duo_workflow_target_tool_governance: group)

          get_session_config(root_namespace_id: group.id)

          expect(pushed_flags).to include('duo_workflow_target_tool_governance')
        end

        it 'is not pushed when disabled' do
          stub_feature_flags(duo_workflow_target_tool_governance: false)

          get_session_config(workflow_id: namespace_workflow.id, root_namespace_id: group.id)

          expect(pushed_flags).not_to include('duo_workflow_target_tool_governance')
        end
      end

      context 'when software_development_flow_registry feature flag is enabled for user' do
        before do
          stub_feature_flags(software_development_flow_registry: user)
        end

        it 'includes software_development_flow_registry in x-gitlab-enabled-feature-flags header' do
          get api(path, user), headers: workhorse_headers

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']['x-gitlab-enabled-feature-flags'])
            .to include('software_development_flow_registry')
        end
      end

      context 'when software_development_flow_registry feature flag is disabled' do
        before do
          stub_feature_flags(software_development_flow_registry: false)
        end

        it 'does not include software_development_flow_registry in x-gitlab-enabled-feature-flags header' do
          get api(path, user), headers: workhorse_headers

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']['x-gitlab-enabled-feature-flags'])
            .not_to include('software_development_flow_registry')
        end
      end

      # Intelligent model routing is being trialled on the Duo Developer flow only, so
      # the flag has to reach that flow and no other. The exclusion cases also assert on
      # a flag push_feature_flags always sends, so a passing negative means the flag was
      # really left out rather than the header never having been populated.
      describe 'pushing duo_developer_model_routing' do
        let(:control_flag) { 'software_development_flow_registry' }
        let(:feature_setting_name) { nil }

        let(:request_headers) do
          if feature_setting_name
            workhorse_headers.merge('X-Gitlab-Agent-Platform-Feature-Setting-Name' => feature_setting_name)
          else
            workhorse_headers
          end
        end

        # The header is a single comma-joined string, so splitting it matches whole flag
        # names rather than substrings of longer ones.
        subject(:pushed_flags) do
          get api(path, user), headers: request_headers, params: { root_namespace_id: group.id }

          expect(response).to have_gitlab_http_status(:ok)

          json_response.dig('DuoWorkflow', 'Service', 'Headers', 'x-gitlab-enabled-feature-flags').to_s.split(',')
        end

        before do
          stub_feature_flags(control_flag.to_sym => true)
          stub_application_setting(instance_level_ai_beta_features_enabled: true, auto_model_routing_enabled: true)
        end

        context 'when the flag is enabled for the user' do
          before do
            stub_feature_flags(duo_developer_model_routing: user)
          end

          context 'when the session is for the duo_developer flow' do
            let(:feature_setting_name) { 'duo_developer' }

            it 'pushes the flag' do
              expect(pushed_flags).to include('duo_developer_model_routing')
            end

            context 'when Feature preview is off' do
              before do
                stub_application_setting(instance_level_ai_beta_features_enabled: false)
              end

              it 'does not push the flag' do
                expect(pushed_flags).to include(control_flag)
                expect(pushed_flags).not_to include('duo_developer_model_routing')
              end
            end

            context 'when Auto model routing is off' do
              before do
                stub_application_setting(auto_model_routing_enabled: false)
              end

              it 'does not push the flag' do
                expect(pushed_flags).to include(control_flag)
                expect(pushed_flags).not_to include('duo_developer_model_routing')
              end
            end
          end

          # Sending no feature header at all, which :ws resolves to agentic chat.
          context 'when the session is for agentic chat' do
            it 'does not push the flag' do
              expect(pushed_flags).to include(control_flag)
              expect(pushed_flags).not_to include('duo_developer_model_routing')
            end
          end

          context 'when the session is for another flow' do
            let(:feature_setting_name) { 'duo_agent_platform' }

            it 'does not push the flag' do
              expect(pushed_flags).to include(control_flag)
              expect(pushed_flags).not_to include('duo_developer_model_routing')
            end
          end
        end

        context 'when the flag is disabled' do
          let(:feature_setting_name) { 'duo_developer' }

          before do
            stub_feature_flags(duo_developer_model_routing: false)
          end

          it 'does not push the flag' do
            expect(pushed_flags).to include(control_flag)
            expect(pushed_flags).not_to include('duo_developer_model_routing')
          end
        end
      end

      # Without a workflow_id there is no workflow project, so the flag comes from the requested project.
      describe 'pushing ai_agent_tool_call_policies without a workflow_id' do
        let(:control_flag) { 'software_development_flow_registry' }
        let(:params) { { root_namespace_id: group.id, project_id: project.id } }

        subject(:pushed_flags) do
          get api(path, user), headers: workhorse_headers, params: params

          expect(response).to have_gitlab_http_status(:ok)

          json_response.dig('DuoWorkflow', 'Service', 'Headers', 'x-gitlab-enabled-feature-flags').to_s.split(',')
        end

        before do
          stub_feature_flags(control_flag.to_sym => true, ai_agent_tool_call_policies: true)
          allow(::Govern::PolicyEngine::ToolCallGate).to receive(:enabled_for?).and_return(true)
          allow(::Govern::PolicyEngine::PolicySet).to receive(:any?).and_return(true)
        end

        context 'when project_id names a readable project with a tool call policy' do
          before do
            stub_feature_flags(ai_agent_tool_call_policies: group)
          end

          it 'pushes the flag' do
            expect(pushed_flags).to include('ai_agent_tool_call_policies')
          end
        end

        context 'when project_id names a project outside the root namespace' do
          let_it_be(:foreign_group) { create(:group) }
          let_it_be(:foreign_project) { create(:project, group: foreign_group, maintainers: user) }

          let(:params) { { project_id: foreign_project.id } }

          it 'does not push the flag' do
            expect(pushed_flags).to include(control_flag)
            expect(pushed_flags).not_to include('ai_agent_tool_call_policies')
          end
        end

        # The user is a developer of the top-level group, so the project needs a root of its own.
        context 'when project_id names a project the user cannot read' do
          let_it_be(:unreadable_project) { create(:project, :private, group: create(:group, :private)) }

          let(:params) { { project_id: unreadable_project.id } }

          it 'does not push the flag' do
            expect(pushed_flags).to include(control_flag)
            expect(pushed_flags).not_to include('ai_agent_tool_call_policies')
          end
        end
      end

      context 'when the request token is already scoped for AI workflows' do
        let_it_be(:ai_workflow_scopes) do
          ::Gitlab::Auth::AI_WORKFLOW_SCOPES + [::Gitlab::Auth::MCP_SCOPE, :"user:#{user.id}"]
        end

        let_it_be(:already_scoped_token) do
          create(:oauth_access_token, user: user, scopes: ai_workflow_scopes)
        end

        before do
          # Reset the composite identity stub so already_scoped_for_ai_workflows? uses real behavior
          allow(::Gitlab::Auth::Identity).to receive(:resolve_composite_identity_actor).and_call_original
        end

        it 'uses the plaintext bearer token from the request, not the hashed DB value' do
          get api(path, oauth_access_token: already_scoped_token), headers: workhorse_headers

          expect(response).to have_gitlab_http_status(:ok)

          oauth_token_in_response = json_response['DuoWorkflow']['GitlabToken']

          # The token in the response must equal the plaintext bearer token that was
          # sent in the request, so that Workhorse can use it.
          expect(oauth_token_in_response).to eq(already_scoped_token.plaintext_token)

          # Guard: the hashed DB value must differ from the plaintext, otherwise this
          # test would not catch the bug.
          expect(already_scoped_token.token).not_to eq(already_scoped_token.plaintext_token)
        end
      end

      context 'for ServerCapabilities' do
        before do
          group.reload.namespace_settings.update!(duo_auto_mode_enabled: false)
        end

        context 'for the mailbox capability', :aggregate_failures do
          let_it_be(:session) { create(:duo_workflows_workflow, user: user, project: project) }
          let(:params) { { project_id: project.id, workflow_id: session.id } }

          def server_capabilities
            get api(path, user), headers: workhorse_headers, params: params

            expect(response).to have_gitlab_http_status(:ok)
            json_response['DuoWorkflow']['ServerCapabilities']
          end

          def events_queries
            ActiveRecord::QueryRecorder.new do
              get api(path, user), headers: workhorse_headers, params: params
            end.log.grep(/duo_workflows_events/)
          end

          before do
            allow(::Gitlab::CurrentSettings).to receive(:search_using_elasticsearch?).and_return(false)
          end

          %i[queued consumed returned].each do |status|
            it "is declared for a session with a #{status} mailbox message" do
              create(:duo_workflows_event, :mailbox_message, workflow: session, project: project, event_status: status)

              expect(server_capabilities).to include('mailbox')
            end
          end

          it 'is declared for a namespace-level session with a mailbox message' do
            namespace_session = create(:duo_workflows_workflow, user: user, project: nil, namespace: group,
              environment: :web)
            create(:duo_workflows_event, :mailbox_message, workflow: namespace_session, project: nil,
              namespace: group)
            params[:workflow_id] = namespace_session.id

            expect(server_capabilities).to include('mailbox')
          end

          it 'is not declared for a session without a mailbox message' do
            expect(server_capabilities).not_to include('mailbox')
          end

          it 'is not declared for a session that has only legacy events' do
            create(:duo_workflows_event, workflow: session, project: project)

            expect(server_capabilities).not_to include('mailbox')
          end

          it 'is not declared for the mailbox message of another session' do
            other_session = create(:duo_workflows_workflow, user: user, project: project)
            create(:duo_workflows_event, :mailbox_message, workflow: other_session, project: project)

            expect(server_capabilities).not_to include('mailbox')
          end

          it 'reads the events of the session one time' do
            create(:duo_workflows_event, :mailbox_message, workflow: session, project: project)
            get api(path, user), headers: workhorse_headers, params: params # warm up

            expect(events_queries.size).to eq(1)
          end

          context 'when the client names no session' do
            let(:params) { { project_id: project.id } }

            it 'is not declared, and reads no events' do
              create(:duo_workflows_event, :mailbox_message, workflow: session, project: project)

              expect(server_capabilities).not_to include('mailbox')
              expect(events_queries).to be_empty
            end
          end
        end

        context 'when advanced search is enabled for the project' do
          before do
            allow(::Gitlab::CurrentSettings).to receive(:search_using_elasticsearch?)
              .with(scope: project).and_return(true)
          end

          it 'returns advanced_search capability' do
            get api(path, user), headers: workhorse_headers, params: { project_id: project.id }

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response['DuoWorkflow']['ServerCapabilities']).to match_array(%w[job_trace_pagination
              advanced_search tool_call_approval_source incremental_checkpoints incremental_checkpoints_only
              idle_status_event])
          end
        end

        context 'when advanced search is disabled' do
          before do
            allow(::Gitlab::CurrentSettings).to receive(:search_using_elasticsearch?).and_return(false)
          end

          it 'returns only default Rails capabilities' do
            get api(path, user), headers: workhorse_headers, params: { project_id: project.id }

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response['DuoWorkflow']['ServerCapabilities']).to match_array(%w[job_trace_pagination
              tool_call_approval_source incremental_checkpoints incremental_checkpoints_only idle_status_event])
          end
        end

        context 'when namespace_id is provided instead of project_id' do
          before do
            allow(::Gitlab::CurrentSettings).to receive(:search_using_elasticsearch?)
                                                  .with(scope: group).and_return(true)
          end

          it 'checks advanced search for the namespace' do
            get api(path, user), headers: workhorse_headers, params: { namespace_id: group.id }

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response['DuoWorkflow']['ServerCapabilities']).to match_array(%w[job_trace_pagination
              advanced_search tool_call_approval_source incremental_checkpoints incremental_checkpoints_only
              idle_status_event])
          end
        end

        context 'when root_namespace_id is provided' do
          before do
            allow(::Gitlab::CurrentSettings).to receive(:search_using_elasticsearch?)
                                                  .with(scope: group).and_return(true)
          end

          it 'checks advanced search for the root namespace' do
            get api(path, user), headers: workhorse_headers, params: { root_namespace_id: group.id }

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response['DuoWorkflow']['ServerCapabilities']).to match_array(%w[job_trace_pagination
              advanced_search tool_call_approval_source incremental_checkpoints incremental_checkpoints_only
              idle_status_event])
          end
        end

        context 'when namespace is provided via header' do
          before do
            allow(::Gitlab::CurrentSettings).to receive(:search_using_elasticsearch?)
                                                  .with(scope: group).and_return(true)
          end

          it 'checks advanced search for the namespace from header' do
            get api(path, user), headers: workhorse_headers.merge('X-Gitlab-Namespace-Id' => group.id)

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response['DuoWorkflow']['ServerCapabilities']).to match_array(%w[job_trace_pagination
              advanced_search tool_call_approval_source incremental_checkpoints incremental_checkpoints_only
              idle_status_event])
          end
        end

        context 'when neither advanced_search nor DWS capabilities are present' do
          it 'returns only default Rails capabilities' do
            get api(path, user), headers: workhorse_headers, params: { project_id: project.id }

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response['DuoWorkflow']['ServerCapabilities']).to match_array(%w[job_trace_pagination
              tool_call_approval_source incremental_checkpoints incremental_checkpoints_only idle_status_event])
          end
        end

        context "when the session's service account connects, as its CI job does" do
          let(:job_workflow) do
            create(:duo_workflows_workflow, user: user, project: project, service_account: service_account)
          end

          it 'returns pull_ai_catalog_items capability' do
            get api(path, user), headers: workhorse_headers, params: { workflow_id: job_workflow.id }

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response['DuoWorkflow']['ServerCapabilities']).to include('pull_ai_catalog_items')
          end

          context 'when the owner connects with their own token' do
            before do
              allow(::Gitlab::Auth::Identity).to receive(:resolve_composite_identity_actor).and_call_original
            end

            it 'does not return pull_ai_catalog_items capability' do
              get api(path, user), headers: workhorse_headers, params: { workflow_id: job_workflow.id }

              expect(response).to have_gitlab_http_status(:ok)
              expect(json_response['DuoWorkflow']['ServerCapabilities']).not_to include('pull_ai_catalog_items')
            end
          end
        end
      end

      context 'when self-hosted DAP billing is enabled for the feature' do
        before do
          allow(Ai::SelfHostedDapBilling).to receive(:should_bill?).and_return(true)
          allow(::CloudConnector::Tokens).to receive(:cloud_connector_token).and_return('cloud_connector_token')
        end

        it 'populates CloudServiceForSelfHosted with Cloud Connector values' do
          get_response

          expect(response).to have_gitlab_http_status(:ok)

          cloud_service = json_response['DuoWorkflow']['CloudServiceForSelfHosted']
          expect(cloud_service['URI']).to eq(Gitlab::DuoWorkflow::Client.cloud_connected_url(user: user))
          expect(cloud_service['Headers']).to be_present
          expect(cloud_service['Headers']).to include('authorization' => "Bearer cloud_connector_token")
          expect(cloud_service['Secure']).to be(true)
        end

        it 'includes project and client type context in CloudServiceForSelfHosted headers' do
          get api(path, user),
            headers: workhorse_headers,
            params: { workflow_definition: 'chat', project_id: project.id, client_type: 'web' }

          expect(response).to have_gitlab_http_status(:ok)

          cloud_service = json_response['DuoWorkflow']['CloudServiceForSelfHosted']
          expect(cloud_service['Headers']).to include(
            'x-gitlab-project-id' => project.id.to_s,
            'x-gitlab-client-type' => 'web'
          )
        end

        context 'when the workflow is triggered by verification' do
          let_it_be(:workflow) do
            create(:duo_workflows_workflow, user: user, workflow_definition: 'chat', trigger_source: :verification)
          end

          subject(:get_response) do
            get api(path, user), headers: workhorse_headers,
              params: { workflow_definition: 'chat', workflow_id: workflow.id }
          end

          it 'omits CloudServiceForSelfHosted config' do
            get_response

            expect(response).to have_gitlab_http_status(:ok)

            cloud_service = json_response['DuoWorkflow']['CloudServiceForSelfHosted']
            expect(cloud_service).to be_nil
          end
        end
      end

      context 'when self-hosted DAP billing is disabled for the feature' do
        before do
          allow(Ai::SelfHostedDapBilling).to receive(:should_bill?).and_return(false)
        end

        it 'omits CloudServiceForSelfHosted config' do
          get_response

          expect(response).to have_gitlab_http_status(:ok)

          cloud_service = json_response['DuoWorkflow']['CloudServiceForSelfHosted']
          expect(cloud_service).to be_nil
        end
      end

      context 'for x-gitlab-extended-logging header' do
        context 'when enable_extended_logging? returns true' do
          before do
            allow(Gitlab::DuoWorkflow::Client).to receive(:enable_extended_logging?).and_return(true)
          end

          it 'sets x-gitlab-extended-logging to "true"' do
            get_response

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response['DuoWorkflow']['Service']['Headers']['x-gitlab-extended-logging']).to eq('true')
          end
        end

        context 'when enable_extended_logging? returns false' do
          before do
            allow(Gitlab::DuoWorkflow::Client).to receive(:enable_extended_logging?).and_return(false)
          end

          it 'sets x-gitlab-extended-logging to "false"' do
            get_response

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response['DuoWorkflow']['Service']['Headers']['x-gitlab-extended-logging']).to eq('false')
          end
        end

        it 'passes the most specific namespace to enable_extended_logging?' do
          expect(Gitlab::DuoWorkflow::Client).to receive(:enable_extended_logging?)
            .with(user, namespace: group)
            .and_return(false)

          get api(path, user), headers: workhorse_headers,
            params: { workflow_definition: 'chat', namespace_id: group.id }

          expect(response).to have_gitlab_http_status(:ok)
        end
      end

      context 'when workflow_definition is for agentic chat' do
        it 'includes MCP server configuration' do
          get api(path, user), headers: workhorse_headers, params: { workflow_definition: 'chat' }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['McpServers']).to be_present
          expect(json_response['DuoWorkflow']['Service']['Headers']['x-gitlab-enabled-mcp-server-tools']).to be_present
        end
      end

      context 'when workflow_definition is for a foundational agent' do
        it 'does not include MCP server configuration' do
          get api(path, user), headers: workhorse_headers, params: { workflow_definition: 'software_development' }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['McpServers']).to be_empty
          expect(json_response['DuoWorkflow']['Service']['Headers']['x-gitlab-enabled-mcp-server-tools']).to eq('')
        end
      end

      context 'when ai_catalog_item_version_id is provided' do
        let_it_be(:catalog_item_version) do
          create(:ai_catalog_item_version, definition: {
            'system_prompt' => 'You are a helpful assistant.',
            'tools' => [17, 6],
            'mcp_tools' => %w[search save_note]
          })
        end

        it 'resolves agent tool IDs and restricts MCP tools accordingly' do
          get api(path, user), headers: workhorse_headers, params: {
            workflow_definition: 'chat',
            ai_catalog_item_version_id: catalog_item_version.id
          }

          expect(response).to have_gitlab_http_status(:ok)

          mcp_servers = json_response['DuoWorkflow']['McpServers']
          expect(mcp_servers['gitlab']).to have_key('Tools')
          expect(mcp_servers['gitlab']['Tools']).to be_an(Array)
          expect(mcp_servers['gitlab']['PreApprovedTools']).to match_array(%w[get_issue search])
          expect(mcp_servers['gitlab']['PreApprovedTools']).to all(be_in(mcp_servers['gitlab']['Tools']))
        end

        context 'when mcp_tools selects a pre-consolidation alias tool name' do
          let_it_be(:alias_catalog_item_version) do
            create(:ai_catalog_item_version, definition: {
              'system_prompt' => 'You are a helpful assistant.',
              'tools' => [],
              'mcp_tools' => %w[create_workitem_note]
            })
          end

          it 'resolves the alias to save_note, the name the MCP server advertises' do
            get api(path, user), headers: workhorse_headers, params: {
              workflow_definition: 'chat',
              ai_catalog_item_version_id: alias_catalog_item_version.id
            }

            expect(response).to have_gitlab_http_status(:ok)

            mcp_servers = json_response['DuoWorkflow']['McpServers']
            expect(mcp_servers['gitlab']['Tools']).to contain_exactly('save_note')
          end
        end

        context 'when the version does not exist' do
          it 'falls back to default tool behavior' do
            get api(path, user), headers: workhorse_headers, params: {
              workflow_definition: 'chat',
              ai_catalog_item_version_id: non_existing_record_id
            }

            expect(response).to have_gitlab_http_status(:ok)

            # Falls back to default chat behavior (no Tools key)
            mcp_servers = json_response['DuoWorkflow']['McpServers']
            expect(mcp_servers['gitlab']).not_to have_key('Tools')
            expect(mcp_servers['gitlab']['PreApprovedTools']).to match_array(mcp_preapproved_tools)
          end
        end
      end

      context 'for MCP server block enforcement' do
        it 'builds the MCP config with the request namespace' do
          expect(::Ai::DuoWorkflows::McpConfigService).to receive(:new)
            .with(user, anything, hash_including(namespace: group))
            .and_call_original

          get api(path, user), headers: workhorse_headers, params: { workflow_definition: 'chat' }

          expect(response).to have_gitlab_http_status(:ok)
        end

        it 'prefers the project namespace when a project is in scope' do
          expect(::Ai::DuoWorkflows::McpConfigService).to receive(:new)
            .with(user, anything, hash_including(namespace: project.project_namespace))
            .and_call_original

          get api(path, user), headers: workhorse_headers,
            params: { workflow_definition: 'chat', project_id: project.id }

          expect(response).to have_gitlab_http_status(:ok)
        end

        it 'anchors enforcement to the root namespace when the header points at a foreign hierarchy' do
          foreign_group = create(:group, developers: user)

          expect(::Ai::DuoWorkflows::McpConfigService).to receive(:new)
            .with(user, anything, hash_including(namespace: group))
            .and_call_original

          get api(path, user),
            headers: workhorse_headers.merge('X-Gitlab-Namespace-Id' => foreign_group.id.to_s),
            params: { workflow_definition: 'chat', root_namespace_id: group.id }

          expect(response).to have_gitlab_http_status(:ok)
        end

        it 'keeps a header namespace that is inside the root hierarchy' do
          subgroup = create(:group, parent: group)

          expect(::Ai::DuoWorkflows::McpConfigService).to receive(:new)
            .with(user, anything, hash_including(namespace: subgroup))
            .and_call_original

          get api(path, user),
            headers: workhorse_headers.merge('X-Gitlab-Namespace-Id' => subgroup.id.to_s),
            params: { workflow_definition: 'chat', root_namespace_id: group.id }

          expect(response).to have_gitlab_http_status(:ok)
        end
      end

      context 'when workflow_id is provided for provider stickiness' do
        let(:stored_model) { 'claude_3' }
        let(:stored_metadata) { "{\"provider\":\"anthropic\",\"name\":\"#{stored_model}\"}" }
        let(:existing_workflow) do
          create(:duo_workflows_workflow, user: user, project: project,
            model_metadata_json: stored_metadata)
        end

        let(:default_model_refs) { [stored_model] }

        def stub_model_catalog(selectable:, defaults:)
          definitions = {
            'models' => selectable.map do |ref|
              { 'name' => ref, 'identifier' => ref, 'provider' => 'Anthropic' }
            end,
            'unit_primitives' => [
              {
                'feature_setting' => 'duo_agent_platform_agentic_chat',
                'default_model' => defaults.first,
                'default_models' => defaults,
                'selectable_models' => selectable,
                'beta_models' => []
              }
            ]
          }

          allow(Ai::ModelSelection::ModelDefinitions).to receive(:fetch).and_return(
            Ai::ModelSelection::ModelDefinitions.new(ServiceResponse.success(payload: definitions))
          )
        end

        before do
          stub_model_catalog(selectable: [stored_model], defaults: default_model_refs)
        end

        it 'reuses the stored model metadata from the workflow' do
          get api(path, user), headers: workhorse_headers,
            params: { workflow_id: existing_workflow.id }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
            'x-gitlab-agent-platform-model-metadata' => stored_metadata
          )
        end

        context 'when the stored model is no longer one the default balances across' do
          let(:default_model_refs) { %w[claude_sonnet_4_6] }

          it 'does not reuse the stored model metadata' do
            get api(path, user), headers: workhorse_headers,
              params: { workflow_id: existing_workflow.id }

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response['DuoWorkflow']['Service']['Headers']['x-gitlab-agent-platform-model-metadata'])
              .not_to eq(stored_metadata)
          end
        end

        context 'when the passed model is different from the stored model' do
          let(:new_model) { 'claude_sonnet_4_6' }

          before do
            stub_model_catalog(selectable: [stored_model, new_model], defaults: default_model_refs)
          end

          it 'sends the model the user selected' do
            get api(path, user), headers: workhorse_headers,
              params: { workflow_id: existing_workflow.id, user_selected_model_identifier: new_model }

            expect(response).to have_gitlab_http_status(:ok)
            expect(
              Gitlab::Json::SafeParser.parse(
                json_response['DuoWorkflow']['Service']['Headers']['x-gitlab-agent-platform-model-metadata']
              )
            ).to include('identifier' => new_model)
          end
        end

        context 'when the workflow has no stored model metadata' do
          let(:existing_workflow) do
            create(:duo_workflows_workflow, user: user, project: project,
              model_metadata_json: nil)
          end

          it 'falls back to the model metadata service' do
            get api(path, user), headers: workhorse_headers,
              params: { workflow_id: existing_workflow.id }

            expect(response).to have_gitlab_http_status(:ok)
          end
        end

        context 'when workflow_id does not belong to the current user' do
          let(:other_user) { create(:user, maintainer_of: project) }
          let(:other_workflow) do
            create(:duo_workflows_workflow, user: other_user, project: project,
              model_metadata_json: stored_metadata)
          end

          it 'returns not found' do
            get api(path, user), headers: workhorse_headers,
              params: { workflow_id: other_workflow.id }

            expect(response).to have_gitlab_http_status(:not_found)
          end
        end
      end

      it_behaves_like 'ServiceURI has the right value', false

      context 'when current_user is a composite identity user' do
        let_it_be(:service_account) { create(:service_account, composite_identity_enforced: true) }
        let_it_be(:scopes) { ::Gitlab::Auth::AI_WORKFLOW_SCOPES + ['api'] + ["user:#{user.id}"] }
        let_it_be(:oauth_access_token) do
          create(:oauth_access_token, resource_owner: service_account, scopes: scopes)
        end

        it 'generates a token using the correct service account' do
          expect(::Ai::DuoWorkflows::WorkflowContextGenerationService).to receive(:new).with(
            a_hash_including(service_account: have_attributes(id: service_account.id))
          ).and_call_original

          get api(path, oauth_access_token:), headers: workhorse_headers, params: { project_id: project.id }

          expect(response).to have_gitlab_http_status(:ok)
        end

        context 'and namespace is specified' do
          let_it_be(:group) { create(:group, :private) }
          let_it_be_with_refind(:project) { create(:project, :repository, group: group) }

          it 'is successful' do
            project.add_developer(service_account)
            group.add_developer(user)

            get api(path, oauth_access_token:), headers: workhorse_headers,
              params: { project_id: project.id, namespace_id: group.id, root_namespace_id: group.root_ancestor.id }

            expect(response).to have_gitlab_http_status(:ok)
          end
        end
      end

      context 'when project_id parameter is provided' do
        it 'includes x-gitlab-project-id header' do
          get api(path, user), headers: workhorse_headers, params: { project_id: project.id }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
            'x-gitlab-project-id' => project.id.to_s
          )
        end

        it 'sets x-gitlab-project-id header to nil when project_id is blank' do
          get api(path, user), headers: workhorse_headers, params: { project_id: '' }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']['x-gitlab-project-id']).to be_nil
        end
      end

      context 'when X-Gitlab-Language-Server-Version header is provided' do
        it 'includes x-gitlab-language-server-version header' do
          get api(path, user), headers: workhorse_headers.merge('X-Gitlab-Language-Server-Version': "8.22.0"),
            params: { project_id: project.id }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
            'x-gitlab-language-server-version' => "8.22.0"
          )
        end

        it 'does not include x-gitlab-language-server-version header when header is not provided' do
          get api(path, user), headers: workhorse_headers, params: { project_id: project.id }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']['x-gitlab-language-server-version']).to be_nil
        end
      end

      context 'for X-Gitlab-Client-Type header' do
        it 'sends x-gitlab-client-type gRPC header when http request have X-Gitlab-Client-Type header' do
          get api(path, user), headers: workhorse_headers.merge('X-Gitlab-Client-Type': "node-websocket"),
            params: { project_id: project.id }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
            'x-gitlab-client-type' => "node-websocket"
          )
        end

        it 'sends x-gitlab-client-type gRPC header when http request have client_type param' do
          get api(path, user), headers: workhorse_headers,
            params: { project_id: project.id, client_type: 'browser' }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
            'x-gitlab-client-type' => "browser"
          )
        end

        it 'falls back to the client resolved for the request when neither header nor param is provided' do
          chrome = 'Mozilla/5.0 (Macintosh) AppleWebKit/537.36 Chrome/129.0.0.0 Safari/537.36'

          get api(path, user), headers: workhorse_headers.merge('User-Agent' => chrome),
            params: { project_id: project.id }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
            'x-gitlab-client-type' => 'browser',
            'x-gitlab-client-name' => 'chrome'
          )
        end
      end

      context 'for X-Gitlab-Client-Name header' do
        it 'includes x-gitlab-client-name in DWS headers when header is provided' do
          get api(path, user), headers: workhorse_headers.merge('X-Gitlab-Client-Name': 'Duo CLI'),
            params: { project_id: project.id }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
            'x-gitlab-client-name' => 'Duo CLI'
          )
        end

        it 'does not include x-gitlab-client-name header when header is not provided' do
          get api(path, user), headers: workhorse_headers, params: { project_id: project.id }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']['x-gitlab-client-name']).to be_nil
        end
      end

      context 'for X-Gitlab-Client-Version header' do
        it 'includes x-gitlab-client-version in DWS headers when header is provided' do
          get api(path, user), headers: workhorse_headers.merge('X-Gitlab-Client-Version': '8.70.0'),
            params: { project_id: project.id }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
            'x-gitlab-client-version' => '8.70.0'
          )
        end

        it 'does not include x-gitlab-client-version header when header is not provided' do
          get api(path, user), headers: workhorse_headers, params: { project_id: project.id }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']['x-gitlab-client-version']).to be_nil
        end
      end

      context 'for X-Gitlab-Tracking-Context header' do
        let(:tracking_context) { '{"distribution":"npm","execution_environment":"CI"}' }

        it 'includes x-gitlab-tracking-context in DWS headers when header is provided' do
          get api(path, user), headers: workhorse_headers.merge('X-Gitlab-Tracking-Context': tracking_context),
            params: { project_id: project.id }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
            'x-gitlab-tracking-context' => tracking_context
          )
        end

        it 'does not include x-gitlab-tracking-context header when header is not provided' do
          get api(path, user), headers: workhorse_headers, params: { project_id: project.id }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']['x-gitlab-tracking-context']).to be_nil
        end
      end

      context 'for LockConcurrentFlow' do
        using RSpec::Parameterized::TableSyntax

        where(:client_type) do
          [nil, 'browser', 'node-websocket']
        end

        with_them do
          it 'enables locking regardless of the client type' do
            get api(path, user), headers: workhorse_headers,
              params: { project_id: project.id, client_type: client_type }.compact

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response['DuoWorkflow']['LockConcurrentFlow']).to be(true)
          end
        end
      end

      context 'for TimeoutHTTPRequests' do
        context 'when timeout_dap_http_requests_in_workhorse FF is enabled' do
          before do
            stub_feature_flags(timeout_dap_http_requests_in_workhorse: true)
          end

          it 'enables HTTP request timeouts' do
            get api(path, user), headers: workhorse_headers,
              params: { project_id: project.id }.compact

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response['DuoWorkflow']['TimeoutHTTPRequests']).to be(true)
          end
        end

        context 'when timeout_dap_http_requests_in_workhorse FF is disabled' do
          before do
            stub_feature_flags(timeout_dap_http_requests_in_workhorse: false)
          end

          it 'sets TimeoutHTTPRequests to false' do
            get api(path, user), headers: workhorse_headers,
              params: { project_id: project.id }.compact

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response['DuoWorkflow']['TimeoutHTTPRequests']).to be(false)
          end
        end
      end

      context 'for MaxConcurrentActions' do
        context 'when duo_workflow_concurrent_actions_in_workhorse FF is enabled' do
          before do
            stub_feature_flags(duo_workflow_concurrent_actions_in_workhorse: user)
          end

          it 'allows concurrent actions' do
            get api(path, user), headers: workhorse_headers,
              params: { project_id: project.id }.compact

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response['DuoWorkflow']['MaxConcurrentActions']).to eq(8)
          end
        end

        context 'when duo_workflow_concurrent_actions_in_workhorse FF is disabled' do
          before do
            stub_feature_flags(duo_workflow_concurrent_actions_in_workhorse: false)
          end

          it 'runs actions one at a time' do
            get api(path, user), headers: workhorse_headers,
              params: { project_id: project.id }.compact

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response['DuoWorkflow']['MaxConcurrentActions']).to eq(1)
          end
        end
      end

      context 'when namespace_id parameter is provided' do
        it 'includes x-gitlab-namespace-id header' do
          get api(path, user), headers: workhorse_headers, params: { namespace_id: group.id }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
            'x-gitlab-namespace-id' => group.id.to_s
          )
        end

        it 'falls back to X-Gitlab-Namespace-Id header when namespace_id is blank' do
          get api(path, user), headers: workhorse_headers.merge('X-Gitlab-Namespace-Id' => group.id),
            params: { namespace_id: '' }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
            'x-gitlab-namespace-id' => group.id.to_s,
            'x-gitlab-root-namespace-id' => group.id.to_s
          )
        end
      end

      context 'when root_namespace_id parameter is provided' do
        it 'includes x-gitlab-root-namespace-id header and sets namespace-id to root' do
          get api(path, user), headers: workhorse_headers, params: { root_namespace_id: group.id }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
            'x-gitlab-root-namespace-id' => group.id.to_s,
            'x-gitlab-namespace-id' => group.id.to_s
          )
        end

        it 'uses default value when namespace is not found' do
          get api(path, user), headers: workhorse_headers, params: { root_namespace_id: 99999 }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
            'x-gitlab-root-namespace-id' => group.id.to_s,
            'x-gitlab-namespace-id' => group.id.to_s
          )
        end
      end

      context 'when both project_id and namespace_id parameters are provided' do
        it 'includes both x-gitlab-project-id and x-gitlab-namespace-id headers' do
          get api(path, user), headers: workhorse_headers, params: {
            project_id: project.id,
            namespace_id: group.id
          }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
            'x-gitlab-project-id' => project.id.to_s,
            'x-gitlab-namespace-id' => group.id.to_s
          )
        end
      end

      context 'when namespace is provided via X-Gitlab-Namespace-Id header' do
        it 'includes x-gitlab-namespace-id header in response' do
          get api(path, user), headers: workhorse_headers.merge('X-Gitlab-Namespace-Id' => group.id)

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
            'x-gitlab-namespace-id' => group.id.to_s
          )
        end
      end

      context 'when precedence of namespace parameters is tested' do
        let_it_be(:child_group) { create(:group, parent: group) }
        let_it_be(:auth_response) do
          Ai::UserAuthorizable::Response.new(allowed?: true, namespace_ids: [group.id, child_group.id])
        end

        it 'sets both root and namespace headers, with namespace_id taking precedence for x-gitlab-namespace-id' do
          get api(path, user), headers: workhorse_headers.merge('X-Gitlab-Namespace-Id' => child_group.id), params: {
            root_namespace_id: group.id,
            namespace_id: child_group.id
          }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
            'x-gitlab-root-namespace-id' => group.id.to_s,
            'x-gitlab-namespace-id' => child_group.id.to_s
          )
        end

        it 'uses namespace_id parameter over X-Gitlab-Namespace-Id header when root_namespace_id is not provided' do
          get api(path, user), headers: workhorse_headers.merge('X-Gitlab-Namespace-Id' => group.id), params: {
            namespace_id: child_group.id
          }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
            'x-gitlab-namespace-id' => child_group.id.to_s,
            'x-gitlab-root-namespace-id' => child_group.root_ancestor.id.to_s
          )
        end

        it 'falls back to X-Gitlab-Namespace-Id header when no namespace params are provided' do
          get api(path, user), headers: workhorse_headers.merge('X-Gitlab-Namespace-Id' => group.id)

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
            'x-gitlab-namespace-id' => group.id.to_s,
            'x-gitlab-root-namespace-id' => group.id.to_s
          )
        end

        it 'uses root_namespace_id for x-gitlab-namespace-id when only root_namespace_id is provided' do
          get api(path, user), headers: workhorse_headers.merge('X-Gitlab-Namespace-Id' => child_group.id), params: {
            root_namespace_id: group.id
          }

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
            'x-gitlab-root-namespace-id' => group.id.to_s,
            'x-gitlab-namespace-id' => group.id.to_s
          )
        end
      end

      context 'with namespace authorization and context validation' do
        let_it_be(:other_group) { create(:group) }
        let_it_be(:other_project) { create(:project, :repository, group: other_group) }
        let_it_be(:unauthorized_group) { create(:group, :private) }
        let_it_be(:parent_group_2) { create(:group) }
        let_it_be(:child_group_2) { create(:group, parent: parent_group_2) }
        let_it_be(:nested_project_2) { create(:project, :repository, group: child_group_2) }
        let_it_be(:parent_group_3) { create(:group) }
        let_it_be(:child_group_3) { create(:group, parent: parent_group_3) }
        let_it_be(:premium_group) { create(:group) }
        let_it_be(:basic_project) { create(:project, :repository, group: group) }

        before_all do
          other_group.add_developer(user)
          parent_group_2.add_developer(user)
          parent_group_3.add_developer(user)
          premium_group.add_guest(user)
        end

        context 'when namespace authorization is enforced' do
          context 'when user has no access to the namespace' do
            it 'returns 404 when namespace is provided via root_namespace_id' do
              get api(path, user), headers: workhorse_headers, params: {
                root_namespace_id: unauthorized_group.id
              }

              expect(response).to have_gitlab_http_status(:not_found)
              expect(json_response['message']).to eq('404 Namespace Not Found')
            end

            it 'returns 404 when namespace is provided via namespace_id' do
              get api(path, user), headers: workhorse_headers, params: {
                namespace_id: unauthorized_group.id
              }

              expect(response).to have_gitlab_http_status(:not_found)
              expect(json_response['message']).to eq('404 Namespace Not Found')
            end

            it 'returns 404 when namespace is provided via header' do
              get api(path, user), headers: workhorse_headers.merge(
                'X-Gitlab-Namespace-Id' => unauthorized_group.id
              )

              expect(response).to have_gitlab_http_status(:not_found)
              expect(json_response['message']).to eq('404 Namespace Not Found')
            end
          end

          context 'when user has access to the namespace' do
            it 'succeeds when accessing authorized namespace' do
              get api(path, user), headers: workhorse_headers, params: {
                root_namespace_id: group.id
              }

              expect(response).to have_gitlab_http_status(:ok)
              expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
                'x-gitlab-root-namespace-id' => group.id.to_s
              )
            end
          end
        end

        context 'when context validation is required' do
          context 'with project context' do
            context 'when namespace does not match project context' do
              it 'returns 403 forbidden when using mismatched namespace via root_namespace_id' do
                get api(path, user), headers: workhorse_headers, params: {
                  project_id: project.id,
                  root_namespace_id: other_group.id
                }

                expect(response).to have_gitlab_http_status(:forbidden)
                expect(json_response['message']).to eq('403 Forbidden - Namespace does not match project context')
              end

              it 'returns 403 forbidden when using mismatched namespace via header' do
                get api(path, user), headers: workhorse_headers.merge(
                  'X-Gitlab-Namespace-Id' => other_group.id
                ), params: {
                  project_id: project.id
                }

                expect(response).to have_gitlab_http_status(:forbidden)
                expect(json_response['message']).to eq('403 Forbidden - Namespace does not match project context')
              end

              it 'returns 403 forbidden when namespace_id does not match project' do
                get api(path, user), headers: workhorse_headers, params: {
                  project_id: project.id,
                  namespace_id: other_group.id
                }

                expect(response).to have_gitlab_http_status(:forbidden)
                expect(json_response['message']).to eq('403 Forbidden - Namespace does not match project context')
              end
            end

            context 'when namespace matches project context' do
              it 'succeeds when namespace matches project root namespace' do
                get api(path, user), headers: workhorse_headers, params: {
                  project_id: project.id,
                  root_namespace_id: group.id
                }

                expect(response).to have_gitlab_http_status(:ok)
                expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
                  'x-gitlab-project-id' => project.id.to_s,
                  'x-gitlab-root-namespace-id' => group.id.to_s
                )
              end
            end

            context 'with nested groups and projects' do
              before do
                allow_any_instance_of(User).to receive(:allowed_to_use).and_return( # rubocop:disable RSpec/AnyInstanceOf -- overriding top-level mock
                  Ai::UserAuthorizable::Response.new(
                    allowed?: true,
                    namespace_ids: [group.id, other_group.id, parent_group_2.id, child_group_2.id]
                  )
                )
              end

              it 'succeeds when using child group namespace with nested project' do
                get api(path, user), headers: workhorse_headers, params: {
                  project_id: nested_project_2.id,
                  namespace_id: child_group_2.id
                }

                expect(response).to have_gitlab_http_status(:ok)
              end

              it 'succeeds when using root namespace with nested project' do
                get api(path, user), headers: workhorse_headers, params: {
                  project_id: nested_project_2.id,
                  root_namespace_id: parent_group_2.id
                }

                expect(response).to have_gitlab_http_status(:ok)
                expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
                  'x-gitlab-project-id' => nested_project_2.id.to_s,
                  'x-gitlab-root-namespace-id' => parent_group_2.id.to_s
                )
              end

              it 'returns 403 when using wrong root namespace with nested project' do
                get api(path, user), headers: workhorse_headers, params: {
                  project_id: nested_project_2.id,
                  root_namespace_id: other_group.id
                }

                expect(response).to have_gitlab_http_status(:forbidden)
                expect(json_response['message']).to eq('403 Forbidden - Namespace does not match project context')
              end
            end
          end

          context 'with namespace context (no project)' do
            context 'when namespace does not match workflow context' do
              it 'returns 403 forbidden when root namespace does not match namespace context' do
                get api(path, user), headers: workhorse_headers, params: {
                  namespace_id: group.id,
                  root_namespace_id: other_group.id
                }

                expect(response).to have_gitlab_http_status(:forbidden)
                expect(json_response['message']).to eq('403 Forbidden - Namespace does not match workflow context')
              end
            end

            context 'when namespace matches workflow context' do
              it 'succeeds when namespace matches' do
                get api(path, user), headers: workhorse_headers, params: {
                  namespace_id: group.id,
                  root_namespace_id: group.id
                }

                expect(response).to have_gitlab_http_status(:ok)
                expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
                  'x-gitlab-namespace-id' => group.id.to_s,
                  'x-gitlab-root-namespace-id' => group.id.to_s
                )
              end
            end

            context 'with nested groups' do
              before do
                allow_any_instance_of(User).to receive(:allowed_to_use).and_return( # rubocop:disable RSpec/AnyInstanceOf -- overriding top-level mock
                  Ai::UserAuthorizable::Response.new(
                    allowed?: true,
                    namespace_ids: [group.id, other_group.id, parent_group_3.id, child_group_3.id]
                  )
                )
              end

              it 'succeeds when namespace matches child group root ancestor' do
                get api(path, user), headers: workhorse_headers, params: {
                  namespace_id: child_group_3.id,
                  root_namespace_id: parent_group_3.id
                }

                expect(response).to have_gitlab_http_status(:ok)
                expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
                  'x-gitlab-namespace-id' => child_group_3.id.to_s,
                  'x-gitlab-root-namespace-id' => parent_group_3.id.to_s
                )
              end

              it 'returns 403 when root namespace does not match child group ancestor' do
                get api(path, user), headers: workhorse_headers, params: {
                  namespace_id: child_group_3.id,
                  root_namespace_id: other_group.id
                }

                expect(response).to have_gitlab_http_status(:forbidden)
                expect(json_response['message']).to eq('403 Forbidden - Namespace does not match workflow context')
              end
            end
          end
        end

        context 'when context validation is NOT required (no project or namespace params)' do
          it 'uses the governing namespace' do
            get api(path, user), headers: workhorse_headers

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response['DuoWorkflow']['Service']['Headers']).to include(
              'x-gitlab-namespace-id' => group.id.to_s,
              'x-gitlab-root-namespace-id' => group.id.to_s
            )
          end

          context 'when the user has no governing namespace' do
            include_context 'with user governing namespace' do
              let(:governing_namespace) { nil }
            end

            it 'returns an error response' do
              get api(path, user), headers: workhorse_headers

              expect(response).to have_gitlab_http_status(:forbidden)
              expect(json_response['message']).to include('Missing default GitLab Duo namespace user preference')
            end
          end
        end

        context 'when the requested namespace has no governing namespace' do
          include_context 'with user governing namespace' do
            let(:governing_namespace) { nil }
          end

          subject(:get_with_namespace) do
            get api(path, user), headers: workhorse_headers, params: { root_namespace_id: other_group.id }
          end

          it 'rejects the session on SaaS', :aggregate_failures do
            stub_saas_features(gitlab_com_subscriptions: true)

            get_with_namespace

            expect(response).to have_gitlab_http_status(:forbidden)
            expect(json_response['message']).to include('Missing default GitLab Duo namespace user preference')
          end

          it 'allows the session on self-managed' do
            stub_saas_features(gitlab_com_subscriptions: false)

            get_with_namespace

            expect(response).to have_gitlab_http_status(:ok)
          end
        end

        context 'when the user is billed to another namespace on SaaS' do
          before do
            stub_saas_features(gitlab_com_subscriptions: true)
          end

          it 'attributes the session to the governing namespace', :aggregate_failures do
            get api(path, user), headers: workhorse_headers, params: { root_namespace_id: other_group.id }

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response['DuoWorkflow']['Service']['Headers']['x-gitlab-root-namespace-id'])
              .to eq(group.id.to_s)
          end
        end

        context 'with security edge cases' do
          context 'when attempting to escalate privileges' do
            it 'blocks attempt to use premium namespace with basic project' do
              get api(path, user), headers: workhorse_headers, params: {
                project_id: basic_project.id,
                root_namespace_id: premium_group.id
              }

              expect(response).to have_gitlab_http_status(:forbidden)
              expect(json_response['message']).to eq('403 Forbidden - Namespace does not match project context')
            end

            it 'blocks attempt to inject namespace via header with project context' do
              get api(path, user), headers: workhorse_headers.merge(
                'X-Gitlab-Namespace-Id' => premium_group.id
              ), params: {
                project_id: basic_project.id
              }

              expect(response).to have_gitlab_http_status(:forbidden)
              expect(json_response['message']).to eq('403 Forbidden - Namespace does not match project context')
            end
          end

          context 'with multiple conflicting namespace sources' do
            it 'validates against the effective namespace when namespace_id conflicts with header' do
              get api(path, user), headers: workhorse_headers.merge(
                'X-Gitlab-Namespace-Id' => group.id
              ), params: {
                project_id: project.id,
                namespace_id: other_group.id
              }

              expect(response).to have_gitlab_http_status(:forbidden)
              expect(json_response['message']).to eq('403 Forbidden - Namespace does not match project context')
            end

            it 'validates root_namespace_id against project context when both root and namespace_id provided' do
              get api(path, user), headers: workhorse_headers, params: {
                project_id: project.id,
                root_namespace_id: other_group.id,
                namespace_id: group.id
              }

              expect(response).to have_gitlab_http_status(:forbidden)
              expect(json_response['message']).to eq('403 Forbidden - Namespace does not match project context')
            end
          end
        end
      end

      context 'for self hosted duo agent platform' do
        let_it_be(:self_hosted_model) do
          create(:ai_self_hosted_model, model: :claude_3, identifier: 'claude-3-7-sonnet-20250219')
        end

        let_it_be_with_refind(:duo_agent_platform_setting) do
          create(:ai_feature_setting, :duo_agent_platform_agentic_chat, self_hosted_model: self_hosted_model)
        end

        before do
          stub_saas_features(gitlab_com_subscriptions: false)
        end

        it 'includes model metadata headers in the response' do
          get_response

          expect(response).to have_gitlab_http_status(:ok)

          headers = json_response['DuoWorkflow']['Service']['Headers']
          expect(headers).to include(
            'x-gitlab-unidirectional-streaming' => 'enabled',
            'x-gitlab-agent-platform-model-metadata' => be_a(String)
          )

          metadata = ::Gitlab::Json::SafeParser.parse(headers['x-gitlab-agent-platform-model-metadata'])
          expect(metadata).to include(
            'provider' => 'openai',
            'name' => 'claude_3',
            'identifier' => self_hosted_model.identifier,
            'api_key' => self_hosted_model.api_token,
            'endpoint' => self_hosted_model.endpoint
          )
        end

        it 'sets x-gitlab-self-hosted-dap-billing-enabled header to true when billing should occur' do
          allow(Ai::SelfHostedDapBilling).to receive(:should_bill?)
            .with(duo_agent_platform_setting).and_return(true)

          get_response

          expect(response).to have_gitlab_http_status(:ok)

          headers = json_response['DuoWorkflow']['Service']['Headers']
          expect(headers).to include(
            'x-gitlab-self-hosted-dap-billing-enabled' => 'true'
          )
        end

        it 'sets x-gitlab-self-hosted-dap-billing-enabled header to false when billing should not occur' do
          allow(Ai::SelfHostedDapBilling).to receive(:should_bill?)
            .with(duo_agent_platform_setting).and_return(false)

          get_response

          expect(response).to have_gitlab_http_status(:ok)

          headers = json_response['DuoWorkflow']['Service']['Headers']
          expect(headers).to include(
            'x-gitlab-self-hosted-dap-billing-enabled' => 'false'
          )
        end

        context 'when the workflow is triggered by verification' do
          let_it_be(:workflow) do
            create(:duo_workflows_workflow, user: user, workflow_definition: 'chat', trigger_source: :verification)
          end

          subject(:get_response) do
            get api(path, user), headers: workhorse_headers,
              params: { workflow_definition: 'chat', workflow_id: workflow.id }
          end

          before do
            allow(Ai::SelfHostedDapBilling).to receive(:should_bill?)
              .with(duo_agent_platform_setting).and_return(true)
          end

          it 'forces the billing header to false' do
            get_response

            expect(response).to have_gitlab_http_status(:ok)

            headers = json_response['DuoWorkflow']['Service']['Headers']
            expect(headers).to include('x-gitlab-self-hosted-dap-billing-enabled' => 'false')
          end
        end

        it 'creates ModelMetadata with the correct feature setting' do
          expect(::Gitlab::Llm::AiGateway::AgentPlatform::ModelMetadata).to receive(:new)
            .with(feature_setting: duo_agent_platform_setting, user: user, effort: nil, log: true)
            .and_call_original

          get api(path, user), headers: workhorse_headers
        end

        context 'when the user selected an effort level' do
          def model_metadata_header(effort)
            get api(path, user), headers: workhorse_headers, params: { user_selected_effort: effort }

            expect(response).to have_gitlab_http_status(:ok)

            ::Gitlab::Json::SafeParser.parse(
              json_response['DuoWorkflow']['Service']['Headers']['x-gitlab-agent-platform-model-metadata']
            )
          end

          it 'sends the level in the model metadata' do
            expect(model_metadata_header('high')).to include('effort' => 'high')
          end

          it 'drops a value that is not a provider level name' do
            expect(model_metadata_header('High!')).not_to have_key('effort')
          end

          context 'when the duo_chat_effort_selection flag is disabled' do
            before do
              stub_feature_flags(duo_chat_effort_selection: false)
            end

            it 'ignores the level' do
              expect(model_metadata_header('high')).not_to have_key('effort')
            end
          end
        end

        it_behaves_like 'ServiceURI has the right value', true

        context 'when feature setting is disabled' do
          subject(:get_response) do
            duo_agent_platform_setting.update!(provider: :disabled)

            get api(path, user), headers: workhorse_headers
          end

          it 'refuses the connection and names the disabled feature', :aggregate_failures do
            get_response

            expect(response).to have_gitlab_http_status(:forbidden)
            expect(json_response['message']).to include('The "Agentic Chat" feature is not turned on')
          end

          it 'refuses it on an offline cloud license too', :aggregate_failures do
            license = build_stubbed(:license)
            allow(license).to receive(:offline_cloud_license?).and_return(true)
            allow(License).to receive(:current).and_return(license)

            get_response

            expect(response).to have_gitlab_http_status(:forbidden)
            expect(json_response['message']).to include('The "Agentic Chat" feature is not turned on')
          end
        end
      end

      context 'for model selection at instance level' do
        include_context 'with model selections fetch definition service side-effect context'

        let_it_be(:instance_setting) do
          create(:instance_model_selection_feature_setting,
            feature: :duo_agent_platform_agentic_chat,
            offered_model_ref: 'claude-3-7-sonnet-20250219')
        end

        # AI Gateway lists the pinned model for agentic chat, so Rails sends it as the identifier.
        let(:model_definitions) do
          {
            'models' => [],
            'unit_primitives' => [
              {
                'feature_setting' => 'duo_agent_platform_agentic_chat',
                'default_model' => 'claude_sonnet_4_20250514',
                'selectable_models' => %w[claude_sonnet_4_20250514 claude-3-7-sonnet-20250219]
              }
            ]
          }
        end

        before do
          stub_saas_features(gitlab_com_subscriptions: false)

          stub_request(:get, fetch_service_endpoint_url)
            .to_return(
              status: 200,
              body: model_definitions_response,
              headers: { 'Content-Type' => 'application/json' }
            )
        end

        it 'includes model metadata headers in the response' do
          get_response

          expect(response).to have_gitlab_http_status(:ok)

          headers = json_response['DuoWorkflow']['Service']['Headers']

          metadata = ::Gitlab::Json::SafeParser.parse(headers['x-gitlab-agent-platform-model-metadata'])
          expect(metadata).to include(
            'provider' => 'gitlab',
            'feature_setting' => 'duo_agent_platform_agentic_chat',
            'identifier' => 'claude-3-7-sonnet-20250219'
          )
        end

        it_behaves_like 'ServiceURI has the right value', false
      end

      context 'for model selection at namespace level', :saas, :saas_gitlab_com_subscriptions do
        include_context 'with model selections fetch definition service side-effect context'

        # CRITICAL FIX: Use a different variable name and add user access
        let_it_be(:model_selection_group) { create(:group) }

        before_all do
          model_selection_group.add_developer(user)
        end

        before do
          stub_request(:get, fetch_service_endpoint_url)
            .to_return(
              status: 200,
              body: model_definitions_response,
              headers: { 'Content-Type' => 'application/json' }
            )
        end

        it_behaves_like 'ServiceURI has the right value', false

        context 'when namespace params are provided' do
          context 'when a model selection setting exists' do
            let_it_be(:namespace_setting) do
              create(:ai_namespace_feature_setting,
                namespace: model_selection_group,
                feature: :duo_agent_platform_agentic_chat,
                offered_model_ref: 'claude_sonnet_3_7_20250219')
            end

            # AI Gateway lists the pinned model for agentic chat, so Rails sends it as the identifier.
            let(:model_definitions) do
              super().tap do |definitions|
                definitions['unit_primitives']
                  .find { |definition| definition['feature_setting'] == 'duo_agent_platform_agentic_chat' }
                  .fetch('selectable_models')
                  .push('claude_sonnet_3_7_20250219')
              end
            end

            context 'when provided as param[:root_namespace_id]' do
              subject(:get_response) do
                get api(path, user), headers: workhorse_headers, params: { root_namespace_id: model_selection_group.id }
              end

              it 'includes model metadata headers' do
                get_response

                expect(response).to have_gitlab_http_status(:ok)

                headers = json_response['DuoWorkflow']['Service']['Headers']
                expect(headers).to have_key('x-gitlab-agent-platform-model-metadata')

                metadata = ::Gitlab::Json::SafeParser.parse(headers['x-gitlab-agent-platform-model-metadata'])
                expect(metadata).to include(
                  'provider' => 'gitlab',
                  'feature_setting' => 'duo_agent_platform_agentic_chat',
                  'identifier' => 'claude_sonnet_3_7_20250219'
                )
              end

              it_behaves_like 'ServiceURI has the right value', false

              context 'when user_selected_model_identifier is provided' do
                context 'when a valid user_selected_model_identifier is provided' do
                  let(:user_selected_model_identifier) { 'claude_sonnet_4_20250514' }

                  subject(:get_response) do
                    get api(path, user), headers: workhorse_headers, params: {
                      root_namespace_id: model_selection_group.id,
                      user_selected_model_identifier: user_selected_model_identifier
                    }
                  end

                  it 'continues to use the namespace-level model selection' do
                    get_response

                    expect(response).to have_gitlab_http_status(:ok)

                    headers = json_response['DuoWorkflow']['Service']['Headers']
                    metadata = ::Gitlab::Json::SafeParser.parse(headers['x-gitlab-agent-platform-model-metadata'])
                    expect(metadata).to include(
                      'provider' => 'gitlab',
                      'feature_setting' => 'duo_agent_platform_agentic_chat',
                      'identifier' => 'claude_sonnet_3_7_20250219'
                    )
                  end

                  it_behaves_like 'ServiceURI has the right value', false
                end
              end
            end

            context 'when provided as header[X-Gitlab-Namespace-Id]' do
              subject(:get_response) do
                get api(path, user),
                  headers: workhorse_headers.merge('X-Gitlab-Namespace-Id' => model_selection_group.id)
              end

              it 'includes model metadata headers' do
                get_response

                expect(response).to have_gitlab_http_status(:ok)

                headers = json_response['DuoWorkflow']['Service']['Headers']
                metadata = ::Gitlab::Json::SafeParser.parse(headers['x-gitlab-agent-platform-model-metadata'])
                expect(metadata).to include(
                  'provider' => 'gitlab',
                  'feature_setting' => 'duo_agent_platform_agentic_chat',
                  'identifier' => 'claude_sonnet_3_7_20250219'
                )
              end

              it_behaves_like 'ServiceURI has the right value', false
            end
          end

          context 'when a model selection setting does not exist' do
            context 'when provided as param[:root_namespace_id]' do
              subject(:get_response) do
                get api(path, user), headers: workhorse_headers, params: { root_namespace_id: model_selection_group.id }
              end

              it 'includes model metadata headers with default model' do
                get_response

                expect(response).to have_gitlab_http_status(:ok)

                headers = json_response['DuoWorkflow']['Service']['Headers']

                metadata = ::Gitlab::Json::SafeParser.parse(headers['x-gitlab-agent-platform-model-metadata'])
                expect(metadata).to include(
                  'provider' => 'gitlab',
                  'feature_setting' => 'duo_agent_platform_agentic_chat',
                  'identifier' => nil
                )
              end

              it_behaves_like 'ServiceURI has the right value', false
            end

            context 'when a user_selected_model_identifier is provided' do
              subject(:get_response) do
                get api(path, user), headers: workhorse_headers, params: {
                  root_namespace_id: model_selection_group.id,
                  user_selected_model_identifier: user_selected_model_identifier
                }
              end

              context 'when a valid user_selected_model_identifier is provided' do
                let(:user_selected_model_identifier) { 'claude_sonnet_4_20250514' }

                it 'uses the user-selected model' do
                  get_response

                  expect(response).to have_gitlab_http_status(:ok)

                  headers = json_response['DuoWorkflow']['Service']['Headers']
                  metadata = ::Gitlab::Json::SafeParser.parse(headers['x-gitlab-agent-platform-model-metadata'])
                  expect(metadata).to include(
                    'provider' => 'gitlab',
                    'feature_setting' => 'duo_agent_platform_agentic_chat',
                    'identifier' => user_selected_model_identifier
                  )
                end

                it_behaves_like 'ServiceURI has the right value', false
              end

              context 'when an invalid user_selected_model_identifier is provided' do
                let(:user_selected_model_identifier) { 'invalid-model-for-duo-agent-platform' }

                it 'uses the default model' do
                  get_response

                  expect(response).to have_gitlab_http_status(:ok)

                  headers = json_response['DuoWorkflow']['Service']['Headers']
                  metadata = ::Gitlab::Json::SafeParser.parse(headers['x-gitlab-agent-platform-model-metadata'])
                  expect(metadata).to include(
                    'provider' => 'gitlab',
                    'feature_setting' => 'duo_agent_platform_agentic_chat',
                    'identifier' => nil
                  )
                end

                it_behaves_like 'ServiceURI has the right value', false
              end

              context 'when an empty user_selected_model_identifier is provided' do
                let(:user_selected_model_identifier) { '' }

                it 'uses the default model' do
                  get_response

                  expect(response).to have_gitlab_http_status(:ok)

                  headers = json_response['DuoWorkflow']['Service']['Headers']
                  metadata = ::Gitlab::Json::SafeParser.parse(headers['x-gitlab-agent-platform-model-metadata'])
                  expect(metadata).to include(
                    'provider' => 'gitlab',
                    'feature_setting' => 'duo_agent_platform_agentic_chat',
                    'identifier' => nil
                  )
                end

                it_behaves_like 'ServiceURI has the right value', false
              end

              context 'when the selected model requires purchased credits' do
                let(:user_selected_model_identifier) { 'claude_fable_5' }
                let(:model_definitions) do
                  {
                    'models' => [
                      { 'name' => 'Claude Sonnet 4.0', 'identifier' => 'claude_sonnet_4_20250514',
                        'requires_paid_credits' => false },
                      { 'name' => 'Claude Fable 5', 'identifier' => 'claude_fable_5',
                        'requires_paid_credits' => true }
                    ],
                    'unit_primitives' => [
                      {
                        'feature_setting' => 'duo_agent_platform_agentic_chat',
                        'default_model' => 'claude_sonnet_4_20250514',
                        'selectable_models' => %w[claude_sonnet_4_20250514 claude_fable_5],
                        'beta_models' => []
                      }
                    ]
                  }
                end

                context 'when the namespace is on a trial without purchased credits' do
                  before do
                    create(:gitlab_subscription, :active_trial, :ultimate_trial, namespace: model_selection_group)
                  end

                  it 'refuses the connection with a message the IDE and CLI can show' do
                    get_response

                    expect(response).to have_gitlab_http_status(:forbidden)
                    expect(json_response['message']).to eq('403 Forbidden - MODEL_REQUIRES_PAID_CREDITS: ' \
                      'The selected model requires ' \
                      'purchased GitLab Credits. Purchase credits or select a different model.')
                  end

                  it 'does not mint a token for the refused connection' do
                    expect(::Ai::DuoWorkflows::WorkflowContextGenerationService).not_to receive(:new)

                    get_response
                  end

                  it 'logs the blocked request' do
                    allow(Gitlab::AppLogger).to receive(:info)

                    expect(Gitlab::AppLogger).to receive(:info).with(
                      hash_including(
                        message: 'DuoAgentPlatform::CreditGatedModel',
                        error_code: 'MODEL_REQUIRES_PAID_CREDITS',
                        Labkit::Fields::GL_USER_ID => user.id,
                        Labkit::Fields::GL_ROOT_NAMESPACE_ID => model_selection_group.id,
                        model_identifier: user_selected_model_identifier,
                        feature_name: :duo_agent_platform_agentic_chat
                      )
                    )

                    get_response
                  end
                end

                context 'when the namespace is not on a trial' do
                  it 'uses the selected model' do
                    get_response

                    expect(response).to have_gitlab_http_status(:ok)

                    headers = json_response['DuoWorkflow']['Service']['Headers']
                    metadata = ::Gitlab::Json::SafeParser.parse(headers['x-gitlab-agent-platform-model-metadata'])
                    expect(metadata).to include('identifier' => user_selected_model_identifier)
                  end
                end
              end
            end
          end
        end
      end

      context 'for X-Gitlab-Agent-Platform-Feature-Setting-Name header', :saas do
        context 'when X-Gitlab-Agent-Platform-Feature-Setting-Name header is provided', :request_store do
          let(:custom_feature_name) { 'any_dap_feature' }

          before do
            ::Gitlab::Auth::Identity.link_from_scoped_user(service_account, user, context: :authentication)
          end

          it 'uses the header value as feature_name when calling DuoAgentPlatformModelMetadataService' do
            expect(::Ai::DuoWorkflows::DuoAgentPlatformModelMetadataService).to receive(:new).with(
              hash_including(feature_name: custom_feature_name.to_sym)
            ).and_call_original

            get api(path, user),
              headers: workhorse_headers.merge('X-Gitlab-Agent-Platform-Feature-Setting-Name' => custom_feature_name)
          end

          it 'uses the header value when calling FeatureSettingSelectionService' do
            expect(::Ai::FeatureSettingSelectionService).to receive(:new).with(
              user,
              custom_feature_name.to_sym,
              anything
            ).and_call_original

            get api(path, user), headers: workhorse_headers.merge(
              'X-Gitlab-Agent-Platform-Feature-Setting-Name' => custom_feature_name
            ), params: { root_namespace_id: group.id }
          end

          it 'uses a composite identity token' do
            expect_next_instance_of(::Ai::DuoWorkflows::WorkflowContextGenerationService) do |service|
              expect(service).to receive(:generate_oauth_token_with_composite_identity_support)
                .and_call_original

              expect(service).not_to receive(:generate_oauth_token)
            end

            get api(path, user), headers: workhorse_headers.merge(
              'X-Gitlab-Agent-Platform-Feature-Setting-Name' => custom_feature_name
            ), params: { root_namespace_id: group.id }
          end
        end

        context 'when X-Gitlab-Agent-Platform-Feature-Setting-Name header is missing' do
          let(:custom_feature_name) { 'duo_agent_platform' }

          it 'uses a regular non-composite identity token' do
            expect_next_instance_of(::Ai::DuoWorkflows::WorkflowContextGenerationService) do |service|
              expect(service).to receive(:generate_oauth_token)
                .and_call_original

              expect(service).not_to receive(:generate_oauth_token_with_composite_identity_support)
            end

            get api(path, user), headers: workhorse_headers.merge(
              'X-Gitlab-Agent-Platform-Feature-Setting-Name' => nil
            ), params: { root_namespace_id: group.id }
          end
        end

        context 'when X-Gitlab-Agent-Platform-Feature-Setting-Name header is not provided' do
          it 'defaults to agentic_chat_feature_name when calling DuoAgentPlatformModelMetadataService' do
            expect(::Ai::DuoWorkflows::DuoAgentPlatformModelMetadataService).to receive(:new).with(
              hash_including(feature_name: ::Ai::ModelSelection::FeaturesConfigurable.agentic_chat_feature_name)
            ).and_call_original

            get api(path, user), headers: workhorse_headers, params: { root_namespace_id: group.id }
          end

          it 'defaults to agentic_chat_feature_name when calling FeatureSettingSelectionService' do
            expect(::Ai::FeatureSettingSelectionService).to receive(:new).with(
              user,
              ::Ai::ModelSelection::FeaturesConfigurable.agentic_chat_feature_name,
              anything
            ).and_call_original

            get api(path, user), headers: workhorse_headers, params: { root_namespace_id: group.id }
          end

          it 'uses a regular non-composite identity token' do
            expect_next_instance_of(::Ai::DuoWorkflows::WorkflowContextGenerationService) do |service|
              expect(service).to receive(:generate_oauth_token)
                .and_call_original

              expect(service).not_to receive(:generate_oauth_token_with_composite_identity_support)
            end

            get api(path, user), headers: workhorse_headers, params: { root_namespace_id: group.id }
          end
        end
      end

      context 'for x-gitlab-model-prompt-cache-enabled at group-level' do
        it 'returns true in x-gitlab-model-prompt-cache-enabled header' do
          group.namespace_settings.update_column(:model_prompt_cache_enabled, true)

          get api(path, user), headers: workhorse_headers, params: { namespace_id: group.id }

          expect(
            json_response['DuoWorkflow']['Service']['Headers']['x-gitlab-model-prompt-cache-enabled']
          ).to eq('true')
        end

        it 'returns false in x-gitlab-model-prompt-cache-enabled header' do
          group.namespace_settings.update_column(:model_prompt_cache_enabled, false)

          get api(path, user), headers: workhorse_headers, params: { namespace_id: group.id }

          expect(
            json_response['DuoWorkflow']['Service']['Headers']['x-gitlab-model-prompt-cache-enabled']
          ).to eq('false')
        end
      end
    end

    context 'when CreateOauthAccessTokenService returns an error' do
      before do
        allow_next_instance_of(::Ai::DuoWorkflows::CreateOauthAccessTokenService) do |service|
          allow(service).to receive(:execute).and_return(
            ServiceResponse.error(message: 'Failed to generate OAuth token', http_status: :unauthorized) # rubocop:disable Gitlab/ServiceResponse -- Preserve the actual behavior of the service response.
          )
        end
      end

      it 'returns an error response' do
        get api(path, user), headers: workhorse_headers

        expect(response).to have_gitlab_http_status(:unauthorized)
        expect(json_response['message']).to eq('Failed to generate OAuth token')
      end
    end

    context 'when Workhorse header is missing' do
      it 'returns an error response' do
        get api(path, user)

        expect(response).to have_gitlab_http_status(:forbidden)
      end
    end

    context 'when authenticated with a token that has the ai_workflows scope' do
      it 'is allowed' do
        get api(path, oauth_access_token: ai_workflows_oauth_token), headers: workhorse_headers

        expect(response).to have_gitlab_http_status(:ok)
      end
    end

    describe 'ai_workflows scope path condition' do
      # Exact match against the configured relative URL root (any depth).
      let(:relative_url_root) { '' }
      let(:request_method) { :get }
      let(:condition) do
        allow(Gitlab.config.gitlab).to receive(:relative_url_root).and_return(relative_url_root)
        scope = described_class.allowed_scopes.find { |s| s.name == :ai_workflows && s.if }
        scope.if.call(
          instance_double(
            Rack::Request,
            get?: request_method == :get,
            post?: request_method == :post,
            path: request_path
          )
        )
      end

      context 'without a relative URL root' do
        let(:request_path) { '/api/v4/ai/duo_workflows/ws' }

        it 'grants the scope' do
          expect(condition).to be(true)
        end
      end

      context 'with a single-segment relative URL root' do
        let(:relative_url_root) { '/gitlab' }
        let(:request_path) { '/gitlab/api/v4/ai/duo_workflows/ws' }

        it 'grants the scope' do
          expect(condition).to be(true)
        end
      end

      context 'with a multi-segment relative URL root' do
        let(:relative_url_root) { '/gitlab/instance' }
        let(:request_path) { '/gitlab/instance/api/v4/ai/duo_workflows/ws' }

        it 'grants the scope' do
          expect(condition).to be(true)
        end
      end

      context 'for a foreign prefix that only ends with the endpoint path' do
        let(:request_path) { '/evil/api/v4/ai/duo_workflows/ws' }

        it 'does not grant the scope' do
          expect(condition).to be(false)
        end
      end

      context 'for the trace.jsonl endpoint' do
        let(:request_path) { '/api/v4/ai/duo_workflows/workflows/1/trace.jsonl' }

        it 'grants the scope' do
          expect(condition).to be(true)
        end
      end

      context 'for the trace.jsonl endpoint with a relative URL root' do
        let(:relative_url_root) { '/gitlab' }
        let(:request_path) { '/gitlab/api/v4/ai/duo_workflows/workflows/42/trace.jsonl' }

        it 'grants the scope' do
          expect(condition).to be(true)
        end
      end

      context 'for a path that only ends with trace.jsonl but has a foreign prefix' do
        let(:request_path) { '/evil/api/v4/ai/duo_workflows/workflows/1/trace.jsonl' }

        it 'does not grant the scope' do
          expect(condition).to be(false)
        end
      end

      context 'for a path that looks like trace.jsonl but has extra segments' do
        let(:request_path) { '/api/v4/ai/duo_workflows/workflows/1/trace.jsonl/extra' }

        it 'does not grant the scope' do
          expect(condition).to be(false)
        end
      end

      context 'for a non-GET request to trace.jsonl' do
        let(:request_method) { :post }
        let(:request_path) { '/api/v4/ai/duo_workflows/workflows/1/trace.jsonl' }

        it 'does not grant the scope' do
          expect(condition).to be(false)
        end
      end

      context 'for the execute endpoint' do
        let(:request_method) { :post }
        let(:request_path) { '/api/v4/ai/duo_workflows/workflows/1/execute' }

        it 'grants the scope' do
          expect(condition).to be(true)
        end
      end

      context 'for the execute endpoint with a relative URL root' do
        let(:request_method) { :post }
        let(:relative_url_root) { '/gitlab' }
        let(:request_path) { '/gitlab/api/v4/ai/duo_workflows/workflows/42/execute' }

        it 'grants the scope' do
          expect(condition).to be(true)
        end
      end

      context 'for a path that only ends with execute but has a foreign prefix' do
        let(:request_method) { :post }
        let(:request_path) { '/evil/api/v4/ai/duo_workflows/workflows/1/execute' }

        it 'does not grant the scope' do
          expect(condition).to be(false)
        end
      end

      context 'for a path that looks like execute but has extra segments' do
        let(:request_method) { :post }
        let(:request_path) { '/api/v4/ai/duo_workflows/workflows/1/execute/extra' }

        it 'does not grant the scope' do
          expect(condition).to be(false)
        end
      end

      context 'for a GET request to the execute endpoint' do
        let(:request_path) { '/api/v4/ai/duo_workflows/workflows/1/execute' }

        it 'does not grant the scope' do
          expect(condition).to be(false)
        end
      end

      context 'for a request that is neither GET nor POST' do
        let(:request_method) { :delete }
        let(:request_path) { '/api/v4/ai/duo_workflows/ws' }

        it 'does not grant the scope' do
          expect(condition).to be(false)
        end
      end
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'
require 'gitlab/duo_workflow_service'

RSpec.describe API::Ai::DuoWorkflows::Workflows, :with_current_organization, feature_category: :runner_execution do # rubocop:disable RSpec/SpecFilePathFormat -- split from workflows_spec.rb by endpoint
  include_context 'with Duo Workflows API setup'

  describe 'POST /ai/duo_workflows/direct_access' do
    let(:path) { '/ai/duo_workflows/direct_access' }

    let(:post_without_params) { post api(path, user) }
    let(:post_with_definition) { post api(path, user), params: { workflow_definition: workflow_definition } }

    let(:post_with_params) do
      post api(path, user), params: { workflow_definition: workflow_definition, root_namespace_id: namespace_id }
    end

    before do
      allow(Gitlab.config.duo_workflow).to receive(:service_url).and_return duo_workflow_service_url

      stub_config(duo_workflow: {
        service_url: duo_workflow_service_url,
        secure: true
      })
    end

    shared_context 'when tokens are generated' do
      let(:gitlab_rails_token_expires_at) { 2.hours.from_now.to_i }
      let(:duo_workflow_service_token_expires_at) { 1.hour.from_now.to_i }

      before do
        allow(::CloudConnector).to receive(:ai_headers).with(user, namespace_ids: anything, subject: anything)
          .and_return({ header_key: 'header_value' })
        allow_next_instance_of(::Gitlab::Tracking::StandardContext) do |context|
          allow(context).to receive(:gitlab_team_member?).and_return(false)
          allow(context).to receive(:gitlab_team_member?).with(user.id).and_return(true)
        end
        allow_next_instance_of(::Ai::DuoWorkflows::CreateOauthAccessTokenService) do |service|
          allow(service).to receive(:execute).and_return(
            ServiceResponse.success(payload: {
              oauth_access_token: instance_double(
                Doorkeeper::AccessToken,
                plaintext_token: 'oauth_token',
                expires_at: gitlab_rails_token_expires_at
              )
            })
          )
        end
        allow_next_instance_of(::Ai::DuoWorkflow::DuoWorkflowService::Client) do |client|
          allow(client).to receive(:generate_token).and_return(
            ServiceResponse.success(payload: { token: 'duo_workflow_token',
                                               expires_at: duo_workflow_service_token_expires_at })
          )
        end

        allow(::Gitlab::SubscriptionPortal::Client).to receive(:verify_usage_quota).and_return({ success: true })
      end
    end

    shared_context 'when usage quota check passes' do
      before do
        allow_next_instance_of(::Ai::UsageQuotaService) do |service|
          allow(service).to receive(:execute).and_return(ServiceResponse.success)
        end
      end
    end

    context 'when identity verification is required' do
      include_context 'when identity verification blocks the user'
      include_context 'when usage quota check passes'

      it 'refuses to issue a token and names identity verification', :aggregate_failures do
        post_without_params

        expect(response).to have_gitlab_http_status(:forbidden)
        expect(json_response['message']).to include('Identity verification is required')
      end
    end

    context 'when the Agents & flows feature is disabled' do
      include_context 'when usage quota check passes'

      before do
        create(:ai_feature_setting, feature: :duo_agent_platform, provider: :disabled)
      end

      [false, true].each do |offline|
        context "with #{offline ? 'an offline' : 'an online'} cloud license" do
          before do
            license_trait = offline ? :offline : :online
            license = build(:license, data: build(:gitlab_license, license_trait).export)
            allow(License).to receive(:current).and_return(license)
          end

          it 'refuses the request and names the disabled feature', :aggregate_failures do
            post_without_params

            expect(response).to have_gitlab_http_status(:bad_request)
            expect(json_response['message']).to include('The "Agents & flows" feature is not turned on')
          end
        end
      end
    end

    context 'when rate limited' do
      it 'returns api error' do
        allow(Gitlab::ApplicationRateLimiter).to receive(:throttled_request?).and_return(true)

        post_without_params

        expect(response).to have_gitlab_http_status(:too_many_requests)
        expect(response.headers)
          .to include(
            'Retry-After' => Gitlab::ApplicationRateLimiter.period_for(:duo_workflow_direct_access)
          )
      end
    end

    context 'when root_namespace_id params is not passed' do
      context 'when on SaaS', :saas_gitlab_com_subscriptions do
        before do
          allow_next_instance_of(::Ai::UsageQuotaService) do |service|
            allow(service).to receive(:execute).and_return(ServiceResponse.error(message: 'Namespace is required'))
          end
        end

        it 'returns error that root_namespace_id is required' do
          post_with_definition

          expect(response).to have_gitlab_http_status(:forbidden)
          expect(json_response['message']).to include('Namespace is required')
        end
      end

      context 'when on Self-managed instance' do
        include_context 'when tokens are generated'

        it 'successfully generates a direct access token' do
          post_with_definition

          expect(response).to have_gitlab_http_status(:created)
        end
      end
    end

    context 'when CreateOauthAccessTokenService returns error' do
      include_context 'when usage quota check passes'

      it 'returns api error' do
        expect_next_instance_of(::Ai::DuoWorkflows::CreateOauthAccessTokenService) do |service|
          expect(service).to receive(:execute).and_return(
            ServiceResponse.error(message: 'Duo workflow is not enabled for user', http_status: :forbidden) # rubocop:disable Gitlab/ServiceResponse -- Preserve the actual behavior of the service response.
          )
        end

        post_without_params

        expect(response).to have_gitlab_http_status(:forbidden)
      end
    end

    context 'when DuoWorkflowService returns error' do
      include_context 'when usage quota check passes'

      it 'returns api error' do
        expect_next_instance_of(::Ai::DuoWorkflow::DuoWorkflowService::Client) do |client|
          expect(client).to receive(:generate_token).and_return(
            ServiceResponse.error(message: "could not generate token")
          )
        end

        post_without_params

        expect(response).to have_gitlab_http_status(:bad_request)
      end
    end

    context 'when usage quota check fails' do
      before do
        allow_next_instance_of(::Ai::UsageQuotaService) do |service|
          allow(service).to receive(:execute).and_return(
            ServiceResponse.error(message: 'Usage quota exceeded', reason: :usage_quota_exceeded)
          )
        end
      end

      it 'returns error that root_namespace_id is required' do
        post_with_definition

        expect(response).to have_gitlab_http_status(:forbidden)
        expect(json_response['message']).to include('USAGE_QUOTA_EXCEEDED: Usage quota exceeded')
      end
    end

    context 'when usage billing is forbidden' do
      before do
        allow_next_instance_of(::Ai::UsageQuotaService) do |service|
          allow(service).to receive(:execute).and_return(
            ServiceResponse.error(message: 'Usage billing not available', reason: :usage_billing_forbidden)
          )
        end
      end

      it 'returns forbidden with usage billing forbidden message' do
        post_with_definition

        expect(response).to have_gitlab_http_status(:forbidden)
        expect(json_response['message']).to include('USAGE_BILLING_FORBIDDEN: Usage billing not available')
      end
    end

    context 'when namespace is missing from quota check' do
      it 'returns forbidden with actionable namespace missing message' do
        expect_next_instance_of(::Ai::UsageQuotaService) do |service|
          expect(service).to receive(:execute).and_return(
            ServiceResponse.error(message: 'Namespace is required', reason: :namespace_missing)
          )
        end

        post_with_definition

        expect(response).to have_gitlab_http_status(:forbidden)
        expect(json_response['message']).to include('default GitLab Duo namespace')
        expect(json_response['message']).to include('preferences')
      end
    end

    context 'when workflow_definition param is passed' do
      let(:workflow_definition) { "software_development" }

      it 'calls usage quota service with the user and the root namespace' do
        expect(::Ai::UsageQuotaService).to receive(:new)
          .with(user: user, namespace: group)

        post_with_definition
      end
    end

    context 'when success', :saas_gitlab_com_subscriptions do
      let(:namespace_id) { group.id }

      include_context 'when tokens are generated'

      it 'returns access payload' do
        stub_feature_flags(duo_workflow_extended_logging: false)

        post_with_params

        expect(response).to have_gitlab_http_status(:created)
        expect(json_response['gitlab_rails']['base_url']).to eq(Gitlab.config.gitlab.url)
        expect(json_response['gitlab_rails']['token']).to eq('oauth_token')
        expect(json_response['gitlab_rails']['token_expires_at']).to eq(gitlab_rails_token_expires_at)
        expect(json_response['duo_workflow_service']['base_url']).to eq("duo-workflow-service.example.com:50052")
        expect(json_response['duo_workflow_service']['token']).to eq('')
        expect(json_response['duo_workflow_service']['headers']['header_key']).to eq("header_value")
        expect(json_response['duo_workflow_service']['secure']).to be(true)
        expect(json_response['duo_workflow_service']['token_expires_at']).to eq(duo_workflow_service_token_expires_at)
        expect(json_response['workflow_metadata']['extended_logging']).to be(false)
        expect(json_response['workflow_metadata']['is_team_member']).to be(true)
        expect(json_response['workflow_metadata']['rootNamespaceId']).to eq(group.id.to_s)
      end

      it_behaves_like 'an endpoint with the AI users per IP limit' do
        subject { post_with_params }
      end

      it_behaves_like 'authorizing granular token permissions',
        :create_duo_workflow_direct_access_token do
        let(:boundary_object) { :user }
        let(:request) do
          post api(path, personal_access_token: pat),
            params: { workflow_definition: workflow_definition, root_namespace_id: namespace_id }
        end
      end

      context 'with internal AI usage pilot membership' do
        before do
          stub_feature_flags(internal_ai_usage: group)
        end

        it 'propagates internal_ai_usage without relying on token generation', :aggregate_failures do
          post_with_params

          expect(response).to have_gitlab_http_status(:created)
          expect(json_response['duo_workflow_service']['token']).to eq('')
          expect(json_response.dig('duo_workflow_service', 'headers', 'x-gitlab-enabled-feature-flags').split(','))
            .to include('internal_ai_usage')
        end

        context 'when the flag is disabled' do
          before do
            stub_feature_flags(internal_ai_usage: false)
          end

          it 'omits internal_ai_usage', :aggregate_failures do
            post_with_params

            expect(response).to have_gitlab_http_status(:created)
            expect(json_response.dig('duo_workflow_service', 'headers', 'x-gitlab-enabled-feature-flags').split(','))
              .not_to include('internal_ai_usage')
          end
        end

        context 'when another group is in the pilot' do
          before do
            stub_feature_flags(internal_ai_usage: create(:group))
          end

          it 'omits internal_ai_usage', :aggregate_failures do
            post_with_params

            expect(response).to have_gitlab_http_status(:created)
            expect(json_response.dig('duo_workflow_service', 'headers', 'x-gitlab-enabled-feature-flags').split(','))
              .not_to include('internal_ai_usage')
          end
        end
      end

      it 'passes the governed project id to the duo workflow service headers' do
        project_in_group = create(:project, group: group)
        project_in_group.add_developer(user)

        expect(Gitlab::AiGateway).to receive(:public_headers)
          .with(hash_including(project_id: project_in_group.id))
          .and_call_original

        post api(path, user), params: {
          workflow_definition: workflow_definition,
          root_namespace_id: namespace_id,
          project_id: project_in_group.id
        }

        expect(response).to have_gitlab_http_status(:created)
      end

      it 'passes a nil project id when no project is in scope' do
        expect(Gitlab::AiGateway).to receive(:public_headers)
          .with(hash_including(project_id: nil))
          .and_call_original

        post api(path, user), params: {
          workflow_definition: workflow_definition,
          root_namespace_id: namespace_id
        }

        expect(response).to have_gitlab_http_status(:created)
      end

      context 'when duo_workflow_extended_logging is disabled' do
        before do
          stub_feature_flags(duo_workflow_extended_logging: false)
        end

        it 'returns workflow_metadata.extended_logging: false' do
          post_without_params

          expect(response).to have_gitlab_http_status(:created)
          expect(json_response['workflow_metadata']['extended_logging']).to be(false)
        end

        context 'when namespace has ai_usage_data_collection_enabled' do
          before do
            group.update!(ai_usage_data_collection_enabled: true)
          end

          it 'returns workflow_metadata.extended_logging: true' do
            post_with_params

            expect(response).to have_gitlab_http_status(:created)
            expect(json_response['workflow_metadata']['extended_logging']).to be(true)
          end
        end
      end

      context 'when authenticated with a token that has the ai_workflows scope' do
        it 'is forbidden' do
          post api(path, oauth_access_token: ai_workflows_oauth_token)

          expect(response).to have_gitlab_http_status(:forbidden)
        end
      end

      context 'when organization is assigned' do
        before do
          allow(Current).to receive(:organization_assigned).and_return(true)
        end

        it 'includes organization_id in duo workflow service headers' do
          post_with_params

          expect(response).to have_gitlab_http_status(:created)
          expect(json_response['duo_workflow_service']['headers'])
            .to include('x-gitlab-organization-id' => current_organization.id.to_s)
        end
      end

      context 'when organization is not assigned' do
        before do
          allow(Current).to receive(:organization_assigned).and_return(false)
        end

        it 'does not include organization_id in duo workflow service headers' do
          post_with_params

          expect(response).to have_gitlab_http_status(:created)
          expect(json_response['duo_workflow_service']['headers'])
            .not_to have_key('x-gitlab-organization-id')
        end
      end

      context 'for server_capabilities' do
        before do
          group.reload.namespace_settings.update!(duo_auto_mode_enabled: false)
        end

        context 'when DWS returns empty capabilities' do
          before do
            allow_next_instance_of(::Ai::DuoWorkflow::DuoWorkflowService::Client) do |client|
              allow(client).to receive(:generate_token).and_return(
                ServiceResponse.success(payload: {
                  token: 'duo_workflow_token',
                  expires_at: 1.hour.from_now.to_i,
                  capabilities: []
                })
              )
            end
            allow(::Gitlab::CurrentSettings).to receive(:search_using_elasticsearch?).and_return(false)
          end

          it 'returns only default Rails capabilities' do
            post_with_params

            expect(response).to have_gitlab_http_status(:created)
            expect(json_response['server_capabilities'])
              .to match_array(
                %w[job_trace_pagination tool_call_approval_source incremental_checkpoints
                  incremental_checkpoints_only idle_status_event]
              )
          end

          context 'when advanced search is enabled' do
            before do
              allow(::Gitlab::CurrentSettings).to receive(:search_using_elasticsearch?)
                .with(scope: group).and_return(true)
            end

            it 'returns advanced_search and default Rails capabilities' do
              post_with_params

              expect(response).to have_gitlab_http_status(:created)
              expect(json_response['server_capabilities'])
                .to match_array(
                  %w[job_trace_pagination advanced_search tool_call_approval_source incremental_checkpoints
                    incremental_checkpoints_only idle_status_event]
                )
            end
          end

          context 'when dap_tool_image_input is enabled for the user' do
            before do
              stub_feature_flags(dap_tool_image_input: user)
            end

            it 'advertises image_response alongside default Rails capabilities' do
              post_with_params

              expect(response).to have_gitlab_http_status(:created)
              expect(json_response['server_capabilities'])
                .to match_array(
                  %w[job_trace_pagination image_response tool_call_approval_source incremental_checkpoints
                    incremental_checkpoints_only idle_status_event]
                )
            end
          end

          context 'when duo_file_access_policy is enabled for the user' do
            before do
              stub_feature_flags(duo_file_access_policy: user)
            end

            it 'advertises file_access_policy alongside default Rails capabilities' do
              post_with_params

              expect(response).to have_gitlab_http_status(:created)
              expect(json_response['server_capabilities'])
                .to match_array(
                  %w[job_trace_pagination tool_call_approval_source incremental_checkpoints
                    incremental_checkpoints_only idle_status_event file_access_policy]
                )
            end
          end

          context 'when Standard code review is available for the project' do
            let(:request_params) do
              { workflow_definition: workflow_definition, root_namespace_id: namespace_id, project_id: project.id }
            end

            let(:standard_available) { true }

            before do
              allow(::Gitlab::Duo::CodeReview).to receive(:standard_available?).and_return(false)
              allow(::Gitlab::Duo::CodeReview).to receive(:standard_available?)
                .with(project: project).and_return(standard_available)
            end

            it 'advertises checkout_code_review alongside default Rails capabilities' do
              post api(path, user), params: request_params

              expect(response).to have_gitlab_http_status(:created)
              expect(json_response['server_capabilities'])
                .to match_array(
                  %w[job_trace_pagination checkout_code_review tool_call_approval_source incremental_checkpoints
                    incremental_checkpoints_only idle_status_event]
                )
            end

            context 'when duo_cli_checkout_review is disabled' do
              before do
                stub_feature_flags(duo_cli_checkout_review: false)
              end

              it 'does not advertise checkout_code_review' do
                post api(path, user), params: request_params

                expect(response).to have_gitlab_http_status(:created)
                expect(json_response['server_capabilities']).not_to include('checkout_code_review')
              end
            end

            context 'when duo_cli_checkout_review is enabled only for the user' do
              before do
                stub_feature_flags(duo_cli_checkout_review: user)
              end

              it 'advertises checkout_code_review' do
                post api(path, user), params: request_params

                expect(response).to have_gitlab_http_status(:created)
                expect(json_response['server_capabilities']).to include('checkout_code_review')
              end
            end

            context 'when duo_cli_checkout_review is enabled only for another user' do
              before do
                stub_feature_flags(duo_cli_checkout_review: create(:user))
              end

              it 'does not advertise checkout_code_review' do
                post api(path, user), params: request_params

                expect(response).to have_gitlab_http_status(:created)
                expect(json_response['server_capabilities']).not_to include('checkout_code_review')
              end
            end

            context 'when Standard code review is unavailable for the project' do
              let(:standard_available) { false }

              it 'does not advertise checkout_code_review' do
                post api(path, user), params: request_params

                expect(response).to have_gitlab_http_status(:created)
                expect(json_response['server_capabilities']).not_to include('checkout_code_review')
              end
            end

            context 'when a tool rule denies the review tool in local sessions' do
              before do
                create(:ai_tool_rule, namespace: project.root_ancestor, tool_name: 'mcp__duo__review',
                  local_access: :deny)
              end

              it 'does not advertise checkout_code_review' do
                post api(path, user), params: request_params

                expect(response).to have_gitlab_http_status(:created)
                expect(json_response['server_capabilities']).not_to include('checkout_code_review')
              end
            end

            context 'when the paying group of the user denies the review tool in local sessions' do
              let_it_be(:paying_group) { create(:group) }

              include_context 'with user governing namespace' do
                let(:governing_namespace) { paying_group }
              end

              before do
                create(:ai_tool_rule, namespace: paying_group, tool_name: 'mcp__duo__review', local_access: :deny)
              end

              it 'does not advertise checkout_code_review' do
                post api(path, user), params: request_params

                expect(response).to have_gitlab_http_status(:created)
                expect(json_response['server_capabilities']).not_to include('checkout_code_review')
              end
            end

            context 'when the request has no project' do
              let(:request_params) { super().except(:project_id) }

              it 'does not advertise checkout_code_review' do
                post api(path, user), params: request_params

                expect(response).to have_gitlab_http_status(:created)
                expect(json_response['server_capabilities']).not_to include('checkout_code_review')
              end
            end
          end
        end

        context 'when DWS returns capabilities' do
          before do
            group.reload.namespace_settings.update!(tool_approval_for_session_enabled: true)
            allow_next_instance_of(::Ai::DuoWorkflow::DuoWorkflowService::Client) do |client|
              allow(client).to receive(:generate_token).and_return(
                ServiceResponse.success(payload: {
                  token: 'duo_workflow_token',
                  expires_at: 1.hour.from_now.to_i,
                  capabilities: %w[tool_call_approval tool_call_pattern_approval approve_for_session]
                })
              )
            end
            allow(::Gitlab::CurrentSettings).to receive(:search_using_elasticsearch?).and_return(false)
          end

          it 'returns union of Rails and DWS capabilities' do
            allow(::Gitlab::CurrentSettings).to receive(:search_using_elasticsearch?)
              .with(scope: group).and_return(true)

            post_with_params

            expect(response).to have_gitlab_http_status(:created)
            expect(json_response['server_capabilities']).to match_array(
              %w[job_trace_pagination advanced_search tool_call_approval tool_call_pattern_approval
                approve_for_session tool_call_approval_source incremental_checkpoints
                incremental_checkpoints_only idle_status_event]
            )
          end

          it 'returns DWS capabilities and default Rails capabilities' do
            post_with_params

            expect(response).to have_gitlab_http_status(:created)
            expect(json_response['server_capabilities']).to match_array(
              %w[job_trace_pagination tool_call_approval tool_call_pattern_approval approve_for_session
                tool_call_approval_source incremental_checkpoints incremental_checkpoints_only idle_status_event]
            )
          end
        end

        context 'when tool_approval_for_session is disabled' do
          before do
            allow_next_instance_of(::Ai::DuoWorkflow::DuoWorkflowService::Client) do |client|
              allow(client).to receive(:generate_token).and_return(
                ServiceResponse.success(payload: {
                  token: 'duo_workflow_token',
                  expires_at: 1.hour.from_now.to_i,
                  capabilities: %w[tool_call_approval tool_call_pattern_approval approve_for_session]
                })
              )
            end
            allow(::Gitlab::CurrentSettings).to receive(:search_using_elasticsearch?).and_return(false)
            group.reload.namespace_settings.update!(tool_approval_for_session_enabled: false)
          end

          it 'filters out tool_call_approval and tool_call_pattern_approval from capabilities' do
            post_with_params

            expect(response).to have_gitlab_http_status(:created)
            expect(json_response['server_capabilities'])
              .to match_array(
                %w[job_trace_pagination approve_for_session tool_call_approval_source incremental_checkpoints
                  incremental_checkpoints_only idle_status_event]
              )
          end
        end

        # clean_gitlab_redis_rate_limiting keeps this extra request from eating
        # the 50/min duo_workflow_direct_access budget for `user`.
        context 'when duo_auto_mode is enabled for the namespace', :clean_gitlab_redis_rate_limiting do
          before do
            allow_next_instance_of(::Ai::DuoWorkflow::DuoWorkflowService::Client) do |client|
              allow(client).to receive(:generate_token).and_return(
                ServiceResponse.success(payload: {
                  token: 'duo_workflow_token',
                  expires_at: 1.hour.from_now.to_i,
                  capabilities: []
                })
              )
            end
            allow(::Gitlab::CurrentSettings).to receive(:search_using_elasticsearch?).and_return(false)
            group.reload.namespace_settings.update!(duo_auto_mode_enabled: true)
          end

          it 'advertises duo_auto_mode alongside default Rails capabilities' do
            post_with_params

            expect(response).to have_gitlab_http_status(:created)
            expect(json_response['server_capabilities'])
              .to match_array(
                %w[job_trace_pagination duo_auto_mode tool_call_approval_source incremental_checkpoints
                  incremental_checkpoints_only idle_status_event]
              )
          end
        end

        context 'when the duo_auto_mode feature flag is disabled', :clean_gitlab_redis_rate_limiting do
          before do
            allow_next_instance_of(::Ai::DuoWorkflow::DuoWorkflowService::Client) do |client|
              allow(client).to receive(:generate_token).and_return(
                ServiceResponse.success(payload: {
                  token: 'duo_workflow_token',
                  expires_at: 1.hour.from_now.to_i,
                  capabilities: []
                })
              )
            end
            allow(::Gitlab::CurrentSettings).to receive(:search_using_elasticsearch?).and_return(false)
            stub_feature_flags(duo_auto_mode: false)
            group.reload.namespace_settings.update!(duo_auto_mode_enabled: true)
          end

          it 'does not advertise duo_auto_mode' do
            post_with_params

            expect(response).to have_gitlab_http_status(:created)
            expect(json_response['server_capabilities']).not_to include('duo_auto_mode')
          end
        end

        context 'when root_namespace has no namespace_settings' do
          before do
            allow_next_instance_of(::Ai::DuoWorkflow::DuoWorkflowService::Client) do |client|
              allow(client).to receive(:generate_token).and_return(
                ServiceResponse.success(payload: {
                  token: 'duo_workflow_token',
                  expires_at: 1.hour.from_now.to_i,
                  capabilities: %w[tool_call_approval tool_call_pattern_approval approve_for_session]
                })
              )
            end
            allow(::Gitlab::CurrentSettings).to receive(:search_using_elasticsearch?).and_return(false)
            NamespaceSetting.where(namespace_id: group.id).delete_all
          end

          it 'filters out tool_call_approval and tool_call_pattern_approval from capabilities' do
            post_with_params

            expect(response).to have_gitlab_http_status(:created)
            expect(json_response['server_capabilities'])
              .to match_array(
                %w[job_trace_pagination approve_for_session tool_call_approval_source incremental_checkpoints
                  incremental_checkpoints_only idle_status_event]
              )
          end
        end

        context 'when subgroup has tool_approval_for_session disabled while root is ON' do
          let_it_be_with_refind(:subgroup) { create(:group, parent: group) }

          before_all do
            subgroup.add_maintainer(user)
          end

          before do
            group.reload.namespace_settings.update!(tool_approval_for_session_enabled: true)
            allow_next_instance_of(::Ai::DuoWorkflow::DuoWorkflowService::Client) do |client|
              allow(client).to receive(:generate_token).and_return(
                ServiceResponse.success(payload: {
                  token: 'duo_workflow_token',
                  expires_at: 1.hour.from_now.to_i,
                  capabilities: %w[tool_call_approval tool_call_pattern_approval approve_for_session]
                })
              )
            end
            allow(::Gitlab::CurrentSettings).to receive(:search_using_elasticsearch?).and_return(false)
            subgroup.namespace_settings.update!(tool_approval_for_session_enabled: false)
          end

          it 'filters out tool_call_approval and tool_call_pattern_approval because subgroup setting is OFF' do
            post api(path, user),
              params: { workflow_definition: workflow_definition, root_namespace_id: group.id },
              headers: { 'X-Gitlab-Namespace-Id' => subgroup.id.to_s }

            expect(response).to have_gitlab_http_status(:created)
            expect(json_response['server_capabilities'])
              .to match_array(
                %w[job_trace_pagination approve_for_session tool_call_approval_source incremental_checkpoints
                  incremental_checkpoints_only idle_status_event]
              )
          end
        end

        context 'when subgroup inherits tool_approval_for_session from root (nil value)' do
          let(:inheriting_subgroup) { create(:group, parent: group) }

          before do
            group.reload.namespace_settings.update!(tool_approval_for_session_enabled: true)
            inheriting_subgroup.add_maintainer(user)
            allow_next_instance_of(::Ai::DuoWorkflow::DuoWorkflowService::Client) do |client|
              allow(client).to receive(:generate_token).and_return(
                ServiceResponse.success(payload: {
                  token: 'duo_workflow_token',
                  expires_at: 1.hour.from_now.to_i,
                  capabilities: %w[tool_call_approval tool_call_pattern_approval approve_for_session]
                })
              )
            end
            allow(::Gitlab::CurrentSettings).to receive(:search_using_elasticsearch?).and_return(false)
          end

          it 'includes tool_call_approval and tool_call_pattern_approval because subgroup inherits from root' do
            post api(path, user),
              params: { workflow_definition: workflow_definition, root_namespace_id: group.id },
              headers: { 'X-Gitlab-Namespace-Id' => inheriting_subgroup.id.to_s }

            expect(response).to have_gitlab_http_status(:created)
            expect(json_response['server_capabilities']).to include('tool_call_approval', 'tool_call_pattern_approval')
          end
        end

        context 'when namespace_id header references a namespace user cannot access' do
          let(:inaccessible_subgroup) { create(:group, :private) }

          before do
            group.reload.namespace_settings.update!(tool_approval_for_session_enabled: true)
            # User is NOT a member of inaccessible_subgroup
            allow_next_instance_of(::Ai::DuoWorkflow::DuoWorkflowService::Client) do |client|
              allow(client).to receive(:generate_token).and_return(
                ServiceResponse.success(payload: {
                  token: 'duo_workflow_token',
                  expires_at: 1.hour.from_now.to_i,
                  capabilities: %w[tool_call_approval tool_call_pattern_approval approve_for_session]
                })
              )
            end
            allow(::Gitlab::CurrentSettings).to receive(:search_using_elasticsearch?).and_return(false)
          end

          it 'falls back to root namespace for tool approval check' do
            post api(path, user),
              params: { workflow_definition: workflow_definition, root_namespace_id: group.id },
              headers: { 'X-Gitlab-Namespace-Id' => inaccessible_subgroup.id.to_s }

            expect(response).to have_gitlab_http_status(:created)
            expect(json_response['server_capabilities']).to include('tool_call_approval', 'tool_call_pattern_approval')
          end
        end

        context 'when namespace_id header references a non-existent namespace' do
          before do
            group.reload.namespace_settings.update!(tool_approval_for_session_enabled: true)
            allow_next_instance_of(::Ai::DuoWorkflow::DuoWorkflowService::Client) do |client|
              allow(client).to receive(:generate_token).and_return(
                ServiceResponse.success(payload: {
                  token: 'duo_workflow_token',
                  expires_at: 1.hour.from_now.to_i,
                  capabilities: %w[tool_call_approval tool_call_pattern_approval approve_for_session]
                })
              )
            end
            allow(::Gitlab::CurrentSettings).to receive(:search_using_elasticsearch?).and_return(false)
          end

          it 'falls back to root namespace for tool approval check' do
            post api(path, user),
              params: { workflow_definition: workflow_definition, root_namespace_id: group.id },
              headers: { 'X-Gitlab-Namespace-Id' => non_existing_record_id.to_s }

            expect(response).to have_gitlab_http_status(:created)
            expect(json_response['server_capabilities']).to include('tool_call_approval', 'tool_call_pattern_approval')
          end
        end

        context 'when DWS supports capabilities Rails does not' do
          before do
            group.reload.namespace_settings.update!(tool_approval_for_session_enabled: true)
            allow_next_instance_of(::Ai::DuoWorkflow::DuoWorkflowService::Client) do |client|
              allow(client).to receive(:generate_token).and_return(
                ServiceResponse.success(payload: {
                  token: 'duo_workflow_token',
                  expires_at: 1.hour.from_now.to_i,
                  capabilities: %w[tool_call_approval dws_only_feature]
                })
              )
            end
            allow(::Gitlab::CurrentSettings).to receive(:search_using_elasticsearch?).and_return(false)
            allow(::Gitlab::CurrentSettings).to receive(:search_using_elasticsearch?)
              .with(scope: group).and_return(true)
          end

          it 'returns union including all DWS capabilities' do
            post_with_params

            expect(response).to have_gitlab_http_status(:created)
            expect(json_response['server_capabilities']).to match_array(
              %w[job_trace_pagination advanced_search tool_call_approval dws_only_feature tool_call_approval_source
                incremental_checkpoints incremental_checkpoints_only idle_status_event]
            )
          end
        end
      end

      # X-Gitlab-Agent-Platform-Feature-Setting-Name is what routes gitlab_oauth_token onto the
      # composite branch here (see gitlab_oauth_token in ee/lib/api/ai/duo_workflows/workflows.rb); it is the setup
      # needed to exercise the invariant below, not the thing under test.
      context 'when the request is routed onto the composite identity branch', :request_store do
        it 'keeps the composite oauth token at the interactive one hour default' do
          # Undo the shared-context stub so the real service mints the token.
          allow(::Ai::DuoWorkflows::CreateCompositeOauthAccessTokenService).to receive(:new).and_call_original

          post api(path, user),
            params: { workflow_definition: workflow_definition, root_namespace_id: namespace_id },
            headers: { 'X-Gitlab-Agent-Platform-Feature-Setting-Name' => 'any_dap_feature' }

          expect(response).to have_gitlab_http_status(:created)

          token = OauthAccessToken.where(resource_owner_id: service_account.id).last
          expect(token.expires_in)
            .to eq(::Ai::DuoWorkflows::CreateCompositeOauthAccessTokenService::TOKEN_EXPIRES_IN.to_i)
        end
      end
    end

    context 'when the requested resource differs from the billing namespace' do
      let_it_be(:resource_group) { create(:group, :public) }
      let_it_be(:credits_purchase) do
        create(:gitlab_subscription_add_on_purchase, :gitlab_credits, namespace: group)
      end

      let(:namespace_id) { resource_group.id }
      let(:dws_stub) { instance_double(::DuoWorkflowService::DuoWorkflow::Stub) }

      include_context 'when usage quota check passes'

      before_all do
        User.find(user.id).user_preference.update!(duo_default_namespace: group)
      end

      before do
        stub_saas_features(gitlab_com_subscriptions: true, gitlab_duo_saas_only: true)
        stub_feature_flags(internal_ai_usage: false)
        allow(::CloudConnector).to receive(:ai_headers).and_return({})
        allow(::CloudConnector::Tokens).to receive(:get).and_return('cloud_connector_token')
        allow_next_instance_of(::Gitlab::Tracking::StandardContext) do |context|
          allow(context).to receive(:gitlab_team_member?).and_return(true)
        end
        allow_next_instance_of(::Ai::DuoWorkflows::CreateOauthAccessTokenService) do |service|
          allow(service).to receive(:execute).and_return(
            ServiceResponse.success(payload: {
              oauth_access_token: instance_double(::Doorkeeper::AccessToken, plaintext_token: 'oauth_token',
                expires_at: 2.hours.from_now.to_i)
            })
          )
        end
        allow(::Ai::DuoWorkflow::DuoWorkflowService::Client).to receive(:new).and_call_original
        allow(::DuoWorkflowService::DuoWorkflow::Stub).to receive(:new).and_return(dws_stub)
        allow(dws_stub).to receive(:generate_token).and_return(
          ::DuoWorkflowService::GenerateTokenResponse.new(token: 'duo_workflow_token', expiresAt: 1.hour.from_now.to_i)
        )
      end

      context 'with the internal AI usage pilot' do
        using RSpec::Parameterized::TableSyntax

        where(:pilot_group, :skip_usage_cutoff, :expected_flags) do
          ref(:group)          | false | ['internal_ai_usage']
          ref(:resource_group) | true  | []
        end

        with_them do
          before do
            stub_feature_flags(internal_ai_usage: pilot_group)
          end

          it 'uses the billing namespace for headers and token claims', :aggregate_failures do
            expect(::CloudConnector::Tokens).to receive(:get).with(
              hash_including(extra_claims: hash_including(
                skip_usage_cutoff: skip_usage_cutoff,
                gitlab_root_namespace_id: group.id
              ))
            ).and_return('cloud_connector_token')

            post api(path, user), params: { workflow_definition: workflow_definition, root_namespace_id: namespace_id }

            expect(response).to have_gitlab_http_status(:created)
            response_headers = json_response.dig('duo_workflow_service', 'headers')
            expect(response_headers['x-gitlab-root-namespace-id']).to eq(group.id.to_s)
            expect(response_headers['x-gitlab-namespace-id']).to eq(resource_group.id.to_s)
            expect(response_headers['x-gitlab-enabled-feature-flags'].split(',')).to match_array(expected_flags)
            expect(dws_stub).to have_received(:generate_token).with(
              anything,
              hash_including(metadata: hash_including(
                'x-gitlab-root-namespace-id' => group.id.to_s,
                'x-gitlab-enabled-feature-flags' => expected_flags.join(',')
              ))
            ).once
          end
        end
      end

      # The DWS token metadata resolves the governing namespace on every deployment.
      context 'when self-managed' do
        before do
          stub_saas_features(gitlab_com_subscriptions: false, gitlab_duo_saas_only: false)
        end

        it 'matches the headers to the DWS token metadata', :aggregate_failures do
          post api(path, user), params: { workflow_definition: workflow_definition, root_namespace_id: namespace_id }

          expect(response).to have_gitlab_http_status(:created)
          expect(json_response.dig('duo_workflow_service', 'headers', 'x-gitlab-root-namespace-id'))
            .to eq(group.id.to_s)
          expect(dws_stub).to have_received(:generate_token).with(
            anything, hash_including(metadata: hash_including('x-gitlab-root-namespace-id' => group.id.to_s))
          ).once
        end

        context 'when no billing namespace resolves' do
          let_it_be(:other_group) { create(:group, developers: user) }

          before do
            User.find(user.id).user_preference.update!(duo_default_namespace: nil)
          end

          it 'omits the root namespace from the headers and the DWS token metadata', :aggregate_failures do
            post api(path, user), params: { workflow_definition: workflow_definition, root_namespace_id: namespace_id }

            expect(response).to have_gitlab_http_status(:created)
            expect(json_response.dig('duo_workflow_service', 'headers')).not_to have_key('x-gitlab-root-namespace-id')
            expect(dws_stub).to have_received(:generate_token).with(
              anything, hash_including(metadata: hash_excluding('x-gitlab-root-namespace-id'))
            ).once
          end
        end
      end
    end

    # #627711: direct_access mints before any workflow exists, so there is nothing to anchor
    # governance to.
    context 'when the requested namespace has governance rules', :saas_gitlab_com_subscriptions do
      let(:namespace_id) { group.id }

      include_context 'when tokens are generated'
      include_context 'when usage quota check passes'

      before do
        create(:ai_tool_rule, namespace: group, tool_name: 'create_issue', web_access: :deny)
      end

      # Asserts the container too: skipping resolution is also what a nil container would do,
      # and that regression is what this guards against.
      it 'does not resolve governance', :aggregate_failures do
        # The oauth token builds its own service with no container, so allow the general call
        # and pin only the mint's.
        allow(::Ai::DuoWorkflows::WorkflowContextGenerationService).to receive(:new).and_call_original

        expect(::Ai::ToolRules::ResolutionService).not_to receive(:new)
        expect(::Ai::DuoWorkflows::WorkflowContextGenerationService).to receive(:new)
          .with(hash_including(container: group)).and_call_original

        post_with_params

        expect(response).to have_gitlab_http_status(:created)
      end

      # Nilling the container instead of suppressing the policy would silently re-attribute
      # the mint to the user's default namespace.
      it 'mints an empty policy while keeping the container for attribution', :aggregate_failures do
        captured = nil
        allow(::Ai::DuoWorkflow::DuoWorkflowService::Client).to receive(:new).and_wrap_original do |_original, **kwargs|
          captured = kwargs
          instance_double(::Ai::DuoWorkflow::DuoWorkflowService::Client).tap do |client|
            allow(client).to receive(:generate_token).and_return(
              ServiceResponse.success(payload: { token: 'duo_workflow_token', expires_at: 1.hour.from_now.to_i })
            )
          end
        end

        post_with_params

        expect(response).to have_gitlab_http_status(:created)
        expect(captured[:container]).to eq(group)
        expect(captured[:pre_approved_tools]).to be_empty
        expect(captured[:denied_tools]).to be_empty
        expect(captured[:ask_tools]).to be_empty
      end

      it 'returns no usable Duo Workflow Service token' do
        post_with_params

        expect(response).to have_gitlab_http_status(:created)
        expect(json_response['duo_workflow_service']['token']).to eq('')
      end

      # request_project_within still guards capability computation, which this change does not
      # touch.
      context 'when project_id references a project outside the governing namespace' do
        let_it_be(:foreign_group) { create(:group) }
        let_it_be(:foreign_project) { create(:project, group: foreign_group) }

        include_context 'with user governing namespace' do
          let(:governing_namespace) { group }
        end

        it 'computes HITL capabilities from the governing namespace, not the foreign project' do
          group.reload.namespace_settings.update!(tool_approval_for_session_enabled: true)
          foreign_project.project_setting.update!(tool_approval_for_session_enabled: false)
          allow(::Gitlab::CurrentSettings).to receive(:search_using_elasticsearch?).and_return(false)
          allow_next_instance_of(::Ai::DuoWorkflow::DuoWorkflowService::Client) do |client|
            allow(client).to receive(:generate_token).and_return(
              ServiceResponse.success(payload: {
                token: 'duo_workflow_token', expires_at: 1.hour.from_now.to_i,
                capabilities: %w[tool_call_approval tool_call_pattern_approval]
              })
            )
          end

          post api(path, user), params: { workflow_definition: workflow_definition, project_id: foreign_project.id }

          expect(response).to have_gitlab_http_status(:created)
          expect(json_response['server_capabilities']).to include('tool_call_approval', 'tool_call_pattern_approval')
        end

        it 'attributes the mint to the governing namespace, not the foreign project', :aggregate_failures do
          captured = nil
          client_class = ::Ai::DuoWorkflow::DuoWorkflowService::Client
          allow(client_class).to receive(:new).and_wrap_original do |_original, **kwargs|
            captured = kwargs
            instance_double(client_class).tap do |client|
              allow(client).to receive(:generate_token).and_return(
                ServiceResponse.success(payload: {
                  token: 'duo_workflow_token', expires_at: 1.hour.from_now.to_i, capabilities: []
                })
              )
            end
          end

          post api(path, user), params: { workflow_definition: workflow_definition, project_id: foreign_project.id }

          expect(response).to have_gitlab_http_status(:created)
          expect(captured[:container]).to eq(group)
          expect(json_response['duo_workflow_service']['token']).to eq('')
        end
      end

      context 'when the caller names another namespace they are a member of' do
        let_it_be(:permissive_group) { create(:group) }

        let(:namespace_id) { permissive_group.id }

        before_all do
          permissive_group.add_developer(user)
        end

        before do
          allow(::Gitlab::Llm::StageCheck).to receive(:available?)
            .with(permissive_group, :duo_workflow).and_return(true)
          allow(::Gitlab::Llm::StageCheck).to receive(:available?)
            .with(permissive_group, :foundational_flows).and_return(true)
        end

        it 'resolves no policy from it' do
          expect(::Ai::ToolRules::ResolutionService).not_to receive(:new)

          post_with_params

          expect(response).to have_gitlab_http_status(:created)
          expect(json_response['duo_workflow_service']['token']).to eq('')
        end
      end
    end

    context 'when the flow and Agents & flows settings choose different services' do
      using RSpec::Parameterized::TableSyntax

      include_context 'with the Duo Workflow Service token sources stubbed'
      include_context 'when usage quota check passes'

      before do
        stub_feature_flags(duo_code_review_standard_flow: false)

        allow_next_instance_of(::Ai::DuoWorkflows::CreateOauthAccessTokenService) do |service|
          allow(service).to receive(:execute).and_return(
            ServiceResponse.success(payload: {
              oauth_access_token: instance_double(
                Doorkeeper::AccessToken,
                plaintext_token: 'oauth_token',
                expires_at: 2.hours.from_now.to_i
              )
            })
          )
        end
        allow(grpc_stub).to receive(:generate_token)
          .and_return(DuoWorkflowService::GenerateTokenResponse.new(token: 'workflow jwt'))

        { duo_agent_platform: generic_provider, review_merge_request_dap: flow_provider }.each do |feature, provider|
          next unless provider

          create(:ai_feature_setting, feature: feature, provider: provider,
            self_hosted_model: (self_hosted_model if provider == :self_hosted))
        end
      end

      where(:flow_provider, :generic_provider, :self_hosted_tls, :destination) do
        :self_hosted | :vendored    | false | :self_hosted
        :vendored    | :self_hosted | false | :cloud
        nil          | :self_hosted | false | :cloud
        nil          | nil          | false | :cloud
        :self_hosted | :self_hosted | false | :self_hosted
        :self_hosted | :self_hosted | true  | :self_hosted
      end

      with_them do
        it 'returns the URL and TLS flag of the service that minted the capabilities', :aggregate_failures do
          url, bearer, tls =
            if destination == :self_hosted
              [self_hosted_url, 'self-issued jwt', self_hosted_tls]
            else
              [duo_workflow_service_url, 'synced jwt', true]
            end

          post api(path, user), params: { workflow_definition: 'code_review/v1', root_namespace_id: group.id }

          expect(response).to have_gitlab_http_status(:created)
          expect(DuoWorkflowService::DuoWorkflow::Stub).to have_received(:new).with(url, anything)
          expect(grpc_stub).to have_received(:generate_token)
            .with(anything, metadata: hash_including('authorization' => "Bearer #{bearer}"), deadline: anything)
          expect(json_response['duo_workflow_service']).to include('base_url' => url, 'secure' => tls)
        end
      end
    end
  end
end

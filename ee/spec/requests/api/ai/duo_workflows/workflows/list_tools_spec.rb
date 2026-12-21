# frozen_string_literal: true

require 'spec_helper'
require 'gitlab/duo_workflow_service'

RSpec.describe API::Ai::DuoWorkflows::Workflows, :with_current_organization, feature_category: :runner_execution do # rubocop:disable RSpec/SpecFilePathFormat -- split from workflows_spec.rb by endpoint
  include_context 'with Duo Workflows API setup'

  describe 'GET /ai/duo_workflows/list_tools' do
    let(:path) { '/ai/duo_workflows/list_tools' }

    let(:get_without_params) { get api(path, user) }
    let(:get_with_definition) { get api(path, user), params: { workflow_definition: workflow_definition } }

    before do
      allow(Gitlab.config.duo_workflow).to receive(:service_url).and_return duo_workflow_service_url
      stub_config(duo_workflow: {
        service_url: duo_workflow_service_url,
        secure: true
      })
    end

    context 'when identity verification is required' do
      include_context 'when identity verification blocks the user'

      it 'names identity verification in the error', :aggregate_failures do
        get_without_params

        expect(response).to have_gitlab_http_status(:forbidden)
        expect(json_response['message']).to include('Identity verification is required')
      end
    end

    context 'when rate limited' do
      it 'returns api error' do
        allow(Gitlab::ApplicationRateLimiter).to receive(:throttled_request?).and_return(true)

        get_without_params

        expect(response).to have_gitlab_http_status(:too_many_requests)
        expect(response.headers)
          .to include(
            'Retry-After' => Gitlab::ApplicationRateLimiter.period_for(:duo_workflow_direct_access)
          )
      end
    end

    context 'when DuoWorkflowService returns error' do
      it 'returns api error' do
        expect_next_instance_of(::Ai::DuoWorkflow::DuoWorkflowService::Client) do |client|
          expect(client).to receive(:list_tools).and_return({
            status: :error,
            message: "could not list tools"
          })
        end

        get_without_params

        expect(response).to have_gitlab_http_status(:bad_request)
      end
    end

    context 'when success' do
      let(:payload) do
        {
          'tools' => [
            { 'name' => 'read_write_files' },
            { 'name' => 'run_commands' }
          ],
          'evalDataset' => [
            { 'tool_name' => 'read_write_files' }
          ]
        }
      end

      before do
        allow_next_instance_of(::Ai::DuoWorkflow::DuoWorkflowService::Client) do |client|
          allow(client).to receive(:list_tools).and_return(ServiceResponse.success(payload: payload))
        end
      end

      it 'returns tools payload' do
        get_without_params

        expect(response).to have_gitlab_http_status(:ok)
        expect(json_response).to eq(payload)
      end

      it_behaves_like 'authorizing granular token permissions', :read_duo_workflow_tool do
        let(:boundary_object) { :user }
        let(:request) { get api(path, personal_access_token: pat) }
      end

      context 'when authenticated with a token that has the ai_workflows scope' do
        it 'is forbidden' do
          get api(path, oauth_access_token: ai_workflows_oauth_token)

          expect(response).to have_gitlab_http_status(:forbidden)
        end
      end
    end

    context 'when on SaaS' do
      let_it_be_with_refind(:user) { create(:user, developer_of: group) }

      let(:grpc_stub) { instance_double(DuoWorkflowService::DuoWorkflow::Stub) }
      let(:jwk) { build(:cloud_connector_keys).to_jwk }

      shared_examples 'tools scoped to the namespace' do
        it 'sends the namespace in the signed token and request headers', :aggregate_failures do
          get_without_params

          expect(response).to have_gitlab_http_status(:ok)
          expect(grpc_stub).to have_received(:list_tools) do |_, metadata:, **|
            token = metadata.fetch('authorization').delete_prefix('Bearer ')
            claims = JWT.decode(token, jwk.public_key, true, algorithm: 'RS256').first

            expect(claims['gitlab_root_namespace_id']).to eq(group.id)
            expect(metadata).to include(
              'x-gitlab-root-namespace-id' => group.id.to_s,
              'x-gitlab-organization-id' => group.organization_id.to_s
            )
          end
        end
      end

      before do
        stub_saas_features(
          gitlab_com_subscriptions: true,
          gitlab_duo_saas_only: true,
          cloud_connector_self_signed_tokens: true
        )
        allow(DuoWorkflowService::DuoWorkflow::Stub).to receive(:new).and_return(grpc_stub)
        allow(grpc_stub).to receive(:list_tools).and_return(DuoWorkflowService::ListToolsResponse.new)
        allow(CloudConnector::CachingKeyLoader).to receive(:private_jwk).and_return(jwk)
      end

      context 'when the user has a default Duo namespace' do
        let_it_be(:duo_core_purchase) { create(:gitlab_subscription_add_on_purchase, :duo_core, namespace: group) }

        before do
          user.user_preference.update!(duo_default_namespace_id: group.id)
        end

        it_behaves_like 'tools scoped to the namespace'
      end

      context 'when the user has exactly one eligible Duo namespace without a default' do
        let_it_be(:duo_core_purchase) { create(:gitlab_subscription_add_on_purchase, :duo_core, namespace: group) }

        it_behaves_like 'tools scoped to the namespace'
      end

      context 'when the user has no eligible Duo namespaces' do
        it 'rejects the request without suggesting a default or calling DWS', :aggregate_failures do
          get_without_params

          expect(response).to have_gitlab_http_status(:forbidden)
          expect(json_response['message']).to include('No GitLab Duo namespace available')
          expect(DuoWorkflowService::DuoWorkflow::Stub).not_to have_received(:new)
        end
      end

      context 'when multiple Duo namespaces exist without a default' do
        let_it_be(:other_group) { create(:group, developers: user) }
        let_it_be(:duo_core_purchase) { create(:gitlab_subscription_add_on_purchase, :duo_core, namespace: group) }
        let_it_be(:other_duo_core_purchase) do
          create(:gitlab_subscription_add_on_purchase, namespace: other_group, add_on: duo_core_purchase.add_on)
        end

        it 'rejects the request without calling DWS', :aggregate_failures do
          get_without_params

          expect(response).to have_gitlab_http_status(:forbidden)
          expect(json_response['message']).to include('Missing default GitLab Duo namespace user preference')
          expect(DuoWorkflowService::DuoWorkflow::Stub).not_to have_received(:new)
        end

        context 'when a public namespace is provided in the request' do
          using RSpec::Parameterized::TableSyntax

          where(:namespace_parameter, :namespace_header) do
            :root_namespace_id | nil
            :namespace_id      | nil
            nil                | 'X-Gitlab-Namespace-Id'
          end

          with_them do
            it 'still rejects the missing governing namespace without calling DWS', :aggregate_failures do
              public_group = create(:group, :public)
              request_params = namespace_parameter ? { namespace_parameter => public_group.id } : {}
              request_headers = namespace_header ? { namespace_header => public_group.id.to_s } : {}

              get api(path, user), params: request_params, headers: request_headers

              expect(response).to have_gitlab_http_status(:forbidden)
              expect(json_response['message']).to include('Missing default GitLab Duo namespace user preference')
              expect(DuoWorkflowService::DuoWorkflow::Stub).not_to have_received(:new)
            end
          end
        end
      end
    end

    context 'when self-managed without a governing namespace' do
      using RSpec::Parameterized::TableSyntax

      include_context 'with the Duo Workflow Service token sources stubbed'

      let_it_be(:other_group) { create(:group, developers: user) }

      before do
        stub_saas_features(gitlab_com_subscriptions: false, gitlab_duo_saas_only: false)
        stub_application_setting(ai_gateway_url: 'https://self-hosted-aigw.example.com')
        allow(grpc_stub).to receive(:list_tools).and_return(DuoWorkflowService::ListToolsResponse.new)

        if generic_provider
          create(:ai_feature_setting, feature: :duo_agent_platform, provider: generic_provider,
            self_hosted_model: (self_hosted_model if generic_provider == :self_hosted))
        end
      end

      where(:generic_provider, :self_hosted_tls, :destination) do
        :self_hosted | false | :self_hosted
        :self_hosted | true  | :self_hosted
        :vendored    | false | :cloud
        nil          | false | :cloud
      end

      with_them do
        it 'lists tools from the service its token is signed for', :aggregate_failures do
          url, bearer, tls =
            if destination == :self_hosted
              [self_hosted_url, 'self-issued jwt', self_hosted_tls]
            else
              [duo_workflow_service_url, 'synced jwt', true]
            end

          get_without_params

          expect(response).to have_gitlab_http_status(:ok)
          expect(::Ai::DuoWorkflow::DuoWorkflowService::Client).to have_received(:new)
            .with(hash_including(:feature_setting, duo_workflow_service_url: url, secure: tls, container: nil))
          expect(grpc_stub).to have_received(:list_tools)
            .with(anything, metadata: hash_including('authorization' => "Bearer #{bearer}"), deadline: anything)
          expect(grpc_stub).to have_received(:list_tools)
            .with(anything, metadata: hash_excluding('x-gitlab-root-namespace-id'), deadline: anything)
        end
      end

      context 'when the feature setting is disabled' do
        let(:generic_provider) { :disabled }
        let(:self_hosted_tls) { false }

        it 'does not list tools from any service', :aggregate_failures do
          get_without_params

          expect(response).to have_gitlab_http_status(:bad_request)
          expect(json_response['message']).to be_present
          expect(grpc_stub).not_to have_received(:list_tools)
        end
      end
    end
  end
end

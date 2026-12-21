# frozen_string_literal: true

# Setup shared by the specs in ee/spec/requests/api/ai/duo_workflows/workflows/.
RSpec.shared_context 'with Duo Workflows API setup' do
  include HttpBasicAuthHelpers

  let_it_be_with_refind(:group) { create(:group) }
  let_it_be_with_reload(:project) { create(:project, :repository, group: group) }
  let_it_be(:user) { create(:user, maintainer_of: project) }
  let_it_be_with_reload(:workflow) { create(:duo_workflows_workflow, user: user, project: project) }
  let_it_be(:issue) { create(:issue, project: project) }
  let_it_be(:merge_request) { create(:merge_request, source_project: project) }
  let_it_be(:duo_workflow_service_url) { 'duo-workflow-service.example.com:50052' }
  let_it_be(:ai_workflows_oauth_token) do
    create(:oauth_access_token, user: user, scopes: [:ai_workflows])
  end

  let_it_be(:auth_response) { Ai::UserAuthorizable::Response.new(allowed?: true, namespace_ids: [group.id]) }
  let(:agent_privileges) { [::Ai::DuoWorkflows::Workflow::AgentPrivileges::READ_WRITE_FILES] }
  let(:pre_approved_agent_privileges) { [::Ai::DuoWorkflows::Workflow::AgentPrivileges::READ_WRITE_FILES] }
  let(:workflow_definition) { 'software_development' }
  let(:allow_agent_to_request_user) { false }
  let_it_be(:service_account) { create(:user, :service_account, composite_identity_enforced: true) }
  let_it_be(:user_personal_access_token) { create(:personal_access_token, user: user) }

  def api(path, user = nil, **options)
    return super unless user && options.empty? && user.id == user_personal_access_token.user_id

    super(path, personal_access_token: user_personal_access_token)
  end

  before_all do
    group.add_developer(user)
    project.add_member(service_account, Gitlab::Access::DEVELOPER)
    project.update!(allow_composite_identities_to_run_pipelines: true)
    ::Ai::Setting.for_organization(project.organization).update!(
      duo_workflow_service_account_user_id: service_account.id
    )
  end

  before do
    stub_feature_flags(duo_workflow_use_token_issuer: false)

    # `duo_workflow_direct_access` allows 50 requests a minute keyed on the user, and the
    # examples send many requests with the same `user`, so a run could trip it
    # depending on example order. The examples that assert throttling stub it back on.
    allow(Gitlab::ApplicationRateLimiter).to receive(:throttled_request?).and_return(false)

    # The precondition check runs on by default; make the factory project look runner-ready.
    stub_duo_runner_available(true)

    allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_call_original
    allow(::Gitlab::Llm::StageCheck).to receive(:available?).with(group, :duo_workflow).and_return(true)
    allow(::Gitlab::Llm::StageCheck).to receive(:available?).with(project, :duo_workflow).and_return(true)
    allow(::Gitlab::Llm::StageCheck).to receive(:available?).with(group, :foundational_flows).and_return(true)
    allow(::Gitlab::Llm::StageCheck).to receive(:available?).with(project, :foundational_flows).and_return(true)

    allow_any_instance_of(User).to receive(:allowed_to_use).and_return(auth_response) # rubocop:disable RSpec/AnyInstanceOf -- not the next instance
    allow_next_instance_of(::Ai::DuoWorkflows::CreateCompositeOauthAccessTokenService) do |service|
      allow(service).to receive(:execute).and_return(
        ServiceResponse.success(
          payload: {
            oauth_access_token: instance_double(Doorkeeper::AccessToken, plaintext_token: 'token-12345')
          }
        )
      )
    end

    allow(::Gitlab::Auth::Identity).to receive(:resolve_composite_identity_actor).and_call_original
    allow(::Gitlab::Auth::Identity).to receive(:resolve_composite_identity_actor)
      .with(user).and_return(service_account)
    allow(::Gitlab::Auth::Identity).to receive(:resolve_composite_identity_actor)
      .with(service_account).and_return(service_account)
    # image_response and file_access_policy are asserted explicitly where they matter;
    # the exact capability lists elsewhere in these specs stay stable with the flags off.
    stub_feature_flags(dap_tool_image_input: false, duo_file_access_policy: false)
  end
end

RSpec.shared_context 'with user governing namespace' do
  before do
    allow_next_instance_of(::Ai::UserAuthorizer) do |authorizer|
      allow(authorizer).to receive(:governing_namespace).and_return(governing_namespace)
    end
  end
end

RSpec.shared_context 'when identity verification blocks the user' do
  before do
    allow_next_instance_of(::Ai::UserAuthorizer) do |authorizer|
      allow(authorizer).to receive(:dap_identity_verification_required?).and_return(true)
    end
  end
end

RSpec.shared_context 'with the Duo Workflow Service token sources stubbed' do
  let_it_be(:self_hosted_model) do
    create(:ai_self_hosted_model, model: :claude_3, identifier: 'claude-3-7-sonnet-20250219')
  end

  let(:self_hosted_url) { 'self-hosted-dap-service-url:50052' }
  let(:grpc_stub) { instance_double(DuoWorkflowService::DuoWorkflow::Stub) }

  before do
    allow(::Ai::DuoWorkflow::DuoWorkflowService::Client).to receive(:new).and_call_original
    stub_application_setting(
      duo_agent_platform_service_url: self_hosted_url,
      self_hosted_duo_agent_platform_service_secure: self_hosted_tls
    )
    allow(DuoWorkflowService::DuoWorkflow::Stub).to receive(:new).and_return(grpc_stub)

    allow(CloudConnector::Tokens::TokenLoader).to receive(:new)
      .and_return(instance_double(CloudConnector::Tokens::TokenLoader, token: 'synced jwt'))
    allow(CloudConnector::CachingKeyLoader).to receive(:private_jwk)
      .and_return(build(:cloud_connector_keys).to_jwk)
    allow_next_instance_of(CloudConnector::Tokens::TokenIssuer) do |issuer|
      allow(issuer).to receive(:token).and_return('self-issued jwt')
    end
  end
end

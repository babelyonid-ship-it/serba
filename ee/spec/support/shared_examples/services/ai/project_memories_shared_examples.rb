# frozen_string_literal: true

RSpec.shared_context 'with project memory access' do
  include_context 'with self-managed instance'

  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:other_project) { create(:project, group: group) }
  let_it_be(:user) { create(:user, developer_of: [project, other_project]) }
  let_it_be(:add_on_purchase) { create(:gitlab_subscription_add_on_purchase, :duo_enterprise, namespace: nil) }

  let(:current_user) { user }
  let(:access_token) { nil }

  before_all do
    create(:gitlab_subscription_user_add_on_assignment, user: user, add_on_purchase: add_on_purchase)
  end

  before do
    stub_feature_flags(project_memory: true)
    allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
    stub_application_setting(duo_features_enabled: true)
    project.project_setting.update!(duo_features_enabled: true)
    ::Ai::Setting.for_organization(project.organization).update!(duo_project_memory_enabled: true)
  end

  def bound_token(workflow)
    scopes = Doorkeeper::OAuth::Scopes.from_array(['ai_workflows', 'mcp', "duo_workflow:#{workflow.id}"])

    instance_double(OauthAccessToken, scopes: scopes)
  end

  def session_oauth_token(workflow)
    create(:oauth_access_token, user: user, scopes: [:ai_workflows, "duo_workflow:#{workflow.id}"])
  end

  def autonomous_workflow(project: self.project)
    create(:duo_workflows_workflow, project: project, user: user, allow_agent_to_request_user: false)
  end

  def interactive_workflow(project: self.project)
    create(:duo_workflows_workflow, project: project, user: user, allow_agent_to_request_user: true)
  end

  def no_access_message
    s_('AiProjectMemory|You do not have access to project memory in this project.')
  end

  def session_refused_message
    s_('AiProjectMemory|This session cannot access project memory in this project.')
  end
end

# A composite identity request reaches services as the scoped user, like Gitlab::Auth::AuthFinders hands it over.
RSpec.shared_context 'with a composite identity acting for the user' do
  let(:service_account) do
    create(:user, :service_account, composite_identity_enforced: true, developer_of: project).tap do |account|
      create(:gitlab_subscription_user_add_on_assignment, user: account, add_on_purchase: add_on_purchase)
    end
  end

  let(:current_user) { User.find(user.id).tap(&:composite_identity_enforced!) }

  before do
    ::Gitlab::Auth::Identity.new(service_account).link!(user)
  end
end

# Requires `result` and the 'with project memory access' context.
RSpec.shared_examples 'a project memory service that authorizes the caller' do |permission|
  shared_examples 'a forbidden call' do |message_method|
    it 'returns a forbidden error', :aggregate_failures do
      expect(result).to be_error
      expect(result.reason).to eq(:forbidden)
      expect(result.message).to eq(public_send(message_method))
    end
  end

  context 'when the project memory feature flag is off' do
    before do
      stub_feature_flags(project_memory: false)
    end

    it_behaves_like 'a forbidden call', :no_access_message
  end

  context 'when the user does not hold the permission the service needs' do
    before do
      stub_ability(user, project, permission => false)
    end

    it_behaves_like 'a forbidden call', :no_access_message
  end

  context 'without a user' do
    let(:current_user) { nil }

    it_behaves_like 'a forbidden call', :no_access_message
  end

  context 'when the caller is a project access token bot' do
    let(:current_user) { create(:user, :project_bot, developer_of: project) }

    it_behaves_like 'a forbidden call', :no_access_message
  end

  context 'when the caller is a service account acting alone' do
    let(:current_user) { create(:user, :service_account, developer_of: project) }

    it_behaves_like 'a forbidden call', :no_access_message
  end

  context 'when a composite identity acts for the user with a token not bound to a session', :request_store do
    include_context 'with a composite identity acting for the user'

    it_behaves_like 'a forbidden call', :session_refused_message
  end

  context 'when the caller is a composite identity service account', :request_store do
    let(:current_user) { create(:user, :service_account, composite_identity_enforced: true, developer_of: project) }

    context 'when it is not linked to a user' do
      it_behaves_like 'a forbidden call', :no_access_message
    end

    context 'when it is linked to a bot' do
      before do
        ::Gitlab::Auth::Identity.fabricate(current_user).link!(create(:user, :project_bot, developer_of: project))
      end

      it_behaves_like 'a forbidden call', :no_access_message
    end
  end

  context 'when the token is bound to a session in another project' do
    let(:access_token) { bound_token(interactive_workflow(project: other_project)) }

    it_behaves_like 'a forbidden call', :session_refused_message
  end

  context 'when the token is bound to a scheduled session' do
    let(:access_token) do
      bound_token(create(:duo_workflows_workflow, project: project, user: user, trigger_source: :scheduled))
    end

    it_behaves_like 'a forbidden call', :session_refused_message
  end

  context 'when the token is bound to a session that no longer exists' do
    let(:access_token) do
      instance_double(OauthAccessToken,
        scopes: Doorkeeper::OAuth::Scopes.from_array(["duo_workflow:#{non_existing_record_id}"]))
    end

    it_behaves_like 'a forbidden call', :session_refused_message
  end
end

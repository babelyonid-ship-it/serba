# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::ProjectMemories::Session, feature_category: :duo_agent_platform do
  include_context 'with self-managed instance'

  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:other_project) { create(:project, group: group) }
  let_it_be(:user) { create(:user, developer_of: [project, other_project]) }
  let_it_be(:add_on_purchase) { create(:gitlab_subscription_add_on_purchase, :duo_enterprise, namespace: nil) }

  let(:allow_agent_to_request_user) { true }
  let(:workflow) do
    create(:duo_workflows_workflow, project: project, user: user,
      allow_agent_to_request_user: allow_agent_to_request_user)
  end

  let(:scopes) { ['ai_workflows', 'mcp', "duo_workflow:#{workflow.id}"] }
  let(:access_token) { instance_double(OauthAccessToken, scopes: Doorkeeper::OAuth::Scopes.from_array(scopes)) }

  subject(:session) { described_class.new(access_token: access_token, user: user) }

  before_all do
    create(:gitlab_subscription_user_add_on_assignment, user: user, add_on_purchase: add_on_purchase)
  end

  before do
    allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
    stub_application_setting(duo_features_enabled: true)
    project.project_setting.update!(duo_features_enabled: true)
  end

  shared_examples 'an interactive session' do
    it { is_expected.to be_interactive }
  end

  shared_examples 'an autonomous session' do
    it { is_expected.not_to be_interactive }
  end

  context 'when the token is not bound to a workflow' do
    let(:scopes) { %w[api] }

    it_behaves_like 'an interactive session'

    it 'allows any project and has no workflow', :aggregate_failures do
      expect(session.allows?(project)).to be(true)
      expect(session.allows?(other_project)).to be(true)
      expect(session.workflow).to be_nil
    end
  end

  context 'when an unbound token belongs to a composite identity', :request_store do
    let(:user) { create(:user, :service_account, composite_identity_enforced: true) }
    let(:scopes) { %w[ai_workflows mcp] }

    before do
      ::Gitlab::Auth::Identity.fabricate(user).link!(create(:user))
    end

    it 'allows no project and is not interactive', :aggregate_failures do
      expect(session.allows?(project)).to be(false)
      expect(session).not_to be_interactive
    end
  end

  context 'when an unbound token reaches the service as the user a composite identity acts for' do
    let(:scopes) { %w[ai_workflows mcp] }

    let(:scoped_user) { User.find(user.id).tap(&:composite_identity_enforced!) }

    subject(:session) { described_class.new(access_token: access_token, user: scoped_user) }

    it 'allows no project and is not interactive', :aggregate_failures do
      expect(session.allows?(project)).to be(false)
      expect(session).not_to be_interactive
    end
  end

  context 'without an access token' do
    let(:access_token) { nil }

    it_behaves_like 'an interactive session'

    it { expect(session.allows?(project)).to be(true) }
  end

  context 'when an unbound token belongs to a personal agent acting for the user', :request_store do
    let(:scopes) { %w[api] }

    before do
      agent = create(:user, :personal_agent, provisioned_by_user: user)
      ::Gitlab::Auth::Identity.new(agent).link!(user, context: :authentication)
    end

    it 'allows no project and is not interactive', :aggregate_failures do
      expect(session.allows?(project)).to be(false)
      expect(session).not_to be_interactive
    end
  end

  context 'without a user' do
    let(:scopes) { %w[api] }

    subject(:session) { described_class.new(access_token: access_token, user: nil) }

    it { expect(session.allows?(project)).to be(true) }
  end

  context 'when the token is bound to a workflow' do
    it 'returns the workflow and allows only its project', :aggregate_failures do
      expect(session.workflow).to eq(workflow)
      expect(session.allows?(project)).to be(true)
      expect(session.allows?(other_project)).to be(false)
    end

    context 'when the agent can ask the user' do
      it_behaves_like 'an interactive session'
    end

    context 'when a flow trigger started the session' do
      let(:workflow) do
        create(:duo_workflows_workflow, project: project, user: user, source_type: :flow_trigger,
          allow_agent_to_request_user: true)
      end

      it_behaves_like 'an autonomous session'
    end

    context 'when the agent cannot ask the user' do
      let(:allow_agent_to_request_user) { false }

      it_behaves_like 'an autonomous session'
    end

    context 'when the workflow has no human behind it' do
      let(:workflow) { create(:duo_workflows_workflow, project: project, user: user, trigger_source: :scheduled) }

      it { expect(session.allows?(project)).to be(false) }
    end

    context 'when the workflow is a child session' do
      let(:root_trigger_source) { :human }
      let(:root) { create(:duo_workflows_workflow, project: project, user: user, trigger_source: root_trigger_source) }
      let(:workflow) do
        create(:duo_workflows_workflow, project: project, user: user, parent_workflow: root, trigger_source: :flow,
          allow_agent_to_request_user: true)
      end

      it 'allows its project and is autonomous', :aggregate_failures do
        expect(session.allows?(project)).to be(true)
        expect(session).not_to be_interactive
      end

      context 'when a scheduled run is the root' do
        let(:root_trigger_source) { :scheduled }

        it { expect(session.allows?(project)).to be(false) }
      end

      context 'when a system run is the root' do
        let(:root_trigger_source) { :system }

        it { expect(session.allows?(project)).to be(false) }
      end
    end

    context 'when the workflow belongs to a group' do
      let(:workflow) do
        create(:duo_workflows_workflow, :agentic_chat, project: nil, namespace: group, user: user)
      end

      it { expect(session.allows?(project)).to be(false) }
    end
  end

  shared_examples 'a refused session' do
    it 'allows no project and is not interactive', :aggregate_failures do
      expect(session.workflow).to be_nil
      expect(session.allows?(project)).to be(false)
      expect(session).not_to be_interactive
    end
  end

  context 'when the bound workflow does not exist' do
    let(:scopes) { ["duo_workflow:#{non_existing_record_id}"] }

    it_behaves_like 'a refused session'
  end

  context 'when the user cannot read the bound workflow' do
    let(:workflow) { create(:duo_workflows_workflow, project: create(:project, :private)) }

    it_behaves_like 'a refused session'
  end

  context 'when the token names two workflows' do
    let(:scopes) { ["duo_workflow:#{workflow.id}", "duo_workflow:#{workflow.id + 1}"] }

    it_behaves_like 'a refused session'
  end

  context 'when the workflow scope is malformed' do
    let(:scopes) { %w[duo_workflow:abc] }

    it_behaves_like 'a refused session'
  end
end

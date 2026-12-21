# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'System notes from updates made in an agent session', :request_store,
  feature_category: :agent_observability do
  include GraphqlHelpers

  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, :repository, group: group) }
  let_it_be(:human) { create(:user, developer_of: project) }
  let_it_be(:service_account) do
    create(:user, :service_account, composite_identity_enforced: true, developer_of: project,
      provisioned_by_group: group)
  end

  let_it_be(:workflow) do
    create(:duo_workflows_workflow, project: project, user: human, service_account: service_account)
  end

  let_it_be(:flow_token) do
    create(:oauth_access_token,
      organization: project.organization,
      application: create(:doorkeeper_application),
      resource_owner: service_account,
      expires_in: 1.hour,
      scopes: ::Gitlab::Auth::AI_WORKFLOW_SCOPES + ["user:#{human.id}"])
  end

  let(:headers) { { 'X-Gitlab-Duo-Workflow-Id' => workflow.id.to_s } }
  let(:description_note) do
    noteable.notes.system.joins(:system_note_metadata).find_by(system_note_metadata: { action: 'description' })
  end

  let(:links) { Ai::DuoWorkflows::WorkflowNote.where(note_id: description_note.id) }

  before_all do
    add_on_purchase = create(:gitlab_subscription_add_on_purchase, :duo_enterprise, :active, namespace: nil)
    create(:gitlab_subscription_user_add_on_assignment, user: human, add_on_purchase: add_on_purchase)
    project.project_setting.update!(duo_features_enabled: true)
  end

  before do
    stub_licensed_features(ai_workflows: true, ai_features: true, epics: true)
    allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
  end

  shared_examples 'links the description note to the session' do
    it 'records exactly one session_event link and stores the human as the author', :aggregate_failures do
      update_description

      expect(description_note.note).to eq('changed the description')
      expect(description_note.author).to eq(human)
      expect(links.map { |link| [link.workflow, link.link_type] }).to eq([[workflow, 'session_event']])
    end

    context 'without the workflow header' do
      let(:headers) { {} }

      it 'records no link and stores the service account as the author', :aggregate_failures do
        update_description

        expect(description_note.author).to eq(service_account)
        expect(links).to be_empty
      end
    end

    context "with the header of another human's session" do
      let_it_be(:other_workflow) do
        create(:duo_workflows_workflow, project: project, user: create(:user, developer_of: project),
          service_account: service_account)
      end

      let(:headers) { { 'X-Gitlab-Duo-Workflow-Id' => other_workflow.id.to_s } }

      it 'records no link' do
        update_description

        expect(links).to be_empty
      end
    end

    context 'when agent_presence_note_author is disabled' do
      before do
        stub_feature_flags(agent_presence_note_author: false)
      end

      it 'records no link and stores the service account as the author', :aggregate_failures do
        update_description

        expect(description_note.author).to eq(service_account)
        expect(links).to be_empty
      end
    end
  end

  context 'when an issue is updated through the REST API' do
    let_it_be_with_reload(:noteable) { create(:issue, project: project, description: 'before') }

    def update_description
      put api("/projects/#{project.id}/issues/#{noteable.iid}", oauth_access_token: flow_token),
        params: { description: 'after' }, headers: headers

      expect(response).to have_gitlab_http_status(:ok)
    end

    it_behaves_like 'links the description note to the session'
  end

  context 'when a merge request is updated through the REST API' do
    let_it_be_with_reload(:noteable) { create(:merge_request, source_project: project, description: 'before') }

    def update_description
      put api("/projects/#{project.id}/merge_requests/#{noteable.iid}", oauth_access_token: flow_token),
        params: { description: 'after' }, headers: headers

      expect(response).to have_gitlab_http_status(:ok)
    end

    it_behaves_like 'links the description note to the session'
  end

  shared_context 'with a workItemUpdate mutation' do
    let(:mutation) do
      graphql_mutation(:workItemUpdate,
        { 'id' => noteable.to_gid.to_s, 'descriptionWidget' => { 'description' => 'after' } },
        'workItem { id } errors')
    end

    def update_description
      post_graphql(mutation.query, variables: mutation.variables, token: { oauth_access_token: flow_token },
        headers: headers)

      expect(graphql_mutation_response(:work_item_update)['errors']).to be_empty
    end
  end

  context 'when a work item is updated through the GraphQL API' do
    include_context 'with a workItemUpdate mutation'

    let_it_be_with_reload(:noteable) { create(:work_item, project: project, description: 'before') }

    it_behaves_like 'links the description note to the session'
  end

  context 'when an epic is updated through the GraphQL API' do
    include_context 'with a workItemUpdate mutation'

    let_it_be_with_reload(:noteable) { create(:work_item, :epic, namespace: group, description: 'before') }

    before_all do
      group.add_developer(human)
      group.add_developer(service_account)
    end

    it_behaves_like 'links the description note to the session'
  end
end

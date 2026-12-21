# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Internal notes for a workplan session token', feature_category: :duo_agent_platform do
  include GraphqlHelpers

  let_it_be(:project) { create(:project, :public) }
  let_it_be(:user) { create(:user, developer_of: project) }
  let_it_be(:work_item) { create(:work_item, project: project) }
  let_it_be(:public_note) { create(:note, project: project, noteable: work_item, note: 'public note') }
  let_it_be(:internal_note) do
    create(:note, project: project, noteable: work_item, note: 'internal note', confidential: true)
  end

  let_it_be(:workplan_workflow) do
    create(:duo_workflows_workflow, project: project, user: user,
      workflow_definition: ::Ai::Catalog::FoundationalFlow.workplan_v1.reference)
  end

  let_it_be(:other_workflow) do
    create(:duo_workflows_workflow, project: project, user: user, workflow_definition: 'developer/v1')
  end

  let_it_be(:service_account) do
    create(:user, :service_account, composite_identity_enforced: true, developer_of: project)
  end

  let(:workflow) { workplan_workflow }
  let(:token) { create(:oauth_access_token, user: user, scopes: [:api, :ai_workflows, "duo_workflow:#{workflow.id}"]) }

  shared_context 'with a composite identity token' do |bound:|
    let(:token) do
      workflow_scope = bound ? ["duo_workflow:#{workflow.id}"] : []

      create(:oauth_access_token, resource_owner: service_account, organization: project.organization,
        scopes: ::Gitlab::Auth::AI_WORKFLOW_SCOPES + [::Gitlab::Auth::MCP_SCOPE, "user:#{user.id}"] + workflow_scope)
    end
  end

  shared_examples 'returns notes' do |visible:, hidden: []|
    it "returns #{visible.join(', ')}", :aggregate_failures do
      expect(returned_bodies).to include(*visible)
      expect(returned_bodies).not_to include(*hidden) if hidden.any?
    end
  end

  describe 'GET /projects/:id/issues/:noteable_id/notes' do
    subject(:returned_bodies) do
      get api("/projects/#{project.id}/issues/#{work_item.iid}/notes", oauth_access_token: token)

      expect(response).to have_gitlab_http_status(:ok)
      json_response.pluck('body')
    end

    it_behaves_like 'returns notes', visible: ['public note'], hidden: ['internal note']

    context 'with a composite identity session token' do
      include_context 'with a composite identity token', bound: true

      it_behaves_like 'returns notes', visible: ['public note'], hidden: ['internal note']
    end

    context 'with a composite identity token not bound to a session' do
      include_context 'with a composite identity token', bound: false

      it_behaves_like 'returns notes', visible: ['public note', 'internal note']
    end

    context 'when the token is bound to another flow' do
      let(:workflow) { other_workflow }

      it_behaves_like 'returns notes', visible: ['public note', 'internal note']
    end

    context 'when the token is not bound to a session' do
      let(:token) { create(:oauth_access_token, user: user, scopes: [:api, :ai_workflows]) }

      it_behaves_like 'returns notes', visible: ['public note', 'internal note']

      context 'when the request names a workplan session in the workflow header' do
        subject(:returned_bodies) do
          get api("/projects/#{project.id}/issues/#{work_item.iid}/notes", oauth_access_token: token),
            headers: { 'X-Gitlab-Duo-Workflow-Id' => workplan_workflow.id.to_s }

          expect(response).to have_gitlab_http_status(:ok)
          json_response.pluck('body')
        end

        it_behaves_like 'returns notes', visible: ['public note', 'internal note']
      end
    end
  end

  describe 'GET /projects/:id/issues/:noteable_id/discussions' do
    subject(:returned_bodies) do
      get api("/projects/#{project.id}/issues/#{work_item.iid}/discussions", oauth_access_token: token)

      expect(response).to have_gitlab_http_status(:ok)
      json_response.flat_map { |discussion| discussion['notes'].pluck('body') }
    end

    it_behaves_like 'returns notes', visible: ['public note'], hidden: ['internal note']

    context 'when the token is bound to another flow' do
      let(:workflow) { other_workflow }

      it_behaves_like 'returns notes', visible: ['public note', 'internal note']
    end
  end

  describe 'GET /projects/:id/issues/:noteable_id/notes/:note_id' do
    it 'does not return the internal note', :aggregate_failures do
      get api("/projects/#{project.id}/issues/#{work_item.iid}/notes/#{internal_note.id}", oauth_access_token: token)

      expect(response).to have_gitlab_http_status(:not_found)

      get api("/projects/#{project.id}/issues/#{work_item.iid}/notes/#{public_note.id}", oauth_access_token: token)

      expect(response).to have_gitlab_http_status(:ok)
    end
  end

  describe 'GraphQL work item notes widget' do
    let(:query) do
      <<~GRAPHQL
        query {
          workItem(id: "#{work_item.to_global_id}") {
            widgets {
              ... on WorkItemWidgetNotes {
                discussions {
                  nodes { notes { nodes { body } } }
                }
              }
            }
          }
        }
      GRAPHQL
    end

    subject(:returned_bodies) do
      post_graphql(query, token: { oauth_access_token: token })

      expect(graphql_errors).to be_nil
      graphql_data_at(:work_item, :widgets).flat_map do |widget|
        Array(widget.dig('discussions', 'nodes')).flat_map { |discussion| discussion.dig('notes', 'nodes') }
      end.pluck('body')
    end

    it_behaves_like 'returns notes', visible: ['public note'], hidden: ['internal note']

    context 'when the token is bound to another flow' do
      let(:workflow) { other_workflow }

      it_behaves_like 'returns notes', visible: ['public note', 'internal note']
    end
  end

  describe 'GraphQL work item to-dos' do
    let_it_be(:todo) do
      create(:todo, user: user, project: project, target: work_item, note: internal_note,
        author: create(:user), action: Todo::MENTIONED)
    end

    let(:query) do
      <<~GRAPHQL
        query {
          workItem(id: "#{work_item.to_global_id}") {
            widgets {
              ... on WorkItemWidgetCurrentUserTodos {
                currentUserTodos(state: pending) { nodes { body } }
              }
            }
          }
        }
      GRAPHQL
    end

    subject(:returned_bodies) do
      post_graphql(query, token: { oauth_access_token: token })

      expect(graphql_errors).to be_nil
      graphql_data_at(:work_item, :widgets).flat_map do |widget|
        Array(widget.dig('currentUserTodos', 'nodes'))
      end.pluck('body')
    end

    it { is_expected.to be_empty }

    context 'when the token is bound to another flow' do
      let(:workflow) { other_workflow }

      it_behaves_like 'returns notes', visible: ['internal note']
    end
  end

  describe 'GraphQL decision log' do
    let_it_be(:decision) { create(:work_item_decision, work_item: work_item, title: 'decision') }

    before do
      stub_licensed_features(ai_workflows: true)
    end

    describe 'listing decisions' do
      let(:query) do
        <<~GRAPHQL
          query {
            workItem(id: "#{work_item.to_global_id}") {
              widgets {
                ... on WorkItemWidgetDecisionLog {
                  decisions { nodes { question } }
                }
              }
            }
          }
        GRAPHQL
      end

      subject(:questions) do
        post_graphql(query, token: { oauth_access_token: token })

        graphql_data_at(:work_item, :widgets).flat_map do |widget|
          Array(widget.dig('decisions', 'nodes'))
        end.pluck('question')
      end

      it { is_expected.to be_empty }

      context 'when the token is bound to another flow' do
        let(:workflow) { other_workflow }

        it { is_expected.to contain_exactly('decision') }
      end
    end

    describe 'changing a decision' do
      using RSpec::Parameterized::TableSyntax

      where(:mutation_name, :args) do
        :work_item_decision_update  | { question: 'changed' }
        :work_item_decision_archive | {}
        :work_item_decision_delete  | {}
        :work_item_decision_resolve | {}
      end

      with_them do
        it 'is not available', :aggregate_failures do
          mutation = graphql_mutation(mutation_name, { id: decision.to_global_id.to_s, **args }, 'errors')

          expect { post_graphql_mutation(mutation, token: { oauth_access_token: token }) }
            .not_to change { WorkItems::Decision.find_by(id: decision.id)&.attributes }

          expect_graphql_errors_to_include('The resource that you are attempting to access does not exist')
        end
      end
    end
  end

  describe 'GraphQL note by id' do
    it 'does not return the internal note', :aggregate_failures do
      post_graphql(%(query { note(id: "#{internal_note.to_global_id}") { body } }),
        token: { oauth_access_token: token })

      expect(graphql_data_at(:note)).to be_nil

      post_graphql(%(query { note(id: "#{public_note.to_global_id}") { body } }),
        token: { oauth_access_token: token })

      expect(graphql_data_at(:note, :body)).to eq('public note')
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Note.postingUser', feature_category: :duo_agent_platform do
  include GraphqlHelpers

  let_it_be(:project) { create(:project) }
  let_it_be(:session_user) { create(:user, developer_of: project) }
  let_it_be(:viewer) { create(:user, developer_of: project) }
  let_it_be(:service_account) { create(:user, :service_account, developer_of: project) }
  let_it_be(:issue) { create(:issue, project: project) }
  let_it_be(:workflow) do
    create(:duo_workflows_workflow, project: project, user: session_user, service_account: service_account)
  end

  let(:fields) { 'postingUser { id }' }

  def session_note(author: session_user, session: workflow)
    create(:note, project: project, noteable: issue, author: author).tap do |note|
      create(:duo_workflows_workflow_note, workflow: session, note: note, link_type: :created)
    end
  end

  def posting_user_of(note)
    post_graphql(graphql_query_for(:note, { id: note.to_gid }, fields), current_user: viewer)

    graphql_data_at(:note, :posting_user)
  end

  it 'returns the session service account for a note stored under the user who started the session',
    :aggregate_failures do
    expect(posting_user_of(session_note)).to eq('id' => service_account.to_gid.to_s)
    expect(graphql_errors).to be_nil
  end

  it 'is null for a session note stored under the service account' do
    expect(posting_user_of(session_note(author: service_account))).to be_nil
  end

  it 'is null for a note without a session' do
    expect(posting_user_of(create(:note, project: project, noteable: issue, author: session_user))).to be_nil
  end

  describe 'across a list of notes' do
    let(:list_query) do
      <<~GRAPHQL
        query {
          project(fullPath: "#{project.full_path}") {
            issue(iid: "#{issue.iid}") {
              notes { nodes { id #{fields} } }
            }
          }
        }
      GRAPHQL
    end

    def session_note_with_new_session
      user = create(:user, developer_of: project)
      account = create(:user, :service_account, developer_of: project)
      session = create(:duo_workflows_workflow, project: project, user: user, service_account: account)

      session_note(author: user, session: session)
    end

    it 'does not issue queries per note', :aggregate_failures do
      session_note_with_new_session
      post_graphql(list_query, current_user: viewer)

      control = ActiveRecord::QueryRecorder.new { post_graphql(list_query, current_user: viewer) }

      3.times { session_note_with_new_session }

      expect { post_graphql(list_query, current_user: viewer) }.not_to exceed_query_limit(control)
      expect(graphql_data_at(:project, :issue, :notes, :nodes).pluck('postingUser').compact.size).to eq(4)
    end
  end
end

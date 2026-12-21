# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Merge request notes Integration (fixtures)', type: :request, feature_category: :code_review_workflow do
  include JavaScriptFixturesHelpers

  let_it_be(:project) { create(:project, :repository) }
  let_it_be(:user) { create(:user, :with_namespace, maintainer_of: project) }
  let_it_be(:merge_request) { create(:merge_request, source_project: project) }
  # Authored by someone else, so the recorded can_edit comes from the maintainer role.
  let_it_be(:note) { create(:note_on_merge_request, noteable: merge_request, project: project) }
  let_it_be(:diff_note) { create(:diff_note_on_merge_request, noteable: merge_request, project: project) }

  before do
    sign_in(user)
  end

  it 'merge_request_notes/integration/discussions.json' do
    get discussions_project_merge_request_path(project, merge_request, format: :json)

    expect(response).to have_gitlab_http_status(:ok)
    expect(json_response.flat_map { |discussion| discussion['notes'] })
      .to contain_exactly(recorded_note(note), recorded_note(diff_note))
  end

  context 'with a resolved diff thread' do
    let_it_be(:resolved_note) do
      create(:diff_note_on_merge_request, noteable: merge_request, project: project,
        note: "| Markdown | Table |\n|-------|---------|\n| first | second |")
    end

    before_all do
      resolved_note.discussion.resolve!(user)
    end

    it 'merge_request_notes/integration/discussions_resolved.json' do
      get discussions_project_merge_request_path(project, merge_request, format: :json)

      discussion = json_response.find { |discussion| discussion['id'] == resolved_note.discussion_id }

      # Collapsed, so the page loads the diff lines only when the thread is expanded.
      expect(discussion).to include('resolved' => true, 'expanded' => false)
      expect(discussion['truncated_diff_lines_path']).to be_present
      expect(discussion).not_to have_key('truncated_diff_lines')
      expect(discussion['notes'].first['note_html']).to include('<table')
    end

    it 'merge_request_notes/integration/discussion_diff_lines.json' do
      get project_discussion_path(project, 'merge_requests', merge_request, resolved_note.discussion_id)

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response['truncated_diff_lines']).to be_present
    end
  end

  context 'with a suggestion' do
    let_it_be(:suggestion_note) do
      create(:diff_note_on_merge_request, noteable: merge_request, project: project,
        note: "```suggestion\n# change to a comment\n```")
    end

    before_all do
      create(:suggestion, :content_from_repo, note: suggestion_note, to_content: "# change to a comment\n")
    end

    it 'merge_request_notes/integration/discussions_with_suggestion.json' do
      get discussions_project_merge_request_path(project, merge_request, format: :json)

      recorded = json_response.flat_map { |discussion| discussion['notes'] }
        .find { |note| note['id'] == suggestion_note.id.to_s }

      expect(recorded['note_html']).to include('js-render-suggestion')
      expect(recorded['suggestions']).to contain_exactly(
        a_hash_including('appliable' => true, 'current_user' => { 'can_apply' => true })
      )
    end
  end

  context 'with agent session system notes' do
    let_it_be(:session_workflow) do
      item_version = create(:ai_catalog_item_version, item: create(:ai_catalog_item, :agent, name: 'Developer Agent'))

      create(:duo_workflows_workflow, :failed, project: project, user: user, drop_reason: 'job_failed',
        ai_catalog_item_version: item_version)
    end

    before_all do
      SystemNoteService.agent_session_started(merge_request, project, session_workflow, user, user)
      SystemNoteService.agent_session_failed(merge_request, project, session_workflow, user)
    end

    before do
      stub_licensed_features(description_diffs: true)
      stub_ee_application_setting(duo_features_enabled: true)
      allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_call_original
      allow(::Gitlab::Llm::StageCheck).to receive(:available?).with(project, :duo_workflow).and_return(true)
      allow_next_instance_of(::Ai::UserAuthorizer) do |authorizer|
        allow(authorizer).to receive(:allowed_to_use?).and_return(true)
      end

      edited_merge_request = MergeRequest.find(merge_request.id)
      edited_merge_request.update!(description: 'Description updated by a person')
      SystemNoteService.change_description(edited_merge_request, project, user)

      edited_merge_request.update!(description: 'Description updated by the agent')
      ::Gitlab::ApplicationContext.with_context(duo_workflow_id: session_workflow.id.to_s) do
        SystemNoteService.change_description(edited_merge_request, project, user)
      end
    end

    it 'merge_request_notes/integration/discussions_with_agent_session.json' do
      get discussions_project_merge_request_path(project, merge_request, format: :json)

      notes = json_response.flat_map { |discussion| discussion['notes'] }
      session_notes = notes.select { |note| note['agent_presence'] }
      update_note = session_notes.find { |note| note['agent_session_action'].nil? }
      person_update_note = notes.find do |note|
        note['system'] && note['note'] == 'changed the description' && note['agent_presence'].nil?
      end

      expect(session_notes.pluck('agent_session_action')).to contain_exactly('started', 'failed', nil)
      expect(session_notes.pluck('agent_session_failure_reason').compact).to be_present
      expect(session_notes.map { |note| note.dig('agent_presence', 'agent_name') }.uniq).to eq(['Developer Agent'])
      expect(update_note).to include(
        'note' => 'changed the description',
        'description_version_id' => be_present,
        'description_diff_path' => be_present
      )
      expect(person_update_note).to include('description_version_id' => be_present)
      expect(Ai::DuoWorkflows::WorkflowNote.where(note_id: update_note['id']).pluck(:link_type))
        .to eq(['session_event'])
    end
  end

  context 'with two open threads' do
    let_it_be(:second_diff_note) { create(:diff_note_on_merge_request, noteable: merge_request, project: project) }

    it 'merge_request_notes/integration/discussions_two_threads.json' do
      get discussions_project_merge_request_path(project, merge_request, format: :json)

      expect(json_response.count { |discussion| discussion['resolvable'] && !discussion['resolved'] }).to eq(2)
    end
  end

  # A guest and a signed-out visitor can read the merge request only on a public project.
  shared_examples 'a viewer who cannot resolve threads' do |viewer|
    before do
      Project.find(project.id).update!(visibility_level: Gitlab::VisibilityLevel::PUBLIC)
    end

    it "merge_request_notes/integration/discussions_#{viewer}.json" do
      get discussions_project_merge_request_path(project, merge_request, format: :json)

      resolvable_note = json_response.find { |discussion| discussion['resolvable'] }['notes'].first

      expect(resolvable_note['current_user']).to include('can_resolve' => false, 'can_resolve_discussion' => false)
    end

    it "merge_request_notes/integration/merge_request_page_#{viewer}.html" do
      get project_merge_request_path(project, merge_request)

      expect(response).to have_gitlab_http_status(:ok)
      expect(response.body).to include('data-can-resolve-discussion="false"')
    end
  end

  context 'when viewed by a guest' do
    let_it_be(:guest) { create(:user, :with_namespace, guest_of: project) }

    before do
      sign_in(guest)
    end

    it_behaves_like 'a viewer who cannot resolve threads', 'guest'
  end

  context 'when signed out' do
    before do
      sign_out(user)
    end

    it_behaves_like 'a viewer who cannot resolve threads', 'signed_out'
  end

  describe 'merge request page' do
    it 'merge_request_notes/integration/merge_request_page.html' do
      get project_merge_request_path(project, merge_request)

      expect(response).to have_gitlab_http_status(:ok)
      expect(response.body).to include('id="js-vue-mr-discussions"', 'data-can-resolve-discussion="true"')
    end

    context 'when the merge request is closed' do
      before do
        MergeRequest.find(merge_request.id).close!
      end

      it 'merge_request_notes/integration/merge_request_page_closed.html' do
        get project_merge_request_path(project, merge_request)

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).to include('id="js-vue-mr-discussions"')
      end
    end
  end

  private

  # The fields reportable_note_spec.js reads. A shape change fails here instead of
  # passing the Jest spec against a stale fixture.
  def recorded_note(note)
    a_hash_including(
      'id' => note.id.to_s,
      'author' => a_hash_including('id' => note.author.id),
      'noteable_note_url' => Gitlab::UrlBuilder.build(note),
      'current_user' => a_hash_including('can_edit' => true)
    )
  end
end

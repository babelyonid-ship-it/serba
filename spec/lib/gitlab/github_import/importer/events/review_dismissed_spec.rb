# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::GithubImport::Importer::Events::ReviewDismissed, :clean_gitlab_redis_shared_state,
  feature_category: :importers do
  include Import::UserMappingHelper
  using RSpec::Parameterized::TableSyntax

  subject(:importer) { described_class.new(project, client) }

  let_it_be(:project) { create(:project, :in_group, :github_import, :import_user_mapping_enabled) }
  let_it_be(:source_user) { generate_source_user(project, 1000) }
  let_it_be(:merge_request) do
    create(:merge_request, :skip_diff_creation, source_project: project, target_project: project)
  end

  let(:client) { instance_double(Gitlab::GithubImport::Client, web_endpoint: 'https://github.com') }
  let(:dismissed_review) do
    { state: 'approved', review_id: 42, dismissal_message: 'Outdated, @someone please re-review' }
  end

  let(:issue) { { number: merge_request.iid, pull_request: true } }
  let(:actor) { { id: source_user.source_user_identifier, login: source_user.source_username } }
  let(:issue_event) do
    Gitlab::GithubImport::Representation::IssueEvent.from_json_hash(
      id: 1196850910,
      actor: actor,
      event: 'review_dismissed',
      created_at: '2022-07-27T14:41:11Z',
      dismissed_review: dismissed_review,
      issue: issue
    )
  end

  before do
    allow_next_instance_of(Gitlab::GithubImport::IssuableFinder) do |finder|
      allow(finder).to receive(:database_id).and_return(merge_request.id)
    end
  end

  it 'creates a note by the dismisser with the reason, and returns its ID', :aggregate_failures do
    note_id = nil

    expect { note_id = importer.execute(issue_event) }.to change { merge_request.notes.count }.by(1)

    note = merge_request.notes.last
    expect(note).to have_attributes(
      id: note_id,
      note: "**Review dismissed:** Approved\n\nOutdated, `@someone` please re-review",
      author_id: source_user.mapped_user_id,
      system: false,
      created_at: Time.zone.parse('2022-07-27T14:41:11Z'),
      updated_at: Time.zone.parse('2022-07-27T14:41:11Z'),
      imported_from: 'github'
    )
    expect(placeholder_user_references(Import::SOURCE_GITHUB, project.import_state.id)).to contain_exactly(
      ['Note', note.id, 'author_id', source_user.id]
    )
  end

  where(:dismissed_review, :body) do
    { state: 'changes_requested', dismissal_message: 'Fixed' } | "**Review dismissed:** Changes requested\n\nFixed"
    { state: 'commented', dismissal_message: '' }              | '**Review dismissed:** Commented'
    { dismissal_message: 'Fixed' }                             | "**Review dismissed**\n\nFixed"
    nil                                                        | '**Review dismissed**'
    { state: 'approved', dismissal_message: nil, dismissal_commit_id: 'b4999990' } |
      "**Review dismissed:** Approved\n\nDismissed as stale by commit b4999990."
  end

  with_them do
    it 'states what GitHub gave about the review' do
      importer.execute(issue_event)

      expect(merge_request.notes.last.note).to eq(body)
    end
  end

  context 'when the event is on an issue' do
    let(:issue) { { number: 1, pull_request: false } }

    it 'creates no note and returns nil' do
      expect { expect(importer.execute(issue_event)).to be_nil }.not_to change { Note.count }
    end
  end

  context 'when the GitHub user who dismissed the review was deleted' do
    let(:actor) { nil }

    it 'creates the note for the ghost user' do
      expect { importer.execute(issue_event) }.to change { merge_request.notes.count }.by(1)

      expect(merge_request.notes.last).to have_attributes(
        note: "**Review dismissed:** Approved\n\nOutdated, `@someone` please re-review",
        author_id: Users::Internal.in_organization(project.organization).ghost.id
      )
    end
  end
end

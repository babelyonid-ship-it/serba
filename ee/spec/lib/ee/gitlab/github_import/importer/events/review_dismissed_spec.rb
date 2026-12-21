# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::GithubImport::Importer::Events::ReviewDismissed, feature_category: :importers do
  include Import::UserMappingHelper

  let_it_be_with_reload(:project) { create(:project, :in_group, :github_import, :import_user_mapping_enabled) }
  let_it_be(:source_user) { generate_source_user(project, 1000) }
  let_it_be(:merge_request) do
    create(:merge_request, :skip_diff_creation, source_project: project, target_project: project)
  end

  let(:client) { instance_double(Gitlab::GithubImport::Client, web_endpoint: 'https://github.com') }
  let(:continuous_sync) { true }
  let(:event_id) { 1_196_850_910 }
  let(:created_at) { '2022-07-27T14:41:11Z' }

  let(:issue_event) do
    Gitlab::GithubImport::Representation::IssueEvent.new(
      id: event_id,
      actor: { id: source_user.source_user_identifier, login: source_user.source_username },
      event: 'review_dismissed',
      created_at: created_at,
      dismissed_review: { state: 'approved', review_id: 42, dismissal_message: 'Outdated' },
      issue: { number: merge_request.iid, pull_request: true }
    )
  end

  subject(:importer) { described_class.new(project, client) }

  before do
    project.build_or_assign_import_data(data: { 'optional_stages' => { 'continuous_sync' => continuous_sync } }).save!

    allow_next_instance_of(Gitlab::GithubImport::IssuableFinder) do |finder|
      allow(finder).to receive(:database_id).and_return(merge_request.id)
    end
  end

  context 'with a provisioning sync repository' do
    let_it_be_with_reload(:repository) { create(:import_sync_repository, :oauth, project: project) }

    it 'maps the created note' do
      expect { importer.execute(issue_event) }.to change { Note.count }.by(1)

      expect(Import::Sync::ExternalObject.where(project_id: project.id).to_a).to contain_exactly(
        have_attributes(
          repository: repository,
          kind: 'review_dismissal',
          provider_object_xid: event_id,
          provider_updated_at: Time.zone.parse(created_at),
          note: merge_request.notes.last
        )
      )
    end

    it 'inserts no second note when the job is retried, and returns the mapped note ID' do
      note_id = importer.execute(issue_event)
      retried_note_id = nil

      expect { retried_note_id = described_class.new(project, client).execute(issue_event) }
        .to not_change { Note.count }.and not_change { Import::Sync::ExternalObject.count }
      expect(retried_note_id).to eq(note_id)
    end

    it 'rolls the note back when the mapping cannot be written' do
      allow(Import::Sync::ExternalObject).to receive(:record!).and_raise(ActiveRecord::StatementInvalid)

      expect { importer.execute(issue_event) }.to raise_error(ActiveRecord::StatementInvalid)
        .and not_change { Note.count }
    end

    context 'when the event is on an issue' do
      let(:issue_event) do
        Gitlab::GithubImport::Representation::IssueEvent.new(
          id: event_id, event: 'review_dismissed', created_at: created_at, issue: { number: 1, pull_request: false }
        )
      end

      it 'creates no note and no mapping' do
        expect { importer.execute(issue_event) }
          .to not_change { Note.count }.and not_change { Import::Sync::ExternalObject.count }
      end
    end

    context 'when continuous sync is disabled for the import' do
      let(:continuous_sync) { false }

      it 'writes no mapping' do
        expect { importer.execute(issue_event) }.to change { Note.count }.by(1)
          .and not_change { Import::Sync::ExternalObject.count }
      end
    end
  end

  context 'without a sync repository' do
    it 'writes no mapping and does not query the mappings' do
      recorder = ActiveRecord::QueryRecorder.new { importer.execute(issue_event) }

      expect(recorder.log.grep(/import_sync_external_objects/)).to be_empty
      expect(merge_request.notes.count).to eq(1)
    end
  end
end

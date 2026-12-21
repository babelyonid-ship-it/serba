# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::BlSecurity::FindingsNoteService, feature_category: :vulnerability_management do
  let_it_be_with_reload(:project) { create(:project, :repository, :public) }
  let_it_be_with_reload(:merge_request) { create(:merge_request, source_project: project, target_project: project) }
  let_it_be(:pipeline) { create(:ci_pipeline, :success, project: project, ref: merge_request.source_branch) }

  let_it_be(:build) { create(:ci_build, :success, pipeline: pipeline, project: project) }
  let_it_be(:scanner) do
    create(:vulnerabilities_scanner, project: project, external_id: 'gitlab_bl_security_analyzer')
  end

  let_it_be(:security_scan) do
    create(:security_scan, scan_type: :sast, status: :succeeded, build: build, pipeline: pipeline, project: project)
  end

  let(:notes) { Note.where(noteable: merge_request, system: false) }

  before do
    create(:security_finding, scan: security_scan, scanner_id: scanner.id, severity: :high,
      finding_data: { 'name' => 'Missing ownership check', 'location' => { 'file' => 'order.rb', 'start_line' => 42 } })
  end

  it 'posts one internal note as the security bot', :aggregate_failures do
    expect { described_class.execute(security_scan, merge_request) }.to change { notes.count }.by(1)

    note = notes.last
    expect(note.note).to include('Missing ownership check')
    expect(note).to be_internal
    expect(note.author).to be_security_bot
  end

  it 'still posts when another user wrote the marker #security' do
    create(:note, noteable: merge_request, project: project,
      note: Security::BlSecurity::FindingsNote.marker(security_scan))

    expect { described_class.execute(security_scan, merge_request) }.to change { notes.count }.by(1)
  end

  it 'posts the note once when the scan is stored again' do
    described_class.execute(security_scan, merge_request)

    expect { described_class.execute(security_scan, merge_request) }.not_to change { notes.count }
  end

  it 'posts an internal note on a private project too' do
    project.update!(visibility_level: Gitlab::VisibilityLevel::PRIVATE)
    described_class.execute(security_scan, merge_request)

    expect(notes.last).to be_internal
  end

  it 'posts a normal note when the flow does not opt in' do
    allow(Ai::Catalog::FoundationalFlow.bl_security_experimental).to receive(:force_internal_findings).and_return(false)
    described_class.execute(security_scan, merge_request)

    expect(notes.last).not_to be_internal
  end

  it 'posts nothing when no finding is new' do
    allow_next_instance_of(Security::BlSecurity::FindingsNote) { |note| allow(note).to receive(:new_findings).and_return([]) }

    expect { described_class.execute(security_scan, merge_request) }.not_to change { Note.count }
  end

  it 'tracks a failure, raising it only in development and test' do
    allow(Notes::CreateService).to receive(:new).and_raise(ActiveRecord::StatementInvalid)
    expect(Gitlab::ErrorTracking).to receive(:track_and_raise_for_dev_exception)
      .with(an_instance_of(ActiveRecord::StatementInvalid), security_scan_id: security_scan.id,
        merge_request_id: merge_request.id)

    expect(described_class.execute(security_scan, merge_request)).to be_nil
  end

  it 'posts nothing and tracks it when the security bot cannot post an internal note', :aggregate_failures do
    # A banned author hides the merge request, so the security bot cannot read it or mark notes internal.
    merge_request.update!(author: create(:user, :banned))
    expect(Gitlab::ErrorTracking).to receive(:track_exception)
      .with(an_instance_of(described_class::NoteNotSavedError), security_scan_id: security_scan.id,
        merge_request_id: merge_request.id)

    expect { described_class.execute(security_scan, merge_request) }.not_to change { notes.count }
  end

  it 'tracks a note that was not saved' do
    allow_next_instance_of(Notes::CreateService) { |service| allow(service).to receive(:execute).and_return(Note.new) }
    expect(Gitlab::ErrorTracking).to receive(:track_exception)
      .with(an_instance_of(described_class::NoteNotSavedError), security_scan_id: security_scan.id,
        merge_request_id: merge_request.id)

    expect(described_class.execute(security_scan, merge_request)).to be_nil
  end
end

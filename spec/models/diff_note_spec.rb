# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DiffNote, feature_category: :code_review_workflow do
  include RepoHelpers

  # Creating a note touches its noteable once the 1 minute ThrottledTouch interval has passed,
  # which raises FrozenError on a frozen `let_it_be` record in slow runs.
  let_it_be_with_reload(:merge_request) { create(:merge_request) }
  let_it_be(:project) { merge_request.project }
  let_it_be(:commit) { project.commit(sample_commit.id) }
  let_it_be(:diff_project) { create(:project, :repository) }
  let_it_be(:diff_mr) do
    create(:merge_request, source_project: diff_project, target_project: diff_project)
  end

  let_it_be(:path) { "files/ruby/popen.rb" }
  let_it_be(:design_diff_note) { create(:diff_note_on_design) }

  let(:diff_refs) { merge_request.diff_refs }
  let!(:position) do
    Gitlab::Diff::Position.new(
      old_path: path,
      new_path: path,
      old_line: nil,
      new_line: 14,
      diff_refs: diff_refs
    )
  end

  let!(:new_position) do
    Gitlab::Diff::Position.new(
      old_path: path,
      new_path: path,
      old_line: 16,
      new_line: 22,
      diff_refs: diff_refs
    )
  end

  let(:persisted_diff_note) do
    create(:diff_note_on_merge_request, project: project, position: position, noteable: merge_request)
  end

  subject(:stubbed_diff_note) do
    build_stubbed(:diff_note_on_merge_request, project: project, position: position, original_position: position,
      noteable: merge_request)
  end

  describe 'validations' do
    it_behaves_like 'a valid diff positionable note' do
      subject { build(:diff_note_on_commit, project: project, commit_id: commit_id, position: position) }
    end

    context 'when the position has a line_range' do
      let(:line_range_endpoint) { { 'line_code' => 'abc_1_14', 'type' => 'new', 'old_line' => nil, 'new_line' => 14 } }
      let(:position) do
        Gitlab::Diff::Position.new(old_path: path, new_path: path, old_line: nil, new_line: 14,
          line_range: { 'start' => line_range_endpoint, 'end' => line_range_endpoint }, diff_refs: diff_refs)
      end

      it 'traces the line_code when no line_code is not already set' do
        note = build(:diff_note_on_merge_request, project: project, position: position, noteable: merge_request)

        expect(note.position).to receive(:line_code).and_return('new_line_code')

        note.valid?

        expect(note.line_code).to eq('new_line_code')
      end

      it 'does not trace the line code when already set' do
        note = build(:diff_note_on_merge_request, project: project, position: position, noteable: merge_request,
          line_code: 'test_line_code')

        expect(note.position).not_to receive(:line_code)

        note.valid?

        expect(note.line_code).to eq('test_line_code')
      end
    end

    it 'does not trace the line code when position is nil', :aggregate_failures do
      note = build(:diff_note_on_merge_request, project: project, position: position, noteable: merge_request)
      allow(note).to receive(:position).and_return(nil)

      expect { note.send(:set_line_code) }.not_to raise_error
      expect(note.line_code).to be_nil
    end

    it "is not valid when noteable is empty" do
      note = build(:diff_note_on_merge_request, project: project, noteable: nil)

      note.valid?

      expect(note.errors[:noteable]).to include("doesn't support new-style diff notes")
    end

    context 'when diff note is set on SHA256 repository' do
      let(:feature_branch) { 'feature' }
      let(:target_branch) { 'master' }
      let(:project) do
        create(
          :project,
          :custom_repo,
          object_format: Repository::FORMAT_SHA256,
          files: { 'README.md' => 'Test' }
        ).tap do |p|
          p.repository.create_file(p.creator, 'foo', 'bar', message: 'Add foo', branch_name: feature_branch)
        end
      end

      let(:merge_request) do
        create(
          :merge_request,
          source_project: project,
          source_branch: feature_branch,
          target_branch: target_branch
        )
      end

      let(:position) do
        Gitlab::Diff::Position.new(
          old_path: 'foo',
          new_path: 'foo',
          old_line: nil,
          new_line: 1,
          diff_refs: merge_request.diff_refs
        )
      end

      it 'creates a note without an error' do
        note = build(:diff_note_on_merge_request, project: project, position: position, noteable: merge_request)

        expect(note).to be_valid
      end
    end

    context 'when importing' do
      it "does not check if it's supported" do
        note = build(:diff_note_on_merge_request, project: project, noteable: merge_request)
        note.importing = true
        note.valid?

        expect(note.errors.full_messages).not_to include(
          "Noteable doesn't support new-style diff notes"
        )
      end
    end
  end

  describe "#position=" do
    context "when provided a string" do
      it "sets the position" do
        stubbed_diff_note.position = new_position.to_json

        expect(stubbed_diff_note.position).to eq(new_position)
      end
    end

    context "when provided a hash" do
      it "sets the position" do
        stubbed_diff_note.position = new_position.to_h

        expect(stubbed_diff_note.position).to eq(new_position)
      end
    end

    context "when provided a position object" do
      it "sets the position" do
        stubbed_diff_note.position = new_position

        expect(stubbed_diff_note.position).to eq(new_position)
      end
    end
  end

  describe "#original_position=" do
    context "when provided a string" do
      it "sets the original position" do
        stubbed_diff_note.original_position = new_position.to_json

        expect(stubbed_diff_note.original_position).to eq(new_position)
      end
    end

    context "when provided a hash" do
      it "sets the original position" do
        stubbed_diff_note.original_position = new_position.to_h

        expect(stubbed_diff_note.original_position).to eq(new_position)
      end
    end

    context "when provided a position object" do
      it "sets the original position" do
        stubbed_diff_note.original_position = new_position

        expect(stubbed_diff_note.original_position).to eq(new_position)
      end
    end
  end

  describe '#create_diff_file callback' do
    context 'on merge request' do
      let(:position) do
        Gitlab::Diff::Position.new(
          old_path: "files/ruby/popen.rb",
          new_path: "files/ruby/popen.rb",
          old_line: nil,
          new_line: 9,
          line_range: { 'start' => line_range_endpoint, 'end' => line_range_endpoint },
          diff_refs: merge_request.diff_refs
        )
      end

      let(:line_range_endpoint) { { 'line_code' => line_code, 'type' => 'new', 'old_line' => nil, 'new_line' => 9 } }

      let(:diff_file_from_repository) do
        position.diff_file(project.repository)
      end

      let(:diff_file) do
        diffs = merge_request.diffs
        raw_diff = diffs.diffable.raw_diffs(diffs.diff_options.merge(paths: ['files/ruby/popen.rb'])).first
        Gitlab::Diff::File.new(
          raw_diff,
          repository: diffs.project.repository,
          diff_refs: diffs.diff_refs,
          fallback_diff_refs: diffs.fallback_diff_refs
        )
      end

      let(:diff_line) { diff_file.diff_lines.first }

      let(:line_code) { '2f6fcd96b88b36ce98c38da085c795a27d92a3dd_15_14' }

      subject(:built_diff_note) do
        build(:diff_note_on_merge_request, project: project, position: position, noteable: merge_request)
      end

      before do
        allow(built_diff_note.position).to receive(:line_code)
          .and_return('2f6fcd96b88b36ce98c38da085c795a27d92a3dd_15_14')
      end

      context 'when diffs are already created' do
        before do
          allow(built_diff_note).to receive(:created_at_diff?).and_return(true)
        end

        context 'when diff_file is found in persisted diffs' do
          before do
            allow(merge_request).to receive_message_chain(:diffs, :diff_files, :first).and_return(diff_file)
          end

          context 'when importing' do
            before do
              built_diff_note.importing = true
              built_diff_note.line_code = line_code
            end

            context 'when diff_line is found in persisted diff_file' do
              before do
                allow(diff_file).to receive(:line_for_position).with(position).and_return(diff_line)
              end

              it 'creates a diff note file' do
                built_diff_note.save!
                expect(built_diff_note.note_diff_file).to be_present
              end

              context 'with sharding key' do
                it 'syncs project_id sharding key for `note_diff_file`' do
                  built_diff_note.save!
                  built_diff_note.update_column(:namespace_id, nil)

                  expect(built_diff_note.note_diff_file.reload.namespace_id).to eq(project.project_namespace_id)
                end

                it 'syncs namespace_id sharding key for `note_diff_file`' do
                  built_diff_note.save!
                  built_diff_note.update_columns(namespace_id: project.project_namespace_id, project_id: nil)

                  expect(built_diff_note.note_diff_file.reload.namespace_id).to eq(built_diff_note.namespace_id)
                end
              end
            end

            context 'when diff_line is not found in persisted diff_file' do
              before do
                allow(diff_file).to receive(:line_for_position).and_return(nil)
              end

              it_behaves_like 'a valid diff note with after commit callback'
            end
          end

          context 'when not importing' do
            context 'when diff_line is not found' do
              before do
                allow(diff_file).to receive(:line_for_position).with(position).and_return(nil)
              end

              it 'raises an error' do
                expect { built_diff_note.save! }.to raise_error(
                  ::DiffNote::NoteDiffFileCreationError,
                  "Failed to find diff line for: #{diff_file.file_path}, " \
                    "old_line: #{position.old_line}" \
                    ", new_line: #{position.new_line} (MR: #{merge_request.iid})"
                )
              end
            end

            context 'when diff_line is found' do
              before do
                allow(diff_file).to receive(:line_for_position).with(position).and_return(diff_line)
              end

              it 'creates a diff note file' do
                built_diff_note.save!
                expect(built_diff_note.reload.note_diff_file).to be_present
                expect(built_diff_note.note_diff_file.namespace_id).to eq(built_diff_note.project.project_namespace_id)
              end
            end
          end
        end

        context 'when diff file is not found in persisted diffs' do
          before do
            allow_next_instance_of(Gitlab::Diff::FileCollection::MergeRequestDiff) do |merge_request_diff|
              allow(merge_request_diff).to receive(:diff_files).and_return([])
            end
          end

          it_behaves_like 'a valid diff note with after commit callback'
        end
      end

      context 'when diffs are not already created' do
        before do
          allow(built_diff_note).to receive(:created_at_diff?).and_return(false)
        end

        it_behaves_like 'a valid diff note with after commit callback'
      end

      it 'does not create diff note file if it is a reply' do
        diff_note = create(:diff_note_on_merge_request, project: project, noteable: merge_request)

        expect { create(:diff_note_on_merge_request, noteable: merge_request, in_reply_to: diff_note) }
          .not_to change { NoteDiffFile.count }
      end
    end

    context 'on commit' do
      let_it_be_with_reload(:diff_note) { create(:diff_note_on_commit, project: project) }

      it 'creates a diff note file' do
        expect(diff_note.reload.note_diff_file).to be_present
        expect(diff_note.note_diff_file.namespace_id).to eq(project.project_namespace_id)
      end

      it 'does not create diff note file if it is a reply' do
        expect { create(:diff_note_on_commit, in_reply_to: diff_note) }
          .not_to change { NoteDiffFile.count }
      end
    end
  end

  describe '#diff_file', :clean_gitlab_redis_shared_state do
    context 'when note_diff_file association exists' do
      subject(:persisted_note) { persisted_diff_note }

      it 'returns persisted diff file data' do
        diff_file = persisted_note.diff_file

        expect(diff_file.diff.to_hash.with_indifferent_access)
          .to include(persisted_note.note_diff_file.to_hash)
      end
    end

    context 'when the discussion was created in the diff' do
      it 'returns correct diff file' do
        diff_file = stubbed_diff_note.diff_file

        expect(diff_file.old_path).to eq(position.old_path)
        expect(diff_file.new_path).to eq(position.new_path)
        expect(diff_file.diff_refs).to eq(position.diff_refs)
      end
    end

    context 'when discussion is outdated or not created in the diff' do
      let(:diff_refs) { project.commit(sample_commit.id).diff_refs }
      let(:position) do
        Gitlab::Diff::Position.new(
          old_path: "files/ruby/popen.rb",
          new_path: "files/ruby/popen.rb",
          old_line: nil,
          new_line: 14,
          diff_refs: diff_refs
        )
      end

      it 'returns the correct diff file' do
        diff_file = stubbed_diff_note.diff_file

        expect(diff_file.old_path).to eq(position.old_path)
        expect(diff_file.new_path).to eq(position.new_path)
        expect(diff_file.diff_refs).to eq(position.diff_refs)
      end
    end

    context 'for note diff file creation enqueuing' do
      subject(:persisted_note) { persisted_diff_note }

      it 'enqueues CreateNoteDiffFileWorker if it is the first note of a discussion' do
        persisted_note.note_diff_file.destroy!

        expect(CreateNoteDiffFileWorker).to receive(:perform_async).with(persisted_note.id)

        persisted_note.reload.diff_file
      end

      it 'does not enqueues CreateNoteDiffFileWorker if not first note of a discussion' do
        diff_note = create(:diff_note_on_merge_request, project: project, noteable: merge_request)
        reply_diff_note = create(:diff_note_on_merge_request, in_reply_to: diff_note)

        expect(CreateNoteDiffFileWorker).not_to receive(:perform_async).with(reply_diff_note.id)

        reply_diff_note.reload.diff_file
      end
    end

    context 'when noteable is a Design' do
      it 'does not return a diff file' do
        expect(design_diff_note.diff_file).to be_nil
      end
    end

    context 'when noteable is nil' do
      it 'does not return a diff file' do
        diff_note = build(:diff_note_on_commit, noteable: nil)

        expect(diff_note.diff_file).to be_nil
      end
    end

    context 'when original_position is nil and there is no persisted note_diff_file' do
      before do
        allow(stubbed_diff_note).to receive_messages(original_position: nil, note_diff_file: nil)
      end

      it 'returns nil without raising', :aggregate_failures do
        expect { stubbed_diff_note.diff_file(create_missing_diff_file: false) }.not_to raise_error
        expect(stubbed_diff_note.diff_file(create_missing_diff_file: false)).to be_nil
      end
    end
  end

  describe '#latest_diff_file' do
    context 'when noteable is a Design' do
      it 'does not return a diff file' do
        expect(design_diff_note.latest_diff_file).to be_nil
      end
    end

    context 'when position is nil' do
      before do
        allow(stubbed_diff_note).to receive(:position).and_return(nil)
      end

      it 'returns nil without raising', :aggregate_failures do
        expect { stubbed_diff_note.latest_diff_file }.not_to raise_error
        expect(stubbed_diff_note.latest_diff_file).to be_nil
      end
    end

    context 'when base_sha does not resolve to a commit' do
      let(:diff_note) do
        create(:diff_note_on_merge_request, noteable: merge_request, project: project).tap do |note|
          broken_position = Gitlab::Diff::Position.new(note.position.to_h.merge(base_sha: 'origin/main'))
          note.update_columns(original_position: broken_position, position: broken_position)
        end
      end

      it 'returns nil and tracks the error', :aggregate_failures do
        note = described_class.find(diff_note.id)

        expect(Gitlab::ErrorTracking).to receive(:track_exception)
          .with(instance_of(GRPC::FailedPrecondition), note_id: note.id).once

        expect(note.latest_diff_file).to be_nil
        expect(note.latest_diff_file_path).to be_nil
      end
    end
  end

  describe "#diff_line" do
    it "returns the correct diff line" do
      diff_line = stubbed_diff_note.diff_line

      expect(diff_line.added?).to be true
      expect(diff_line.new_line).to eq(position.formatter.new_line)
      expect(diff_line.text).to eq("+    vars = {")
    end
  end

  describe "#line_code" do
    subject(:persisted_note) { persisted_diff_note }

    it "returns the correct line code" do
      line_code = Gitlab::Git.diff_line_code(position.file_path, position.formatter.new_line, 15)

      expect(persisted_note.line_code).to eq(line_code)
    end
  end

  describe "#active?" do
    context "when noteable is a commit" do
      subject(:built_diff_note) { build(:diff_note_on_commit, project: project, position: position) }

      it "returns true" do
        expect(built_diff_note.active?).to be true
      end
    end

    context "when noteable is a merge request" do
      context "when the merge request's diff refs match that of the diff note" do
        it "returns true" do
          expect(stubbed_diff_note.active?).to be true
        end
      end

      context "when the merge request's diff refs don't match that of the diff note" do
        before do
          allow(stubbed_diff_note.noteable).to receive(:diff_refs).and_return(commit.diff_refs)
        end

        it "returns false" do
          expect(stubbed_diff_note.active?).to be false
        end
      end
    end
  end

  describe "creation" do
    describe "updating of position" do
      context "when noteable is a commit" do
        let(:diff_refs) { commit.diff_refs }

        subject { create(:diff_note_on_commit, project: project, position: position, commit_id: commit.id) }

        it "doesn't update the position" do
          is_expected.to have_attributes(original_position: position, position: position)
        end
      end

      context "when noteable is a merge request" do
        subject(:persisted_note) { persisted_diff_note }

        context "when the note is active" do
          it "doesn't update the position" do
            expect(persisted_note.position).to eq(persisted_note.original_position)
            expect(persisted_note.position.to_h.except(:line_range)).to eq(position.to_h.except(:line_range))
          end
        end

        context "when the note is outdated" do
          before do
            allow(merge_request).to receive(:diff_refs).and_return(commit.diff_refs)
          end

          it "updates the position" do
            expect(persisted_note.original_position.to_h.except(:line_range)).to eq(position.to_h.except(:line_range))
            expect(persisted_note.position.to_h.except(:line_range)).not_to eq(position.to_h.except(:line_range))
          end
        end
      end
    end
  end

  describe 'default line_range on create' do
    def single_line_range(line_code, position)
      endpoint = { 'line_code' => line_code, 'type' => position.type, 'old_line' => position.old_line,
                   'new_line' => position.new_line }

      { 'start' => endpoint, 'end' => endpoint }
    end

    subject(:note) { persisted_diff_note }

    it 'stores a single-line range on the anchor line', :aggregate_failures do
      expect(note.line_code).to be_present
      expect(note.position.line_range).to eq(single_line_range(note.line_code, position))
      expect(note.original_position.line_range).to eq(note.position.line_range)
      expect(note.position).not_to be_multiline
    end

    context 'when a line_range is given' do
      let(:line_range) do
        {
          'start' => { 'line_code' => 'abc_1_12', 'type' => nil, 'old_line' => 1, 'new_line' => 12 },
          'end' => { 'line_code' => 'abc_1_14', 'type' => 'new', 'old_line' => nil, 'new_line' => 14 }
        }
      end

      let(:position) do
        Gitlab::Diff::Position.new(old_path: path, new_path: path, old_line: nil, new_line: 14,
          line_range: line_range, diff_refs: diff_refs)
      end

      it 'keeps it' do
        expect(note.original_position.line_range).to eq(line_range)
      end
    end

    context 'when the position diff refs are older than the merge request' do
      before do
        allow(merge_request).to receive(:diff_refs).and_return(commit.diff_refs)
      end

      it 'anchors the original position as sent and traces the range with the position', :aggregate_failures do
        expect(note.position).not_to eq(note.original_position)
        expect(note.original_position.line_range)
          .to eq(single_line_range(position.line_code(project.repository), position))
        expect(note.position.line_range).to eq(single_line_range(note.line_code, note.position))
      end
    end

    context 'when replying to a thread without a line_range' do
      let(:first_note) { persisted_diff_note }

      before do
        first_note.update_columns(position: position, original_position: position)
      end

      it 'keeps the position of the first note' do
        reply = create(:diff_note_on_merge_request, project: project, noteable: merge_request, in_reply_to: first_note)

        expect(reply.position.line_range).to be_nil
      end
    end

    context 'when importing' do
      it 'does not set a line_range' do
        note = build(:diff_note_on_merge_request, project: project, position: position, noteable: merge_request)
        note.importing = true
        note.valid?

        expect(note.position.line_range).to be_nil
      end
    end

    context 'when the noteable is a commit' do
      let(:diff_refs) { commit.diff_refs }

      it 'does not set a line_range' do
        note = create(:diff_note_on_commit, project: project, position: position, commit_id: commit.id)

        expect(note.position.line_range).to be_nil
      end
    end

    context 'when the position is on a file' do
      let(:position) do
        Gitlab::Diff::Position.new(old_path: path, new_path: path, position_type: 'file', diff_refs: diff_refs)
      end

      it 'keeps the position as sent' do
        expect(note.original_position).to eq(position)
      end
    end
  end

  describe "#discussion_id" do
    let_it_be_with_reload(:note) { create(:diff_note_on_merge_request, project: project, noteable: merge_request) }

    context "when it is newly created" do
      it "has a discussion id" do
        expect(note.discussion_id).not_to be_nil
        expect(note.discussion_id).to match(/\A\h{40}\z/)
      end
    end

    context "when it didn't store a discussion id before" do
      before do
        note.update_column(:discussion_id, nil)
      end

      it "has a discussion id" do
        # The discussion_id is set in `after_initialize`, so `reload` won't work
        reloaded_note = Note.find(note.id)

        expect(reloaded_note.discussion_id).not_to be_nil
        expect(reloaded_note.discussion_id).to match(/\A\h{40}\z/)
      end
    end
  end

  describe '#created_at_diff?' do
    let(:diff_refs) { project.commit(sample_commit.id).diff_refs }
    let(:position) do
      Gitlab::Diff::Position.new(
        old_path: "files/ruby/popen.rb",
        new_path: "files/ruby/popen.rb",
        old_line: nil,
        new_line: 14,
        diff_refs: diff_refs
      )
    end

    context "when noteable is a commit" do
      subject(:built_diff_note) { build(:diff_note_on_commit, project: project, position: position) }

      it "returns true" do
        expect(built_diff_note.created_at_diff?(diff_refs)).to be true
      end
    end

    context "when noteable is a merge request" do
      context "when the diff refs match the original one of the diff note" do
        it "returns true" do
          expect(stubbed_diff_note.created_at_diff?(diff_refs)).to be true
        end
      end

      context "when the diff refs don't match the original one of the diff note" do
        it "returns false" do
          expect(stubbed_diff_note.created_at_diff?(merge_request.diff_refs)).to be false
        end
      end

      context "when original_position is nil (corrupt YAML in the column)" do
        before do
          allow(stubbed_diff_note).to receive(:original_position).and_return(nil)
        end

        it "returns false without raising", :aggregate_failures do
          expect { stubbed_diff_note.created_at_diff?(diff_refs) }.not_to raise_error
          expect(stubbed_diff_note.created_at_diff?(diff_refs)).to be false
        end
      end
    end
  end

  describe '#positions_complete' do
    context 'when original_position is nil (corrupt YAML in the column)' do
      before do
        allow(stubbed_diff_note).to receive(:original_position).and_return(nil)
      end

      it 'adds the incomplete error rather than raising', :aggregate_failures do
        expect { stubbed_diff_note.valid? }.not_to raise_error
        expect(stubbed_diff_note.errors[:position]).to include('is incomplete')
      end
    end

    context 'when position is nil (corrupt YAML in the column)' do
      before do
        allow(stubbed_diff_note).to receive(:position).and_return(nil)
      end

      it 'adds the incomplete error rather than raising', :aggregate_failures do
        expect { stubbed_diff_note.valid? }.not_to raise_error
        expect(stubbed_diff_note.errors[:position]).to include('is incomplete')
      end
    end
  end

  describe '#position_shas_resolvable' do
    using RSpec::Parameterized::TableSyntax

    let(:shas) { {} }
    let(:note) do
      build(:diff_note_on_merge_request, project: project, noteable: merge_request,
        position: Gitlab::Diff::Position.new(position.to_h.merge(shas)))
    end

    def unresolvable_error(attribute)
      "#{attribute} must be a commit SHA that exists in the repository"
    end

    it 'is valid when every SHA is a commit in the repository' do
      expect(note).to be_valid
    end

    it 'does not look up SHAs that match the noteable diff refs' do
      expect(note.repository).not_to receive(:commit)

      expect(note).to be_valid
    end

    it 'looks up SHAs shared by several notes in Gitaly once per request', :request_store do
      allow(Gitlab::GitalyClient).to receive(:call).and_call_original
      shas = project.commit(sample_commit.id).diff_refs.then do |refs|
        { base_sha: refs.base_sha, start_sha: refs.start_sha, head_sha: refs.head_sha }
      end

      notes = Array.new(3) do
        build(:diff_note_on_merge_request, project: Project.find(project.id),
          noteable: MergeRequest.find(merge_request.id), position: Gitlab::Diff::Position.new(position.to_h.merge(shas)))
      end
      notes.each(&:valid?)

      shas.values.uniq.each do |sha|
        expect(Gitlab::GitalyClient).to have_received(:call)
          .with(anything, :commit_service, :find_commit, having_attributes(revision: sha), anything).once
      end
    end

    context 'when the note has no original position' do
      before do
        allow(note).to receive(:original_position).and_return(nil)
      end

      it 'does not look up or report any SHA' do
        expect(note.repository).not_to receive(:commit)

        note.valid?

        expect(note.errors[:position]).not_to include(a_string_matching(/must be a commit SHA/))
      end
    end

    context 'when a SHA is a truncated SHA of a commit in the repository' do
      let(:shas) do
        { base_sha: diff_refs.base_sha[0, 8], start_sha: diff_refs.start_sha[0, 8], head_sha: diff_refs.head_sha[0, 8] }
      end

      it 'is valid' do
        expect(note).to be_valid
      end
    end

    context 'when base_sha is blank' do
      let(:shas) { { base_sha: nil } }

      it 'skips the check for it' do
        note.valid?

        expect(note.errors[:position]).not_to include(unresolvable_error(:base_sha))
      end
    end

    context 'when start_sha is the blank ref of an initial commit' do
      let(:shas) { { start_sha: Gitlab::Git::SHA1_BLANK_SHA } }

      it 'skips the check for it' do
        note.valid?

        expect(note.errors[:position]).not_to include(unresolvable_error(:start_sha))
      end
    end

    context 'when the note is on an initial commit' do
      let(:initial_commit) { project.commit('1a0b36b3cdad1d2ee32457c102a8c0b7056fa863') }
      let(:note) do
        build(:diff_note_on_commit, project: project, commit_id: initial_commit.id,
          position: Gitlab::Diff::Position.new(
            old_path: 'README.md', new_path: 'README.md', old_line: nil, new_line: 1,
            diff_refs: initial_commit.diff_refs
          ))
      end

      it 'is valid with the blank ref as base_sha and start_sha' do
        expect(initial_commit.diff_refs.base_sha).to eq(project.repository.blank_ref)
        expect(note).to be_valid
      end
    end

    context 'when a SHA does not resolve to a commit' do
      where(:attribute, :sha) do
        :base_sha  | 'origin/main'
        :base_sha  | 'master'
        :base_sha  | "#{'0' * 39}1"
        :start_sha | 'origin/main'
        :start_sha | "#{'0' * 39}1"
        :head_sha  | 'origin/main'
        :head_sha  | "#{'0' * 39}2"
      end

      with_them do
        let(:shas) { { attribute => sha } }

        it 'is invalid with only the SHA error', :aggregate_failures do
          expect(note).not_to be_valid
          expect(note.errors.full_messages).to contain_exactly("Position #{unresolvable_error(attribute)}")
        end

        context 'when the note is a reply to a discussion with that SHA' do
          let(:note) do
            first_note = create(:diff_note_on_merge_request, project: project, noteable: merge_request)
            first_note.update_column(:original_position, Gitlab::Diff::Position.new(first_note.original_position.to_h.merge(shas)))

            Notes::BuildService.new(project, merge_request.author,
              note: 'reply', in_reply_to_discussion_id: first_note.discussion_id).execute
          end

          it 'is valid' do
            expect(note).to be_valid
          end
        end

        context 'when importing' do
          before do
            note.importing = true
            allow(note).to receive(:requires_diff_file_validation_during_import?).and_return(false)
          end

          it 'skips the check' do
            note.valid?

            expect(note.errors[:position]).not_to include(unresolvable_error(attribute))
          end
        end
      end
    end
  end

  describe '#supports_suggestion?' do
    context 'when noteable does not exist' do
      it 'returns false' do
        allow(stubbed_diff_note).to receive(:noteable).and_return(nil)

        expect(stubbed_diff_note.supports_suggestion?).to be(false)
      end
    end

    context 'when noteable does not support suggestions' do
      it 'returns false' do
        allow(stubbed_diff_note.noteable).to receive(:supports_suggestion?).and_return(false)

        expect(stubbed_diff_note.supports_suggestion?).to be(false)
      end
    end

    context 'when the note is on an image' do
      it 'returns false without looking up a diff file' do
        note = build_stubbed(:image_diff_note_on_merge_request, project: project, noteable: merge_request)

        expect(note).not_to receive(:latest_diff_file)
        expect(note.supports_suggestion?).to be(false)
      end
    end

    context 'when the diff file cannot be found' do
      it 'returns false' do
        allow(stubbed_diff_note).to receive(:latest_diff_file).and_return(nil)

        expect(stubbed_diff_note.supports_suggestion?).to be(false)
      end
    end

    context 'when the diff file no longer contains the note position' do
      it 'returns false' do
        diff_file = instance_double(Gitlab::Diff::File)
        allow(stubbed_diff_note).to receive(:latest_diff_file).and_return(diff_file)
        expect(diff_file).to receive(:line_for_position).with(position).and_return(nil)

        expect(stubbed_diff_note.supports_suggestion?).to be(false)
      end
    end

    context 'when the line is suggestible' do
      it 'returns true' do
        expect(stubbed_diff_note.supports_suggestion?).to be(true)
      end
    end

    context 'when line is not suggestible' do
      it 'returns false' do
        allow_next_instance_of(Gitlab::Diff::Line) do |instance|
          allow(instance).to receive(:suggestible?).and_return(false)
        end

        expect(stubbed_diff_note.supports_suggestion?).to be(false)
      end
    end
  end

  describe '#banzai_render_context' do
    let(:note) { build_stubbed(:diff_note_on_merge_request, project: project, noteable: merge_request) }

    it 'includes expected context' do
      context = note.banzai_render_context(:note)

      expect(context).to include(suggestions_filter_enabled: true, noteable: note.noteable, project: note.project)
    end
  end

  describe "image diff notes" do
    subject(:image_diff_note) { build(:image_diff_note_on_merge_request, project: project, noteable: merge_request) }

    describe "validations" do
      it { is_expected.not_to validate_presence_of(:line_code) }

      it "does not validate diff line" do
        diff_line = image_diff_note.diff_line

        expect(diff_line).to be_nil
        expect(image_diff_note).to be_valid
      end

      it "does not update the position" do
        expect(image_diff_note).not_to receive(:update_position)

        image_diff_note.save!
      end
    end

    it "returns true for on_image?" do
      expect(image_diff_note.on_image?).to be_truthy
    end
  end

  describe '#to_ability_name' do
    subject { described_class.new.to_ability_name }

    it { is_expected.to eq('note') }
  end

  describe '#shas' do
    it 'returns list of SHAs based on original_position' do
      expect(stubbed_diff_note.shas).to match_array(
        [
          position.base_sha,
          position.start_sha,
          position.head_sha
        ])
    end

    context 'when position changes' do
      before do
        stubbed_diff_note.position = new_position
      end

      it 'includes the new position SHAs' do
        expect(stubbed_diff_note.shas).to match_array(
          [
            position.base_sha,
            position.start_sha,
            position.head_sha,
            new_position.base_sha,
            new_position.start_sha,
            new_position.head_sha
          ])
      end
    end
  end

  describe '#latest_diff_file_path' do
    let(:diff_note) { create(:diff_note_on_merge_request, noteable: merge_request, project: project) }

    it 'returns the file_path of latest_diff_file' do
      expect(diff_note.latest_diff_file_path).to eq(diff_note.latest_diff_file.file_path)
    end
  end

  describe '#raw_truncated_diff_lines' do
    let(:diff_note) { build_stubbed(:diff_note_on_merge_request, noteable: merge_request, project: project) }

    before do
      allow(diff_note)
        .to receive_message_chain(:discussion, :truncated_diff_lines)
        .and_return([
          instance_double(Gitlab::Diff::Line, text: "+line 1"),
          instance_double(Gitlab::Diff::Line, text: "+line 2"),
          instance_double(Gitlab::Diff::Line, text: "-line 3")
        ])
    end

    it 'returns raw truncated diff lines' do
      expect(diff_note.raw_truncated_diff_lines).to eq("+line 1\n+line 2\n-line 3")
    end
  end

  describe '#validate_diff_file_and_line' do
    let(:modified_file_path) do
      "bar/branch-test.txt"
    end

    let(:valid_position) do
      Gitlab::Diff::Position.new(
        old_path: modified_file_path,
        new_path: modified_file_path,
        old_line: nil,
        new_line: 1,
        base_sha: diff_project.repository.commit.parent_id,
        start_sha: diff_project.repository.commit.parent_id,
        head_sha: diff_project.repository.commit.id
      )
    end

    let(:invalid_line_position) do
      Gitlab::Diff::Position.new(
        old_path: modified_file_path,
        new_path: modified_file_path,
        old_line: nil,
        new_line: 9999,
        base_sha: diff_project.repository.commit.parent_id,
        start_sha: diff_project.repository.commit.parent_id,
        head_sha: diff_project.repository.commit.id
      )
    end

    let(:diff_note) do
      build(:diff_note_on_merge_request,
        project: diff_project,
        noteable: diff_mr,
        importing: true,
        position: valid_position,
        original_position: valid_position
      )
    end

    context 'when diff file exists' do
      before do
        diff_file = valid_position.diff_file(diff_project.repository)

        allow(diff_note).to receive(:diff_file).and_return(diff_file)
      end

      it 'does not add errors when diff line exists' do
        diff_note.validate_diff_file_and_line

        expect(diff_note.errors).to be_empty
      end

      it 'adds an error when diff line does not exist' do
        diff_note.original_position = invalid_line_position

        diff_note.validate_diff_file_and_line

        expect(diff_note.errors[:base]).to include(
          "Failed to find diff line for: #{modified_file_path}, old_line: #{invalid_line_position.old_line}, " \
            "new_line: #{invalid_line_position.new_line} (MR: #{diff_mr.iid})"
        )

        expect(diff_note.errors.details[:base]).to contain_exactly(error: :missing_diff_line)
      end

      it 'adds an error when original_position is nil', :aggregate_failures do
        allow(diff_note).to receive(:original_position).and_return(nil)

        expect { diff_note.validate_diff_file_and_line }.not_to raise_error
        expect(diff_note.errors[:base]).to include(
          "Failed to find diff line for: #{modified_file_path}, old_line: , new_line:  (MR: #{diff_mr.iid})"
        )
        expect(diff_note.errors.details[:base]).to contain_exactly(error: :missing_diff_line)
      end
    end

    context 'when diff file does not exist' do
      before do
        allow(diff_note).to receive_messages(diff_file: nil, fetch_diff_file: nil)
      end

      it 'adds an error about the missing file' do
        diff_note.validate_diff_file_and_line

        expect(diff_note.errors[:base]).to include("Failed to find diff file (MR: #{diff_mr.iid})")

        expect(diff_note.errors.details[:base]).to contain_exactly(error: :missing_diff_file)
      end
    end

    context 'when the noteable is a commit' do
      let(:diff_note) do
        build(:diff_note_on_commit,
          project: diff_project,
          importing: true,
          position: valid_position,
          original_position: valid_position
        )
      end

      it 'does not add the merge request reference to a missing diff file error' do
        allow(diff_note).to receive_messages(diff_file: nil, fetch_diff_file: nil)

        diff_note.validate_diff_file_and_line

        expect(diff_note.errors[:base]).to contain_exactly("Failed to find diff file")
      end

      it 'does not add the merge request reference to a missing diff line error' do
        allow(diff_note).to receive(:diff_file).and_return(valid_position.diff_file(diff_project.repository))
        diff_note.original_position = invalid_line_position

        diff_note.validate_diff_file_and_line

        expect(diff_note.errors[:base]).to contain_exactly(
          "Failed to find diff line for: #{modified_file_path}, old_line: , " \
            "new_line: #{invalid_line_position.new_line}"
        )
      end
    end

    context 'when the merge request noteable is not available' do
      before do
        allow(diff_note).to receive_messages(noteable: nil, diff_file: nil, fetch_diff_file: nil)
      end

      it 'does not add the merge request reference', :aggregate_failures do
        expect { diff_note.validate_diff_file_and_line }.not_to raise_error

        expect(diff_note.errors[:base]).to contain_exactly("Failed to find diff file")
      end
    end
  end

  describe '#create_diff_file' do
    before do
      allow(diff_note).to receive(:should_create_diff_file?).and_return(true)
      allow(diff_note).to receive(:diff_file).with(create_missing_diff_file: false).and_return(nil)
    end

    context 'when the noteable is a commit' do
      let(:diff_note) { build(:diff_note_on_commit, project: project) }

      it 'does not include a merge request reference in the error' do
        expect { diff_note.create_diff_file }.to raise_error(
          DiffNote::NoteDiffFileCreationError,
          "Failed to find diff file"
        )
      end
    end

    context 'when the merge request noteable is not available' do
      let(:diff_note) { build(:diff_note_on_merge_request, project: project, noteable: merge_request) }

      before do
        allow(diff_note).to receive(:noteable).and_return(nil)
      end

      it 'does not include a merge request reference in the error' do
        expect { diff_note.create_diff_file }.to raise_error(
          DiffNote::NoteDiffFileCreationError,
          "Failed to find diff file"
        )
      end
    end
  end

  describe '#requires_diff_file_validation_during_import?' do
    let(:modified_file_path) do
      "bar/branch-test.txt"
    end

    let(:position) do
      Gitlab::Diff::Position.new(
        old_path: modified_file_path,
        new_path: modified_file_path,
        old_line: nil,
        new_line: 1,
        base_sha: diff_project.repository.commit.parent_id,
        start_sha: diff_project.repository.commit.parent_id,
        head_sha: diff_project.repository.commit.id
      )
    end

    let(:diff_note) do
      build(:diff_note_on_merge_request,
        project: diff_project,
        noteable: diff_mr,
        position: position,
        original_position: position
      )
    end

    before do
      diff_note.importing = true
      allow(diff_note).to receive(:should_create_diff_file?).and_return(true)
    end

    it 'returns true when both importing? and should_create_diff_file? are true' do
      expect(diff_note.requires_diff_file_validation_during_import?).to be(true)
    end

    it 'returns false when importing? is false' do
      diff_note.importing = false

      expect(diff_note.requires_diff_file_validation_during_import?).to be(false)
    end

    it 'returns false when should_create_diff_file? is false' do
      allow(diff_note).to receive(:should_create_diff_file?).and_return(false)

      expect(diff_note.requires_diff_file_validation_during_import?).to be(false)
    end

    it 'returns false when both importing? and should_create_diff_file? are false' do
      diff_note.importing = false
      allow(diff_note).to receive(:should_create_diff_file?).and_return(false)

      expect(diff_note.requires_diff_file_validation_during_import?).to be(false)
    end
  end

  describe '#enqueue_keep_around_commits' do
    let(:note) { build_stubbed(:diff_note_on_merge_request, project: project, noteable: merge_request) }

    it 'enqueues KeepAroundRefsWorker' do
      expect(MergeRequests::KeepAroundRefsWorker).to receive(:perform_async).with(
        [note.project.id],
        note.shas,
        "#{note.noteable_type}/#{note.class.name}"
      )

      note.send(:enqueue_keep_around_commits)
    end
  end
end

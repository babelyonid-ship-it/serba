# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Issues::DuplicateService, feature_category: :team_planning do
  let(:user) { create(:user) }
  let(:canonical_project) { create(:project) }
  let(:duplicate_project) { create(:project) }

  let(:canonical_issue) { create(:issue, project: canonical_project) }
  let(:duplicate_issue) { create(:issue, project: duplicate_project) }

  subject(:duplicate_service) { described_class.new(container: duplicate_project, current_user: user) }

  describe '#execute' do
    context 'when the issues passed are the same' do
      it 'does nothing' do
        expect(duplicate_service).not_to receive(:close_service)
        expect(SystemNoteService).not_to receive(:mark_duplicate_issue)
        expect(SystemNoteService).not_to receive(:mark_canonical_issue_of_duplicate)

        duplicate_service.execute(duplicate_issue, duplicate_issue)
      end
    end

    context 'when the user cannot update the duplicate issue' do
      before do
        canonical_project.add_reporter(user)
      end

      it 'does nothing' do
        expect(duplicate_service).not_to receive(:close_service)
        expect(SystemNoteService).not_to receive(:mark_duplicate_issue)
        expect(SystemNoteService).not_to receive(:mark_canonical_issue_of_duplicate)

        duplicate_service.execute(duplicate_issue, canonical_issue)
      end
    end

    context 'when the user cannot comment on the canonical issue' do
      before do
        duplicate_project.add_reporter(user)
      end

      it 'does nothing' do
        expect(duplicate_service).not_to receive(:close_service)
        expect(SystemNoteService).not_to receive(:mark_duplicate_issue)
        expect(SystemNoteService).not_to receive(:mark_canonical_issue_of_duplicate)

        duplicate_service.execute(duplicate_issue, canonical_issue)
      end
    end

    context 'when the user can comment on but cannot update the canonical issue' do
      let_it_be(:user) { create(:user) }
      let_it_be(:canonical_project) { create(:project, :public) }

      before do
        duplicate_project.add_reporter(user)
      end

      shared_examples 'marks only the duplicate issue' do
        it 'closes and marks the duplicate issue without the duplicate note on the canonical issue #security' do
          expect(SystemNoteService).to receive(:mark_duplicate_issue).and_call_original
          expect(SystemNoteService).not_to receive(:mark_canonical_issue_of_duplicate)

          duplicate_service.execute(duplicate_issue, canonical_issue)

          expect(duplicate_issue.reload).to be_closed
          expect(duplicate_issue.duplicated_to).to eq(canonical_issue)
        end
      end

      it_behaves_like 'marks only the duplicate issue'

      context 'when the user is a guest of the canonical project' do
        before_all do
          canonical_project.add_guest(user)
        end

        it_behaves_like 'marks only the duplicate issue'
      end
    end

    context 'when the user authored the canonical issue but is not a member of its project' do
      let_it_be(:canonical_project) { create(:project, :public) }
      let(:canonical_issue) { create(:issue, project: canonical_project, author: user) }

      before do
        duplicate_project.add_reporter(user)
      end

      it 'adds a system note to the canonical issue' do
        expect(SystemNoteService)
          .to receive(:mark_canonical_issue_of_duplicate).with(canonical_issue, canonical_project, user, duplicate_issue)

        duplicate_service.execute(duplicate_issue, canonical_issue)
      end
    end

    context 'when the user can mark the issue as a duplicate' do
      before do
        canonical_project.add_reporter(user)
        duplicate_project.add_reporter(user)
      end

      def execute_duplicate_service
        duplicate_service.execute(duplicate_issue, canonical_issue)
      end

      it 'closes the duplicate issue' do
        duplicate_service.execute(duplicate_issue, canonical_issue)

        expect(duplicate_issue.reload).to be_closed
        expect(canonical_issue.reload).to be_open
      end

      it 'adds a system note to the duplicate issue' do
        expect(SystemNoteService)
          .to receive(:mark_duplicate_issue).with(duplicate_issue, duplicate_project, user, canonical_issue)

        duplicate_service.execute(duplicate_issue, canonical_issue)
      end

      it 'adds a system note to the canonical issue' do
        expect(SystemNoteService)
          .to receive(:mark_canonical_issue_of_duplicate).with(canonical_issue, canonical_project, user, duplicate_issue)

        duplicate_service.execute(duplicate_issue, canonical_issue)
      end

      it 'updates duplicate issue with canonical issue id' do
        duplicate_service.execute(duplicate_issue, canonical_issue)

        expect(duplicate_issue.reload.duplicated_to).to eq(canonical_issue)
      end

      it 'relates the duplicate issues' do
        canonical_project.add_reporter(user)
        duplicate_project.add_reporter(user)

        duplicate_service.execute(duplicate_issue, canonical_issue)

        issue_link = IssueLink.last
        expect(issue_link.source).to eq(duplicate_issue)
        expect(issue_link.target).to eq(canonical_issue)
      end

      it_behaves_like 'tracks work item event',
        :duplicate_issue,
        :user,
        Gitlab::WorkItems::Instrumentation::EventActions::MARKED_AS_DUPLICATE,
        :execute_duplicate_service
    end
  end
end

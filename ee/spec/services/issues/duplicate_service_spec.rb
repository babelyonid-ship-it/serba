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
    it 'relates the duplicate issues' do
      canonical_project.add_reporter(user)
      duplicate_project.add_reporter(user)

      duplicate_service.execute(duplicate_issue, canonical_issue)

      issue_link = IssueLink.last
      expect(issue_link.source).to eq(duplicate_issue)
      expect(issue_link.target).to eq(canonical_issue)
    end

    context 'when the canonical issue is a group-level work item' do
      let(:canonical_group) { create(:group, :public) }
      let(:canonical_issue) { Issue.find(create(:work_item, :group_level, namespace: canonical_group).id) }

      before do
        stub_licensed_features(epics: true)
        duplicate_project.add_reporter(user)
      end

      it 'closes and marks the duplicate issue without the duplicate note on the canonical work item #security' do
        expect(SystemNoteService).to receive(:mark_duplicate_issue).and_call_original
        expect(SystemNoteService).not_to receive(:mark_canonical_issue_of_duplicate)

        duplicate_service.execute(duplicate_issue, canonical_issue)

        expect(duplicate_issue.reload).to be_closed
        expect(duplicate_issue.duplicated_to).to eq(canonical_issue)
      end

      context 'when the user can update the canonical work item' do
        before do
          canonical_group.add_reporter(user)
        end

        it 'adds a system note to the canonical work item' do
          expect(SystemNoteService)
            .to receive(:mark_canonical_issue_of_duplicate).with(canonical_issue, nil, user, duplicate_issue)

          duplicate_service.execute(duplicate_issue, canonical_issue)
        end
      end
    end
  end
end

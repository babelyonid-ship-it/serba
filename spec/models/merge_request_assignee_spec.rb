# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequestAssignee, feature_category: :code_review_workflow do
  let(:assignee) { create(:user) }
  let(:merge_request) { create(:merge_request, :skip_diff_creation) }

  subject { merge_request.merge_request_assignees.build(assignee: assignee) }

  describe 'associations' do
    it { is_expected.to belong_to(:merge_request).class_name('MergeRequest') }
    it { is_expected.to belong_to(:assignee).class_name('User') }
    it { is_expected.to belong_to(:project) }
  end

  describe 'validations' do
    it { is_expected.to validate_uniqueness_of(:assignee).scoped_to(:merge_request_id) }
  end

  describe 'scopes' do
    let_it_be(:user) { create(:user) }
    let_it_be(:project) { create(:project) }
    let_it_be(:project_merge_request) do
      create(
        :merge_request, :skip_diff_creation,
        target_project: project, source_project: project, assignee_ids: [user.id]
      )
    end

    before do
      merge_request.update!(assignee_ids: [user.id])
    end

    context 'for the in_projects scope' do
      it 'returns issue assignees for given project' do
        expect(described_class.count).to eq 2

        assignees = described_class.in_projects([project])

        expect(assignees.count).to eq 1
        expect(assignees.first.user_id).to eq project_merge_request.merge_request_assignees.first.user_id
        expect(assignees.first.merge_request_id)
          .to eq project_merge_request.merge_request_assignees.first.merge_request_id
      end
    end

    context 'for the for_assignee scope' do
      let_it_be(:another_user) { create(:user) }
      let_it_be(:merge_request_assignee) do
        create(
          :merge_request, :skip_diff_creation,
          source_project: project, source_branch: 'another-branch-1', assignee_ids: [another_user.id]
        )
      end

      let(:assignees) { described_class.for_assignee(user) }

      it 'returns merge request assignees for a given assignee' do
        expect(described_class.count).to eq 3
        expect(assignees.count).to eq 2
        expect(assignees.first.user_id).to eq user.id
        expect(assignees.last.user_id).to eq user.id
      end
    end

    context 'for the with_issuables_for_update scope' do
      it 'preloads the merge requests and their target projects',
        :aggregate_failures do
        assignee = described_class.in_projects([project]).with_issuables_for_update.first

        expect(assignee.association(:merge_request)).to be_loaded
        expect(assignee.merge_request.association(:target_project)).to be_loaded
        expect(assignee.merge_request.target_project.association(:project_namespace)).to be_loaded
        expect(assignee.merge_request.target_project.namespace
          .association(:namespace_settings_with_ancestors_inherited_settings)).to be_loaded
      end

      it 'selects only the indexed columns' do
        expect(described_class.with_issuables_for_update.select_values)
          .to contain_exactly(:user_id, :merge_request_id, :project_id)
      end
    end
  end
end

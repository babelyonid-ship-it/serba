# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequests::Mergeability::CheckLinkedWorkItemService, feature_category: :code_review_workflow do
  subject(:check_linked_work_item) { described_class.new(merge_request: merge_request, params: params) }

  let_it_be(:project) { create(:project, :repository) }
  # refind: Project memoizes licensed features, so each example needs a fresh project
  let_it_be_with_refind(:merge_request) { create(:merge_request, source_project: project) }
  let(:params) { {} }

  it_behaves_like 'mergeability check service', :missing_linked_work_item,
    'Checks whether the merge request has a Closes or Related link to a work item.'

  describe '#execute' do
    let(:result) { check_linked_work_item.execute }

    before do
      stub_licensed_features(work_item_association_enforcement: true)
      merge_request.project.project_setting.update!(prevent_merge_without_work_item: true)
    end

    context 'when the project setting is off' do
      before do
        merge_request.project.project_setting.update!(prevent_merge_without_work_item: false)
      end

      it 'returns a check result with inactive status' do
        expect(result.status).to eq Gitlab::MergeRequests::Mergeability::CheckResult::INACTIVE_STATUS
      end
    end

    context 'when the feature flag is off' do
      before do
        stub_feature_flags(require_linked_work_item_to_merge: false)
      end

      it 'returns a check result with inactive status' do
        expect(result.status).to eq Gitlab::MergeRequests::Mergeability::CheckResult::INACTIVE_STATUS
      end
    end

    context 'when the feature is not licensed' do
      before do
        stub_licensed_features(work_item_association_enforcement: false)
      end

      it 'returns a check result with inactive status' do
        expect(result.status).to eq Gitlab::MergeRequests::Mergeability::CheckResult::INACTIVE_STATUS
      end
    end

    context 'when the merge request has a Closes link' do
      before do
        create(:merge_request_issue, merge_request: merge_request, link_type: :closes)
      end

      it 'returns a check result with success status' do
        expect(result.status).to eq Gitlab::MergeRequests::Mergeability::CheckResult::SUCCESS_STATUS
      end
    end

    context 'when the Closes link is to a work item in another project' do
      before do
        other_issue = create(:issue, project: create(:project))
        create(:merge_request_issue, merge_request: merge_request, issue: other_issue, link_type: :closes)
      end

      it 'returns a check result with success status' do
        expect(result.status).to eq Gitlab::MergeRequests::Mergeability::CheckResult::SUCCESS_STATUS
      end
    end

    context 'when the merge request has a Related link' do
      before do
        create(:merge_request_issue, merge_request: merge_request, link_type: :related, from_mr_description: false)
      end

      it 'returns a check result with success status' do
        expect(result.status).to eq Gitlab::MergeRequests::Mergeability::CheckResult::SUCCESS_STATUS
      end
    end

    context 'when the merge request has only a Mentioned link' do
      before do
        create(:merge_request_issue, merge_request: merge_request, link_type: :mentioned)
      end

      it 'returns a check result with failed status' do
        expect(result.status).to eq Gitlab::MergeRequests::Mergeability::CheckResult::FAILED_STATUS
        expect(result.payload[:reason]).to eq :missing_linked_work_item
      end
    end

    context 'when the merge request has no link' do
      it 'returns a check result with failed status' do
        expect(result.status).to eq Gitlab::MergeRequests::Mergeability::CheckResult::FAILED_STATUS
        expect(result.payload[:reason]).to eq :missing_linked_work_item
      end
    end
  end

  describe '#skip?' do
    it 'returns false' do
      expect(check_linked_work_item.skip?).to be false
    end

    context 'with the params of merge when checks pass' do
      let(:params) do
        merge_request.skipped_auto_merge_checks(
          auto_merge_strategy: AutoMergeService::STRATEGY_MERGE_WHEN_CHECKS_PASS
        )
      end

      it 'returns false' do
        expect(check_linked_work_item.skip?).to be false
      end
    end
  end

  describe '#cacheable?' do
    it 'returns false' do
      expect(check_linked_work_item.cacheable?).to be false
    end
  end
end

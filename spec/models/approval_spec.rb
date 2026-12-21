# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Approval, feature_category: :code_review_workflow do
  context 'for presence validation' do
    it { is_expected.to validate_presence_of(:merge_request_id) }
    it { is_expected.to validate_presence_of(:user_id) }
  end

  context 'for uniqueness validation' do
    let!(:existing_record) { create(:approval, merge_request: create(:merge_request, :skip_diff_creation)) }

    it { is_expected.to validate_uniqueness_of(:user_id).scoped_to([:merge_request_id]) }
  end

  describe '.with_invalid_patch_id_sha' do
    let_it_be(:patch_id_sha) { 'def456' }
    let_it_be(:merge_request) { create(:merge_request, :skip_diff_creation) }
    let_it_be(:approval_1) do
      create(:approval, patch_id_sha: 'abc123', merge_request: merge_request)
    end

    let_it_be(:approval_2) do
      create(:approval, patch_id_sha: nil, merge_request: merge_request)
    end

    let_it_be(:approval_3) do
      create(:approval, patch_id_sha: patch_id_sha, merge_request: merge_request)
    end

    it 'returns approvals with patch_id_sha not matching specified patch_id_sha' do
      expect(described_class.with_invalid_patch_id_sha(patch_id_sha))
        .to match_array([approval_1, approval_2])
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequests::RequestedChangesBypass, feature_category: :code_review_workflow do
  let_it_be_with_reload(:merge_request) { create(:merge_request, :skip_diff_creation) }
  let_it_be_with_reload(:other_merge_request) do
    create(:merge_request, :skip_diff_creation, source_project: merge_request.source_project,
      source_branch: 'other-branch', override_requested_changes: true)
  end

  subject(:remove) { described_class.new(merge_request).remove }

  describe '#remove' do
    it 'returns false when reviews are not bypassed' do
      expect(remove).to be(false)
    end

    it 'removes only this bypass and leaves the loaded record unchanged', :aggregate_failures do
      merge_request.update!(override_requested_changes: true)

      expect(remove).to be(true)
      expect(merge_request.override_requested_changes).to be(false)
      expect(merge_request).not_to be_changed
      expect(merge_request.reload.override_requested_changes).to be(false)
      expect(other_merge_request.reload.override_requested_changes).to be(true)
    end

    it 'removes a bypass set after the merge request was loaded' do
      MergeRequest.id_in(merge_request.id).update_all(override_requested_changes: true)

      expect(remove).to be(true)
      expect(merge_request.reload.override_requested_changes).to be(false)
    end
  end
end

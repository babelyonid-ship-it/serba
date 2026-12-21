# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ComplianceManagement::MergeRequests::ComplianceViolationsWorker, feature_category: :compliance_management do
  let_it_be(:merge_request) { create(:merge_request, :skip_diff_creation, :merged) }

  let(:job_args) { [merge_request.id] }

  it_behaves_like 'an idempotent worker'

  describe '#perform' do
    it 'does not create any compliance violations' do
      expect { described_class.new.perform(merge_request.id) }
        .not_to change { MergeRequests::ComplianceViolation.count }
    end
  end
end

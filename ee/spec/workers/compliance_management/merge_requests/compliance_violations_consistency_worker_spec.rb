# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ComplianceManagement::MergeRequests::ComplianceViolationsConsistencyWorker,
  feature_category: :compliance_management do
  it_behaves_like 'an idempotent worker'

  describe '#perform' do
    let_it_be(:violation) { create(:compliance_violation, title: 'Stale title') }

    it 'does not update compliance violations' do
      expect { described_class.new.perform }.not_to change { violation.reload.title }
    end
  end
end

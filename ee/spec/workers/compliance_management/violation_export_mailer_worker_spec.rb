# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ComplianceManagement::ViolationExportMailerWorker, feature_category: :compliance_management do
  let(:job_args) { [non_existing_record_id, non_existing_record_id] }

  it_behaves_like 'an idempotent worker'

  describe '#perform' do
    it 'does not send an email' do
      expect(Notify).not_to receive(:compliance_violations_csv_email)

      described_class.new.perform(non_existing_record_id, non_existing_record_id, {}, 'SEVERITY_LEVEL_DESC')
    end
  end
end

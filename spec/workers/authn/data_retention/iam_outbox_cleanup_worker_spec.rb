# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Authn::DataRetention::IamOutboxCleanupWorker, feature_category: :system_access do
  describe '#perform' do
    subject(:worker) { described_class.new }

    let(:cursor) { nil }
    let(:payload) { { total_deleted: 2, over_time: false, cutoff_date: 7.days.ago.beginning_of_day, cursor: cursor } }

    before do
      stub_application_setting(authn_data_retention_cleanup_enabled: true)
    end

    context 'with rows to delete' do
      let_it_be(:organization) { create(:organization) }

      before_all do
        create_list(:iam_outbox, 2, organization: organization, created_at: 8.days.ago, l0_delivered_at: 8.days.ago)
      end

      it_behaves_like 'an idempotent worker'
    end

    context 'when the service returns no cursor' do
      before do
        allow_next_instance_of(Authn::DataRetention::IamOutboxCleanupService, cursor: 42) do |service|
          allow(service).to receive(:execute).and_return(ServiceResponse.success(payload: payload))
        end
      end

      it 'logs the result and does not requeue' do
        expect(worker).to receive(:log_extra_metadata_on_done).with(:result, payload)
        expect(described_class).not_to receive(:perform_in)

        worker.perform(42)
      end
    end

    context 'when the service returns a cursor' do
      let(:cursor) { 99 }

      before do
        allow_next_instance_of(Authn::DataRetention::IamOutboxCleanupService, cursor: nil) do |service|
          allow(service).to receive(:execute).and_return(ServiceResponse.success(payload: payload))
        end
      end

      it 'requeues from the cursor' do
        expect(described_class).to receive(:perform_in).with(described_class::REQUEUE_DELAY, 99)

        worker.perform
      end
    end

    context 'when the setting is disabled' do
      before do
        stub_application_setting(authn_data_retention_cleanup_enabled: false)
      end

      it 'does not run the service or requeue' do
        expect(Authn::DataRetention::IamOutboxCleanupService).not_to receive(:new)
        expect(described_class).not_to receive(:perform_in)

        worker.perform
      end
    end
  end
end

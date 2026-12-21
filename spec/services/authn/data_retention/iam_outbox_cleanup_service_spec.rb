# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Authn::DataRetention::IamOutboxCleanupService, :freeze_time, feature_category: :system_access do
  subject(:service) { described_class.new(cursor: cursor) }

  let_it_be(:organization) { create(:organization) }

  let(:cursor) { nil }
  let(:cutoff_date) { Authn::IamOutbox::RETENTION_PERIOD.ago.beginning_of_day }

  def create_outbox(created_at:, l0_delivered_at: Time.current, l2_delivered_at: nil)
    create(:iam_outbox, organization: organization, created_at: created_at,
      l0_delivered_at: l0_delivered_at, l2_delivered_at: l2_delivered_at)
  end

  before do
    allow(service).to receive(:sleep)
  end

  describe '#execute' do
    subject(:execute) { service.execute }

    context 'with rows around the cutoff' do
      let!(:old_delivered) { create_outbox(created_at: cutoff_date - 1.day) }
      let!(:boundary_delivered) { create_outbox(created_at: cutoff_date) }
      let!(:old_undelivered) { create_outbox(created_at: cutoff_date - 1.day, l0_delivered_at: nil) }
      let!(:old_l2_only_delivered) do
        create_outbox(created_at: cutoff_date - 1.day, l0_delivered_at: nil, l2_delivered_at: Time.current)
      end

      let!(:recent_delivered) { create_outbox(created_at: cutoff_date + 1.hour) }

      it 'deletes only rows delivered to L0 and created on or before the cutoff' do
        execute

        expect(Authn::IamOutbox.pluck(:id))
          .to contain_exactly(old_undelivered.id, old_l2_only_delivered.id, recent_delivered.id)
      end

      it 'returns the result without a cursor' do
        expect(execute).to be_success
        expect(execute.payload).to eq(total_deleted: 2, over_time: false, cutoff_date: cutoff_date, cursor: nil)
      end

      it 'logs each sub-batch that deletes rows' do
        expect(Gitlab::AppLogger).to receive(:info).with(
          Labkit::Fields::CLASS_NAME => described_class.name,
          Labkit::Fields::LOG_MESSAGE => 'Deleted IAM outbox sub-batch',
          sub_batch_deleted: 2,
          cutoff_date: cutoff_date
        )

        execute
      end
    end

    context 'when the table is empty' do
      it 'deletes nothing and returns no cursor' do
        expect(execute.payload).to include(total_deleted: 0, cursor: nil)
      end
    end

    context 'with batches' do
      before do
        stub_const("#{described_class}::BATCH_SIZE", 2)
        stub_const("#{described_class}::SUB_BATCH_SIZE", 1)
      end

      it 'stops after the first batch that reaches the cutoff' do
        3.times { create_outbox(created_at: cutoff_date - 1.day) }
        recent = create_outbox(created_at: cutoff_date + 1.hour)
        skewed = create_outbox(created_at: cutoff_date - 1.day)

        expect(execute.payload).to include(total_deleted: 3, cursor: nil)
        expect(Authn::IamOutbox.pluck(:id)).to contain_exactly(recent.id, skewed.id)
      end

      it 'sleeps after each sub-batch' do
        4.times { create_outbox(created_at: cutoff_date - 1.day) }

        expect(service).to receive(:sleep).with(described_class::ITERATION_DELAY).exactly(4).times

        execute
      end

      it 'does not log or wait after a sub-batch that deletes nothing', :aggregate_failures do
        create_outbox(created_at: cutoff_date + 1.hour)

        expect(Gitlab::AppLogger).not_to receive(:info)
        expect(service).not_to receive(:sleep)

        execute
      end

      context 'with a cursor' do
        let!(:rows) { Array.new(4) { create_outbox(created_at: cutoff_date - 1.day) } }
        let(:cursor) { rows.second.id }

        it 'deletes only rows after the cursor' do
          execute

          expect(Authn::IamOutbox.pluck(:id)).to contain_exactly(rows.first.id, rows.second.id)
        end
      end
    end

    context 'when the runtime limit is reached' do
      let!(:rows) { Array.new(4) { create_outbox(created_at: cutoff_date - 1.day) } }

      before do
        stub_const("#{described_class}::BATCH_SIZE", 2)
        stub_const("#{described_class}::SUB_BATCH_SIZE", 1)

        allow_next_instance_of(Gitlab::Metrics::RuntimeLimiter) do |limiter|
          allow(limiter).to receive_messages(over_time?: true, was_over_time?: true)
        end
      end

      it 'returns the last id of the fully deleted batch as the cursor' do
        expect(execute.payload).to include(over_time: true, total_deleted: 2, cursor: rows.second.id)
        expect(Authn::IamOutbox.pluck(:id)).to contain_exactly(rows.third.id, rows.fourth.id)
      end
    end
  end
end

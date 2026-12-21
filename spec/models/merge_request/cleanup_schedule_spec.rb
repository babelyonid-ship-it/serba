# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequest::CleanupSchedule, feature_category: :code_review_workflow do
  describe 'associations' do
    it { is_expected.to belong_to(:merge_request) }
  end

  describe 'validations' do
    it { is_expected.to validate_presence_of(:scheduled_at) }
  end

  describe 'state machine transitions' do
    let(:cleanup_schedule) { create(:merge_request_cleanup_schedule, :skip_diff_creation) }

    it 'sets status to unstarted by default' do
      expect(build_stubbed(:merge_request_cleanup_schedule)).to be_unstarted
    end

    describe '#run' do
      it 'sets the status to running' do
        cleanup_schedule.run

        expect(cleanup_schedule.reload).to be_running
      end

      context 'when previous status is not unstarted' do
        let(:cleanup_schedule) { build_stubbed(:merge_request_cleanup_schedule, :running) }

        it 'does not change status' do
          expect { cleanup_schedule.run }.not_to change { cleanup_schedule.status }
        end
      end
    end

    describe '#retry' do
      let(:cleanup_schedule) { create(:merge_request_cleanup_schedule, :skip_diff_creation, :running) }

      it 'sets the status to unstarted' do
        cleanup_schedule.retry

        expect(cleanup_schedule.reload).to be_unstarted
      end

      it 'increments failed_count' do
        expect { cleanup_schedule.retry }.to change { cleanup_schedule.failed_count }.by(1)
      end

      context 'when previous status is not running' do
        let(:cleanup_schedule) { build_stubbed(:merge_request_cleanup_schedule) }

        it 'does not change status' do
          expect { cleanup_schedule.retry }.not_to change { cleanup_schedule.status }
        end
      end
    end

    describe '#retry_later' do
      let(:cleanup_schedule) do
        create(:merge_request_cleanup_schedule, :skip_diff_creation, :running, failed_count: 3)
      end

      it 'sets the status to unstarted' do
        cleanup_schedule.retry_later

        expect(cleanup_schedule.reload).to be_unstarted
      end

      it 'increments failed_count' do
        expect { cleanup_schedule.retry_later }.to change { cleanup_schedule.failed_count }.by(1)
      end

      it 'schedules the cleanup in the future based on failed_count' do
        freeze_time do
          cleanup_schedule.retry_later

          expect(cleanup_schedule.reload.scheduled_at).to eq(3.hours.from_now)
        end
      end

      context 'when previous status is not running' do
        let(:cleanup_schedule) { build_stubbed(:merge_request_cleanup_schedule) }

        it 'does not change status or scheduled_at' do
          expect { cleanup_schedule.retry_later }
            .to not_change { cleanup_schedule.status }
            .and not_change { cleanup_schedule.scheduled_at }
        end
      end
    end

    describe '#complete' do
      let(:cleanup_schedule) { create(:merge_request_cleanup_schedule, :skip_diff_creation, :running) }

      it 'sets the status to completed' do
        cleanup_schedule.complete

        expect(cleanup_schedule.reload).to be_completed
      end

      it 'sets the completed_at' do
        expect { cleanup_schedule.complete }.to change { cleanup_schedule.completed_at }
      end

      context 'when previous status is not running' do
        let(:cleanup_schedule) { build_stubbed(:merge_request_cleanup_schedule, :completed) }

        it 'does not change status' do
          expect { cleanup_schedule.complete }.not_to change { cleanup_schedule.status }
        end
      end
    end

    describe '#mark_as_failed' do
      let(:cleanup_schedule) { create(:merge_request_cleanup_schedule, :skip_diff_creation, :running) }

      it 'sets the status to failed' do
        cleanup_schedule.mark_as_failed

        expect(cleanup_schedule.reload).to be_failed
      end

      it 'increments failed_count' do
        expect { cleanup_schedule.mark_as_failed }.to change { cleanup_schedule.failed_count }.by(1)
      end

      context 'when previous status is not running' do
        let(:cleanup_schedule) { build_stubbed(:merge_request_cleanup_schedule, :failed) }

        it 'does not change status' do
          expect { cleanup_schedule.mark_as_failed }.not_to change { cleanup_schedule.status }
        end
      end
    end

    describe '#retry_failed' do
      let(:cleanup_schedule) do
        create(:merge_request_cleanup_schedule, :skip_diff_creation, :failed, failed_count: 11,
          scheduled_at: 10.days.ago)
      end

      it 'sets the status to unstarted' do
        cleanup_schedule.retry_failed

        expect(cleanup_schedule.reload).to be_unstarted
      end

      it 'sets scheduled_at to now' do
        freeze_time do
          cleanup_schedule.retry_failed

          expect(cleanup_schedule.reload.scheduled_at).to eq(Time.current)
        end
      end

      it 'does not change failed_count' do
        expect { cleanup_schedule.retry_failed }.not_to change { cleanup_schedule.failed_count }
      end

      context 'when previous status is not failed' do
        let(:cleanup_schedule) { build_stubbed(:merge_request_cleanup_schedule, :running) }

        it 'does not change status or scheduled_at' do
          expect { cleanup_schedule.retry_failed }
            .to not_change { cleanup_schedule.status }
            .and not_change { cleanup_schedule.scheduled_at }
        end
      end
    end
  end

  describe '.scheduled_and_unstarted' do
    let_it_be(:cleanup_schedule_1) do
      create(:merge_request_cleanup_schedule, :skip_diff_creation, scheduled_at: 2.days.ago)
    end

    let_it_be(:cleanup_schedule_2) do
      create(:merge_request_cleanup_schedule, :skip_diff_creation, scheduled_at: 1.day.ago)
    end

    let_it_be(:cleanup_schedule_3) do
      create(:merge_request_cleanup_schedule, :skip_diff_creation, :completed, scheduled_at: 1.day.ago)
    end

    let_it_be(:cleanup_schedule_4) do
      create(:merge_request_cleanup_schedule, :skip_diff_creation, scheduled_at: 4.days.ago)
    end

    let_it_be(:cleanup_schedule_5) do
      create(:merge_request_cleanup_schedule, :skip_diff_creation, scheduled_at: 3.days.ago)
    end

    let_it_be(:cleanup_schedule_6) do
      create(:merge_request_cleanup_schedule, :skip_diff_creation, scheduled_at: 1.day.from_now)
    end

    let_it_be(:cleanup_schedule_7) do
      create(:merge_request_cleanup_schedule, :skip_diff_creation, :failed, scheduled_at: 5.days.ago)
    end

    it 'returns records that are scheduled before or on current time and unstarted (ordered by scheduled first)' do
      expect(described_class.scheduled_and_unstarted).to eq(
        [
          cleanup_schedule_2,
          cleanup_schedule_1,
          cleanup_schedule_5,
          cleanup_schedule_4
        ])
    end
  end

  describe '.stuck' do
    let_it_be(:cleanup_schedule_1) do
      create(:merge_request_cleanup_schedule, :skip_diff_creation, updated_at: 1.day.ago)
    end

    let_it_be(:cleanup_schedule_2) do
      create(:merge_request_cleanup_schedule, :skip_diff_creation, :running, updated_at: 5.hours.ago)
    end

    let_it_be(:cleanup_schedule_3) do
      create(:merge_request_cleanup_schedule, :skip_diff_creation, :running, updated_at: 7.hours.ago)
    end

    let_it_be(:cleanup_schedule_4) do
      create(:merge_request_cleanup_schedule, :skip_diff_creation, :completed, updated_at: 1.day.ago)
    end

    let_it_be(:cleanup_schedule_5) do
      create(:merge_request_cleanup_schedule, :skip_diff_creation, :failed, updated_at: 1.day.ago)
    end

    it 'returns records that has been in running state for more than 6 hours' do
      expect(described_class.stuck).to match_array([cleanup_schedule_3])
    end
  end

  describe '.stuck_retry!' do
    let_it_be_with_reload(:cleanup_schedule_1) do
      create(:merge_request_cleanup_schedule, :skip_diff_creation, :running, updated_at: 5.hours.ago)
    end

    let_it_be_with_reload(:cleanup_schedule_2) do
      create(:merge_request_cleanup_schedule, :skip_diff_creation, :running, updated_at: 7.hours.ago)
    end

    it 'sets stuck records to unstarted' do
      expect { described_class.stuck_retry! }.to change { cleanup_schedule_2.reload.unstarted? }.from(false).to(true)
    end

    context 'when there are more than 5 stuck schedules' do
      before do
        create_list(:merge_request_cleanup_schedule, 5, :skip_diff_creation, :running, updated_at: 1.day.ago)
      end

      it 'only retries 5 stuck schedules at once' do
        expect(described_class.stuck.count).to eq 6

        described_class.stuck_retry!

        expect(described_class.stuck.count).to eq 1
      end
    end
  end

  describe '.retryable_failed' do
    let_it_be(:old) { described_class::FAILED_RETRY_INTERVAL.ago - 1.minute }

    let_it_be(:retryable) do
      create(:merge_request_cleanup_schedule, :skip_diff_creation, :failed, failed_count: 11, updated_at: old)
    end

    let_it_be(:below_threshold) do
      create(:merge_request_cleanup_schedule, :skip_diff_creation, :failed,
        failed_count: described_class::ABANDON_THRESHOLD - 1,
        updated_at: old)
    end

    before_all do
      create(:merge_request_cleanup_schedule, :skip_diff_creation, :failed, updated_at: 6.days.ago)
      create(:merge_request_cleanup_schedule, :skip_diff_creation, :failed,
        failed_count: described_class::ABANDON_THRESHOLD,
        updated_at: old)
      create(:merge_request_cleanup_schedule, :skip_diff_creation, :failed,
        failed_count: described_class::ABANDON_THRESHOLD + 1,
        updated_at: old)
      create(:merge_request_cleanup_schedule, :skip_diff_creation, updated_at: old)
      create(:merge_request_cleanup_schedule, :skip_diff_creation, :running, updated_at: old)
      create(:merge_request_cleanup_schedule, :skip_diff_creation, :completed, updated_at: old)
    end

    it 'returns failed records under the abandon threshold that were not updated within the retry interval' do
      expect(described_class.retryable_failed).to match_array([retryable, below_threshold])
    end
  end

  describe '.failed_retry!' do
    let_it_be(:old) { described_class::FAILED_RETRY_INTERVAL.ago - 1.minute }

    it 'sets retryable failed records to unstarted and returns one result per retried record' do
      cleanup_schedule = create(:merge_request_cleanup_schedule, :skip_diff_creation, :failed, failed_count: 11,
        updated_at: old)
      recent = create(:merge_request_cleanup_schedule, :skip_diff_creation, :failed, updated_at: 1.day.ago)

      expect(described_class.failed_retry!.size).to eq(1)
      expect(cleanup_schedule.reload).to be_unstarted
      expect(recent.reload).to be_failed
    end

    context 'when there are more failed schedules than the retry limit' do
      before do
        stub_const("#{described_class}::FAILED_RETRY_LIMIT", 2)
        create_list(:merge_request_cleanup_schedule, described_class::FAILED_RETRY_LIMIT + 1,
          :skip_diff_creation, :failed,
          updated_at: old)
      end

      it 'only retries up to FAILED_RETRY_LIMIT schedules at once' do
        expect(described_class.failed_retry!.size).to eq(described_class::FAILED_RETRY_LIMIT)
        expect(described_class.retryable_failed.count).to eq(1)
      end
    end
  end

  describe '.start_next' do
    let_it_be(:cleanup_schedule_1) do
      create(:merge_request_cleanup_schedule, :skip_diff_creation, :completed, scheduled_at: 1.day.ago)
    end

    let_it_be_with_reload(:cleanup_schedule_2) do
      create(:merge_request_cleanup_schedule, :skip_diff_creation, scheduled_at: 2.days.ago)
    end

    let_it_be(:cleanup_schedule_3) do
      create(:merge_request_cleanup_schedule, :skip_diff_creation, :running, scheduled_at: 1.day.ago)
    end

    let_it_be(:cleanup_schedule_4) do
      create(:merge_request_cleanup_schedule, :skip_diff_creation, scheduled_at: 3.days.ago)
    end

    let_it_be(:cleanup_schedule_5) do
      create(:merge_request_cleanup_schedule, :skip_diff_creation, :failed, scheduled_at: 3.days.ago)
    end

    it 'finds the next scheduled and unstarted then marked it as running' do
      expect(described_class.start_next).to eq(cleanup_schedule_2)
      expect(cleanup_schedule_2.reload).to be_running
    end
  end
end

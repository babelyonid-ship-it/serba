# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RepositoryCleanupWorker, feature_category: :source_code_management do
  let(:project) { create(:project, bfg_object_map: fixture_file_upload('spec/fixtures/bfg_object_map.txt')) }
  let(:user) { create(:user) }

  subject(:worker) { described_class.new }

  describe '#perform' do
    it 'executes the cleanup service and sends a success notification', :aggregate_failures do
      expect_next_instance_of(Projects::CleanupService) do |service|
        expect(service.project).to eq(project)
        expect(service.current_user).to eq(user)

        expect(service).to receive(:execute).and_return(true)
      end

      expect_next_instance_of(NotificationService) do |service|
        expect(service).to receive(:repository_cleanup_success).with(project, user)
      end

      worker.perform(project.id, user.id)
    end

    it 'logs how many records the cleanup removed', :aggregate_failures do
      allow_next_instance_of(Projects::CleanupService) do |service|
        allow(service).to receive(:execute) do
          service.stats[:merge_request_diffs] += 3
          service.stats[:note_diff_files] += 2
          true
        end
      end

      expect(worker).to receive(:log_extra_metadata_on_done).with(:merge_request_diffs_deleted, 3)
      expect(worker).to receive(:log_extra_metadata_on_done).with(:note_diff_files_deleted, 2)

      worker.perform(project.id, user.id)
    end

    it 'does not hand off a completed cleanup' do
      allow_next_instance_of(Projects::CleanupService) do |service|
        allow(service).to receive(:execute).and_return(true)
      end

      expect(described_class).not_to receive(:perform_async)

      worker.perform(project.id, user.id)
    end

    context 'when the cleanup stops early' do
      before do
        allow_next_instance_of(Projects::CleanupService) do |service|
          allow(service).to receive(:execute) do
            service.stats[:merge_request_diffs] += 4
            false
          end
        end
      end

      it 'hands the cleanup off to a new job without a success notification', :aggregate_failures do
        expect(NotificationService).not_to receive(:new)
        expect(described_class).to receive(:perform_async).with(project.id, user.id)

        worker.perform(project.id, user.id)
      end

      it 'logs the progress and the hand-off', :aggregate_failures do
        allow(described_class).to receive(:perform_async)

        expect(worker).to receive(:log_extra_metadata_on_done).with(:merge_request_diffs_deleted, 4)
        expect(worker).to receive(:log_extra_metadata_on_done).with(:note_diff_files_deleted, 0)
        expect(worker).to receive(:log_extra_metadata_on_done).with(:handed_off_reason, 'runtime_limit')

        worker.perform(project.id, user.id)
      end

      it 'logs shutdown as the reason when Sidekiq is stopping' do
        allow(described_class).to receive(:perform_async)
        allow(worker).to receive(:interrupted?).and_return(true)

        allow(worker).to receive(:log_extra_metadata_on_done)
        expect(worker).to receive(:log_extra_metadata_on_done).with(:handed_off_reason, 'shutdown')

        worker.perform(project.id, user.id)
      end

      it 'leaves the repository read-only with the object map in place', :aggregate_failures do
        allow(described_class).to receive(:perform_async)
        project.set_repository_read_only!

        worker.perform(project.id, user.id)

        expect(project.reload.repository_read_only?).to be(true)
        expect(project.bfg_object_map).to be_exist
      end
    end

    it 'is throttled, so the execution target is the runtime cap' do
      expect(described_class.get_urgency).to eq(:throttled)
    end

    it 'caps the runtime at the urgency target minus a margin (280 s)' do
      allow_next_instance_of(Projects::CleanupService) do |service|
        allow(service).to receive(:execute).and_return(true)
      end

      expect(Gitlab::Metrics::RuntimeLimiter).to receive(:new).with(280).and_call_original

      worker.perform(project.id, user.id)
    end

    it 'asks the service to stop once the runtime cap is reached', :aggregate_failures do
      stop_requested = nil

      allow(Projects::CleanupService).to receive(:new) do |_project, _user, **options|
        stop_requested = options[:stop_requested]

        instance_double(Projects::CleanupService, execute: true, stats: { merge_request_diffs: 0, note_diff_files: 0 })
      end
      allow_next_instance_of(Gitlab::Metrics::RuntimeLimiter) do |limiter|
        allow(limiter).to receive(:over_time?).and_return(false, true)
      end

      worker.perform(project.id, user.id)

      expect(stop_requested.call).to be(false)
      expect(stop_requested.call).to be(true)
    end

    it 'asks the service to stop once Sidekiq is shutting down', :aggregate_failures do
      stop_requested = nil

      allow(Projects::CleanupService).to receive(:new) do |_project, _user, **options|
        stop_requested = options[:stop_requested]

        instance_double(Projects::CleanupService, execute: true, stats: { merge_request_diffs: 0, note_diff_files: 0 })
      end
      allow(worker).to receive(:interrupted?).and_return(false, true)

      worker.perform(project.id, user.id)

      expect(stop_requested.call).to be(false)
      expect(stop_requested.call).to be(true)
    end

    context 'when repository_cleanup_hand_off is disabled' do
      before do
        stub_feature_flags(repository_cleanup_hand_off: false)
      end

      it 'does not ask the service to stop', :aggregate_failures do
        expect(Gitlab::Metrics::RuntimeLimiter).not_to receive(:new)
        stats = { merge_request_diffs: 0, note_diff_files: 0 }
        service = instance_double(Projects::CleanupService, execute: true, stats: stats)
        expect(Projects::CleanupService).to receive(:new).with(project, user, stop_requested: nil).and_return(service)

        worker.perform(project.id, user.id)
      end

      it 'runs the cleanup to completion and sends a success notification', :aggregate_failures do
        allow_next_instance_of(Projects::CleanupService) do |service|
          allow(service).to receive(:execute).and_return(true)
        end

        expect(described_class).not_to receive(:perform_async)
        expect_next_instance_of(NotificationService) do |service|
          expect(service).to receive(:repository_cleanup_success).with(project, user)
        end

        worker.perform(project.id, user.id)
      end
    end

    it 'raises an error if the project cannot be found' do
      project.destroy!

      expect { worker.perform(project.id, user.id) }.to raise_error(ActiveRecord::RecordNotFound)
    end

    it 'raises an error if the user cannot be found' do
      user.destroy!

      expect { worker.perform(project.id, user.id) }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  describe '#perform_failure' do
    before do
      project.set_repository_read_only!
    end

    it 'cleans up the attempt and sends a failure notification', :aggregate_failures do
      expect_next_instance_of(NotificationService) do |service|
        expect(service).to receive(:repository_cleanup_failure).with(project, user, 'Error')
      end

      expect { worker.perform_failure(project.id, user.id, 'Error') }
        .to change { project.reload.repository_read_only? }.from(true).to(false)

      expect(project.bfg_object_map).not_to be_exist
    end

    context 'when the project no longer exists' do
      before do
        project.destroy!
      end

      it 'does not send a failure notification', :aggregate_failures do
        expect(NotificationService).not_to receive(:new)

        expect { worker.perform_failure(project.id, user.id, 'Error') }.not_to raise_error
      end
    end

    context 'when the user no longer exists' do
      before do
        user.destroy!
      end

      it 'makes the repository writable without a failure notification', :aggregate_failures do
        expect(NotificationService).not_to receive(:new)

        expect { worker.perform_failure(project.id, user.id, 'Error') }
          .to change { project.reload.repository_read_only? }.from(true).to(false)
      end
    end

    context 'when removing the BFG object map fails' do
      let(:removal_error) { IOError.new('remove failed') }

      before do
        allow(Project).to receive(:find_by_id).with(project.id).and_return(project)
        allow(project.bfg_object_map).to receive(:remove!).and_raise(removal_error)
      end

      it 'tracks the removal error, unlocks the repository and sends the original failure notification',
        :aggregate_failures do
        expect(Gitlab::ErrorTracking).to receive(:track_exception).with(removal_error, project_id: project.id)
        expect_next_instance_of(NotificationService) do |service|
          expect(service).to receive(:repository_cleanup_failure).with(project, user, 'Error')
        end

        worker.perform_failure(project.id, user.id, 'Error')

        expect(project.reload.repository_read_only?).to be(false)
      end
    end
  end

  describe '.sidekiq_retries_exhausted' do
    let(:job) { { 'args' => [project.id, user.id], 'error_message' => 'Error' } }

    it 'passes the job error to perform_failure' do
      expect_next_instance_of(described_class) do |worker|
        expect(worker).to receive(:perform_failure).with(project.id, user.id, 'Error')
      end

      described_class.sidekiq_retries_exhausted_block.call(job, ActiveRecord::RecordNotFound.new)
    end
  end

  describe 'sidekiq options' do
    it 'limits the number of retries after an interruption' do
      expect(described_class.get_sidekiq_options['max_retries_after_interruption']).to eq(10)
    end
  end

  describe '.sidekiq_interruptions_exhausted' do
    let(:job) { { 'args' => [project.id, user.id], 'error_message' => 'Stale error from an earlier attempt' } }

    it 'passes the max interruptions message to perform_failure' do
      expect_next_instance_of(described_class) do |worker|
        expect(worker).to receive(:perform_failure)
          .with(project.id, user.id, described_class::MAX_INTERRUPTIONS_ERROR_MESSAGE)
      end

      described_class.interruptions_exhausted_block.call(job)
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'
require_migration!

RSpec.describe QueueBackfillSecurityProjectTrackedContextId,
  migration: :gitlab_sec, feature_category: :vulnerability_management do
  let!(:batched_migration) { described_class::MIGRATION }

  before do
    allow(Gitlab).to receive(:com_except_jh?).and_return(gitlab_com)
  end

  context 'on GitLab.com' do
    let(:gitlab_com) { true }

    it 'schedules a new batched migration' do
      reversible_migration do |migration|
        migration.before -> {
          expect(batched_migration).not_to have_scheduled_batched_migration
        }

        migration.after -> {
          expect(batched_migration).to have_scheduled_batched_migration(
            gitlab_schema: :gitlab_sec,
            table_name: :vulnerability_occurrences,
            column_name: :id,
            batch_class_name: 'PrimaryKeyBatchingStrategy',
            interval: described_class::DELAY_INTERVAL,
            batch_size: described_class::BATCH_SIZE,
            sub_batch_size: described_class::SUB_BATCH_SIZE,
            job_arguments: []
          )
        }
      end
    end

    it 'ensures MarkDuplicateDefaultTrackedContextsAsNonDefault is finished first' do
      migration = described_class.new

      expect(migration).to receive(:ensure_batched_background_migration_is_finished).with(
        job_class_name: 'MarkDuplicateDefaultTrackedContextsAsNonDefault',
        table_name: :security_project_tracked_contexts,
        column_name: :id,
        job_arguments: [],
        skip_early_finalization_validation: true
      ).ordered
      expect(migration).to receive(:queue_batched_background_migration).ordered

      migration.up
    end
  end

  context 'on other installations' do
    let(:gitlab_com) { false }

    it 'does not schedule the batched migration' do
      reversible_migration do |migration|
        migration.before -> {
          expect(batched_migration).not_to have_scheduled_batched_migration
        }

        migration.after -> {
          expect(batched_migration).not_to have_scheduled_batched_migration
        }
      end
    end

    it 'does not wait for MarkDuplicateDefaultTrackedContextsAsNonDefault' do
      migration = described_class.new

      expect(migration).not_to receive(:ensure_batched_background_migration_is_finished)

      migration.up
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'
require_migration!

RSpec.describe QueueBackfillAllDiffCommitsToPartitioned, migration: :gitlab_main_org,
  feature_category: :code_review_workflow do
  let(:migration_name) { described_class::MIGRATION }
  let(:batched_migrations) { Gitlab::Database::BackgroundMigration::BatchedMigration }

  def scheduled_record
    batched_migrations.find_by(job_class_name: migration_name, table_name: described_class::SOURCE_TABLE)
  end

  context 'when on GitLab.com' do
    before do
      allow(Gitlab).to receive(:com_except_jh?).and_return(true)
    end

    it 'does not schedule anything, because the commit tables do not carry these names' do
      reversible_migration do |migration|
        migration.before -> {
          expect(migration_name).not_to have_scheduled_batched_migration
        }

        migration.after -> {
          expect(migration_name).not_to have_scheduled_batched_migration
        }
      end
    end
  end

  context 'when not on GitLab.com', :aggregate_failures do
    before do
      allow(Gitlab).to receive(:com_except_jh?).and_return(false)
    end

    it 'schedules the batched migration over the whole table' do
      reversible_migration do |migration|
        migration.before -> {
          expect(migration_name).not_to have_scheduled_batched_migration
        }

        migration.after -> {
          expect(migration_name).to have_scheduled_batched_migration(
            gitlab_schema: :gitlab_main_org,
            table_name: described_class::SOURCE_TABLE,
            column_name: :merge_request_diff_id,
            interval: described_class::DELAY_INTERVAL,
            batch_size: described_class::BATCH_SIZE,
            sub_batch_size: described_class::SUB_BATCH_SIZE,
            max_batch_size: described_class::MAX_BATCH_SIZE,
            job_arguments: [described_class::TARGET_TABLE]
          )
        }
      end
    end

    context 'when the table is empty' do
      it 'sets both cursors to zero' do
        migrate!

        expect(scheduled_record.min_cursor).to eq([0, 0])
        expect(scheduled_record.max_cursor).to eq([0, 0])
      end
    end

    context 'when the table has rows' do
      let(:organization) { table(:organizations).create!(name: 'organization', path: 'organization') }
      let(:namespace) do
        table(:namespaces).create!(name: 'namespace', path: 'namespace', organization_id: organization.id)
      end

      let(:project) do
        table(:projects).create!(
          namespace_id: namespace.id, project_namespace_id: namespace.id, organization_id: organization.id
        )
      end

      let(:merge_request) do
        table(:merge_requests).create!(
          target_project_id: project.id, source_project_id: project.id, target_branch: 'master',
          source_branch: 'feature'
        )
      end

      let(:diffs) do
        Array.new(2) { table(:merge_request_diffs).create!(merge_request_id: merge_request.id, project_id: project.id) }
      end

      before do
        # NULL project_id keeps the forward sync trigger from copying them.
        [[diffs.first.id, 3], [diffs.last.id, 0], [diffs.last.id, 1]].each do |diff_id, order|
          table(:merge_request_diff_commits).create!(merge_request_diff_id: diff_id, relative_order: order)
        end
      end

      it 'stops at the last row at queue time' do
        migrate!

        expect(scheduled_record.min_cursor).to eq([0, 0])
        expect(scheduled_record.max_cursor).to eq([diffs.last.id, 1])
      end
    end

    context 'when the original backfill was already finalized' do
      let!(:original) do
        batched_migrations.create!(
          job_class_name: 'BackfillMergeRequestDiffCommitsToPartitioned',
          table_name: :merge_request_diff_commits,
          column_name: :merge_request_diff_id,
          job_arguments: [described_class::TARGET_TABLE],
          interval: 2.minutes,
          min_value: 1,
          max_value: 1,
          batch_size: 500_000,
          sub_batch_size: 10_000,
          gitlab_schema: :gitlab_main_org,
          status: 6
        )
      end

      it 'schedules the new migration and leaves the original alone' do
        expect { migrate! }.not_to change { original.reload.attributes }

        expect(scheduled_record).to be_present
      end
    end
  end
end

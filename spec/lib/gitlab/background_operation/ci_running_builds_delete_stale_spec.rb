# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::BackgroundOperation::CiRunningBuildsDeleteStale, feature_category: :continuous_integration do
  subject(:operation) do
    described_class.new(
      min_cursor: [Ci::RunningBuild.minimum(:id)],
      max_cursor: [Ci::RunningBuild.maximum(:id)],
      batch_table: :ci_running_builds,
      batch_column: :id,
      sub_batch_size: 2,
      pause_ms: 0,
      connection: Ci::ApplicationRecord.connection
    )
  end

  let_it_be(:project) { create(:project) }
  let_it_be(:pipeline) { create(:ci_pipeline, project: project) }
  let_it_be(:runner) { create(:ci_runner) }
  let_it_be(:running_entry) { create_entry(:running) }
  let_it_be(:stale_entries) { %i[success failed canceled].map { |status| create_entry(status) } }

  def create_entry(status)
    build = create(:ci_build, status, pipeline: pipeline, runner: runner)

    create(:ci_running_build, build: build, project: project, runner: runner)
  end

  it 'deletes the entries whose build is not running' do
    operation.perform

    expect(Ci::RunningBuild.all).to contain_exactly(running_entry)
  end

  it 'records the rows deleted in each sub-batch' do
    operation.perform

    expect(operation.batch_metrics.affected_rows[:delete_all]).to match_array([1, 2])
  end

  context 'when the ci_running_builds_delete_stale feature flag is disabled' do
    before do
      stub_feature_flags(ci_running_builds_delete_stale: false)
    end

    it 'deletes nothing' do
      expect { operation.perform }.not_to change { Ci::RunningBuild.count }
    end

    it 'gives the batching strategy nothing to schedule' do
      next_batch = Gitlab::Database::Batch::Strategies::PrimaryKey.new(connection: Ci::ApplicationRecord.connection)
        .next_batch(:ci_running_builds, batch_min_value: [Ci::RunningBuild.minimum(:id)], batch_size: 10,
          job_class: described_class)

      expect(next_batch).to be_nil
    end
  end
end

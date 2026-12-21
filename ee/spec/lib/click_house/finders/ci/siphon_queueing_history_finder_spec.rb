# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ClickHouse::Finders::Ci::SiphonQueueingHistoryFinder, :click_house, feature_category: :fleet_visibility do
  let_it_be(:group) { create(:group) }

  let(:start) { Time.utc(2026, 10, 5, 9) }
  let(:from_time) { start }
  let(:to_time) { start + 3.hours }
  let(:runner_type) { Ci::Runner.runner_types[:instance_type] }
  let(:owner_namespace) { nil }

  subject(:finder) do
    described_class.new(from_time: from_time, to_time: to_time, percentiles: [50, 99],
      runner_type: runner_type, owner_namespace: owner_namespace)
  end

  def insert_builds(*rows)
    rows.each do |row|
      clickhouse_fixture(:siphon_p_ci_builds, [{
        id: row[:id], partition_id: 100, type: row.fetch(:type, 'Ci::Build'), status: row.fetch(:status, 'success'),
        queued_at: row.fetch(:queued_at) { row[:started_at] - 2.seconds }, started_at: row[:started_at],
        runner_id: row.fetch(:runner_id, 1), _siphon_replicated_at: row.fetch(:replicated_at, start),
        _siphon_deleted: row.fetch(:deleted, false)
      }])
    end
  end

  before do
    clickhouse_fixture(:siphon_ci_runners, [
      { id: 1, runner_type: Ci::Runner.runner_types[:instance_type] },
      { id: 2, runner_type: Ci::Runner.runner_types[:group_type] }
    ])
  end

  describe '#query' do
    subject(:sql) { finder.query.to_sql }

    it 'bounds started_at and its start hour, which the queueing history projection needs to prune',
      :aggregate_failures do
      is_expected.to include("`siphon_p_ci_builds`.`started_at` >= toDateTime64('2026-10-05 09:00:00', 6, 'UTC')")
      is_expected.to include("`siphon_p_ci_builds`.`started_at` < toDateTime64('2026-10-05 12:05:00', 6, 'UTC')")
      is_expected.to include(
        "toStartOfHour(`siphon_p_ci_builds`.`started_at`) >= toDateTime64('2026-10-05 09:00:00', 6, 'UTC')")
      is_expected.to include(
        "toStartOfHour(`siphon_p_ci_builds`.`started_at`) <= toDateTime64('2026-10-05 12:00:00', 6, 'UTC')")
      is_expected.to include('quantilesExactInclusive(0.5, 0.99)')
      is_expected.to include('arrayElement(quantilesExactInclusive(0.5, 0.99)(`finished_builds`.`queueing_ms`), 1)')
      is_expected.to include('arrayElement(quantilesExactInclusive(0.5, 0.99)(`finished_builds`.`queueing_ms`), 2)')
    end

    it 'names the projection, so projection filtering skips the other projections' do
      is_expected.to end_with(" SETTINGS preferred_optimize_projection_name = 'by_started_hour_runner_id'")
    end

    it 'filters runners by type' do
      is_expected.to include('`siphon_p_ci_builds`.`runner_id` IN (SELECT `siphon_ci_runners`.`id` FROM ' \
        '`siphon_ci_runners` WHERE `siphon_ci_runners`.`runner_type` = 1)')
    end

    context 'with owner_namespace' do
      let(:owner_namespace) { group }

      it "filters runners by the group's own traversal path" do
        is_expected.to include('`siphon_p_ci_builds`.`runner_id` IN (SELECT `siphon_ci_runner_namespaces`.' \
          '`runner_id` FROM `siphon_ci_runner_namespaces` WHERE `siphon_ci_runner_namespaces`.`traversal_path` = ' \
          "'#{group.traversal_path(with_organization: true)}')")
      end
    end

    context 'without runner_type and owner_namespace' do
      let(:runner_type) { nil }

      it { is_expected.not_to include('`runner_id` IN') }
    end
  end

  describe '#execute' do
    subject(:payload) { finder.execute }

    it 'counts each build once, using the status of its latest row version' do
      insert_builds(
        { id: 1, started_at: start + 1.minute, status: 'running', replicated_at: start },
        { id: 1, started_at: start + 1.minute, status: 'success', replicated_at: start + 1.minute },
        { id: 2, started_at: start + 2.minutes, queued_at: start + 1.minute, status: 'failed' },
        { id: 3, started_at: start + 6.minutes, status: 'failed', replicated_at: start + 7.minutes },
        { id: 3, started_at: start + 6.minutes, status: 'canceled', replicated_at: start + 8.minutes }
      )

      is_expected.to contain_exactly({ 'time' => start, 'p50' => 31.seconds, 'p99' => 59.42.seconds })
    end

    it 'excludes deleted builds, bridges, unfinished and canceled builds, and other runner types' do
      insert_builds(
        { id: 1, started_at: start + 1.minute, status: 'success', replicated_at: start },
        { id: 1, started_at: start + 1.minute, status: 'success', replicated_at: start + 1.minute, deleted: true },
        { id: 2, started_at: start + 1.minute, type: 'Ci::Bridge' },
        { id: 3, started_at: start + 1.minute, status: 'running' },
        { id: 4, started_at: start + 1.minute, status: 'canceled' },
        { id: 5, started_at: start + 1.minute, runner_id: 2 }
      )

      is_expected.to be_empty
    end

    it 'excludes a deleted build once ClickHouse merges the key-only delete marker Siphon writes' do
      insert_builds({ id: 1, started_at: start + 1.minute })
      clickhouse_fixture(:siphon_p_ci_builds, [{
        traversal_path: '0/', id: 1, partition_id: 100, _siphon_replicated_at: start + 1.minute, _siphon_deleted: true
      }])
      ClickHouse::Client.execute('OPTIMIZE TABLE siphon_p_ci_builds FINAL', :main)

      is_expected.to be_empty
    end

    it 'counts builds without a usable queued_at as 0 ms, like the legacy aggregates' do
      insert_builds(
        { id: 1, started_at: start + 1.minute, queued_at: nil },
        { id: 2, started_at: start + 1.minute, queued_at: start + 1.minute }
      )

      is_expected.to contain_exactly({ 'time' => start, 'p50' => 0.seconds, 'p99' => 0.seconds })
    end

    context 'when the window does not start or end on a 5-minute bucket' do
      let(:from_time) { start + 2.minutes }
      let(:to_time) { start + 12.minutes }

      it 'keeps the buckets whose start is within the window, like the legacy aggregates' do
        insert_builds(
          { id: 1, started_at: start + 3.minutes },
          { id: 2, started_at: start + 6.minutes },
          { id: 3, started_at: start + 14.minutes },
          { id: 4, started_at: start + 15.minutes }
        )

        is_expected.to eq([
          { 'time' => start + 5.minutes, 'p50' => 2.seconds, 'p99' => 2.seconds },
          { 'time' => start + 10.minutes, 'p50' => 2.seconds, 'p99' => 2.seconds }
        ])
      end
    end
  end
end

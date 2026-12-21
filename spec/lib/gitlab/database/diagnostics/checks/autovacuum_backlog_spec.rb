# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Database::Diagnostics::Checks::AutovacuumBacklog, feature_category: :database do
  describe '#execute' do
    let(:connection) { instance_double(ActiveRecord::ConnectionAdapters::PostgreSQLAdapter) }

    let(:stats_reset) { nil }
    let(:activity_readable) { true }
    let(:rows) { [] }
    let(:vacuumed_at) { Time.utc(2026, 12, 1, 6, 0, 0) }

    subject(:result) { described_class.new(connection).execute }

    before do
      allow(connection).to receive(:select_value)
        .with(Gitlab::Database::Diagnostics::Checks::PlannerStatistics::STATS_RESET_SQL).and_return(stats_reset)
      allow(connection).to receive(:select_value).with(described_class::MAX_WORKERS_SQL).and_return(3)
      allow(connection).to receive(:select_value)
        .with(described_class::ACTIVITY_READABLE_SQL).and_return(activity_readable)
      allow(connection).to receive(:select_value).with(described_class::RUNNING_WORKERS_SQL).and_return(2)
      allow(connection).to receive(:select_all).with(
        format(described_class::BACKLOG_SQL, limit: described_class::TABLES_LIMIT,
          min_dead_tuples: described_class::MIN_DEAD_TUPLES)
      ).and_return(rows)
    end

    # @note Rows as the adapter returns them: bigint, real and boolean columns are already cast.
    def row(overrides = {})
      {
        'schema_name' => 'public', 'table_name' => 'issues', 'reltuples' => 1000.0,
        'live_tuples' => 990, 'dead_tuples' => 300,
        'vacuum_threshold' => 250.0, 'vacuum_urgency' => 1.2,
        'modifications_since_analyze' => 120,
        'analyze_threshold' => 150.0, 'analyze_urgency' => 0.8, 'analyze_due' => false,
        'autovacuum_enabled' => nil,
        'last_vacuum' => nil, 'last_autovacuum' => vacuumed_at, 'vacuum_age_seconds' => 7200,
        'vacuum_count' => 0, 'autovacuum_count' => 4,
        'last_analyze' => nil, 'last_autoanalyze' => vacuumed_at, 'analyze_count' => 1, 'autoanalyze_count' => 6,
        'tables_count' => 1, 'overdue_count' => 0
      }.merge(overrides)
    end

    context 'when no table is due' do
      it 'reports an empty backlog with no finding', :aggregate_failures do
        expect(result).to include(tables: [], tables_count: 0, findings: [], severity: nil, counts: {})
        expect(result[:workers]).to eq(running: 2, max: 3)
      end

      it 'reports the minimum of dead tuples that it applies' do
        expect(result).to include(min_dead_tuples: 10_000)
      end
    end

    context 'when a table is due' do
      let(:rows) { [row] }

      it 'raises no finding' do
        expect(result).to include(findings: [], severity: nil, counts: {})
      end

      it 'reports its counters, thresholds and urgency' do
        expect(result[:tables]).to contain_exactly({
          schema_name: 'public',
          table_name: 'issues',
          estimated_rows: 1000,
          live_tuples: 990,
          dead_tuples: 300,
          autovacuum_enabled: true,
          vacuum_threshold: 250,
          vacuum_urgency: 1.2,
          last_vacuum: nil,
          last_autovacuum: vacuumed_at,
          vacuum_age_seconds: 7200,
          vacuum_count: 0,
          autovacuum_count: 4,
          modifications_since_analyze: 120,
          analyze_threshold: 150,
          analyze_urgency: 0.8,
          analyze_due: false,
          last_analyze: nil,
          last_autoanalyze: vacuumed_at,
          analyze_count: 1,
          autoanalyze_count: 6
        })
      end
    end

    context 'when a table was never vacuumed or analyzed' do
      let(:rows) { [row('reltuples' => -1.0, 'vacuum_threshold' => 50.0)] }

      it 'reports the row count as unknown' do
        expect(result[:tables].first).to include(estimated_rows: nil, vacuum_threshold: 50)
      end
    end

    context 'when a threshold is not a whole number' do
      let(:rows) do
        [row('dead_tuples' => 212, 'vacuum_threshold' => 70.9, 'vacuum_urgency' => 2.9901269,
          'modifications_since_analyze' => 150, 'analyze_threshold' => 150.6, 'analyze_urgency' => 0.9960159)]
      end

      it 'rounds the thresholds down, and the urgency down to two places' do
        expect(result[:tables].first).to include(
          vacuum_threshold: 70, vacuum_urgency: 2.99, analyze_threshold: 150, analyze_urgency: 0.99
        )
      end
    end

    context 'when an urgency has two places already' do
      let(:rows) { [row('vacuum_urgency' => 2.3, 'analyze_urgency' => 0.29)] }

      it 'keeps it' do
        expect(result[:tables].first).to include(vacuum_urgency: 2.3, analyze_urgency: 0.29)
      end
    end

    context 'when a threshold is zero' do
      let(:rows) { [row('vacuum_threshold' => 0.0, 'vacuum_urgency' => nil)] }

      it 'reports no urgency for the table' do
        expect(result[:tables].first).to include(vacuum_threshold: 0, vacuum_urgency: nil)
      end
    end

    context 'when autovacuum is disabled for a table' do
      let(:rows) { [row('autovacuum_enabled' => false)] }

      it 'says so' do
        expect(result[:tables].first).to include(autovacuum_enabled: false)
      end
    end

    context 'when more tables are due than are listed' do
      let(:rows) { [row('tables_count' => 57), row('table_name' => 'notes', 'tables_count' => 57)] }

      it 'reports the count of all of them' do
        expect(result).to include(tables_count: 57)
      end
    end

    context 'when the query counts a table as overdue' do
      let(:rows) do
        [row('dead_tuples' => 12_800, 'vacuum_threshold' => 4000.0, 'vacuum_urgency' => 3.2, 'overdue_count' => 1)]
      end

      it 'raises a warning that names both bars', :aggregate_failures do
        expect(result).to include(severity: 'warning', counts: { 'warning' => 1 })
        expect(result[:findings]).to contain_exactly({
          severity: 'warning',
          code: 'autovacuum_backlog_overdue',
          message: start_with(
            '1 table has more than 3 times the dead tuples that trigger autovacuum and more than 10,000 dead tuples.'
          )
        })
      end
    end

    context 'when the query counts more overdue tables than are listed' do
      let(:rows) do
        [row('dead_tuples' => 12_800, 'vacuum_threshold' => 4000.0, 'vacuum_urgency' => 3.2,
          'tables_count' => 57, 'overdue_count' => 23)]
      end

      it 'counts all of them in the warning' do
        expect(result[:findings].first[:message]).to start_with(
          '23 tables have more than 3 times the dead tuples that trigger autovacuum and more than 10,000 ' \
            'dead tuples each.'
        )
      end
    end

    context 'when the statistics counters were reset' do
      let(:stats_reset) { Time.utc(2026, 11, 30, 2, 0, 0) }

      it 'reports when' do
        expect(result).to include(stats_reset: stats_reset)
      end
    end

    context 'when the role cannot see other sessions' do
      let(:activity_readable) { false }

      it 'reports the running workers as unknown without counting them', :aggregate_failures do
        expect(result[:workers]).to eq(running: nil, max: 3)
        expect(connection).not_to have_received(:select_value).with(described_class::RUNNING_WORKERS_SQL)
      end
    end

    context 'when reading pg_stat_activity fails' do
      let(:error) { ActiveRecord::StatementInvalid.new('permission denied for view pg_stat_activity') }

      before do
        allow(error).to receive(:cause).and_return(cause)
        allow(connection).to receive(:select_value).with(described_class::RUNNING_WORKERS_SQL).and_raise(error)
      end

      context 'with a privilege error' do
        let(:cause) { PG::InsufficientPrivilege.new }

        it 'reports the running workers as unknown' do
          expect(result[:workers]).to eq(running: nil, max: 3)
        end
      end

      context 'with any other error' do
        let(:cause) { PG::QueryCanceled.new }

        it 'raises' do
          expect { result }.to raise_error(ActiveRecord::StatementInvalid)
        end
      end
    end
  end

  # Uses the real connection. A dead tuple reaches the statistics only when its transaction
  # commits, so these examples cannot run inside the transaction other specs are wrapped in.
  describe 'the backlog query', :delete do
    using RSpec::Parameterized::TableSyntax

    let(:connection) { ApplicationRecord.connection }
    let(:schema) { 'autovacuum_backlog_test' }

    # PostgreSQL's defaults, set on the tables so the examples do not depend on how the server is tuned.
    let(:stock_thresholds) do
      'autovacuum_vacuum_threshold = 50, autovacuum_vacuum_scale_factor = 0.2, ' \
        'autovacuum_analyze_threshold = 50, autovacuum_analyze_scale_factor = 0.1'
    end

    let(:server_vacuum_threshold) do
      connection.select_value("SELECT current_setting('autovacuum_vacuum_threshold')").to_i
    end

    let(:low_thresholds) do
      'autovacuum_vacuum_threshold = 10, autovacuum_vacuum_scale_factor = 0, ' \
        'autovacuum_analyze_threshold = 5, autovacuum_analyze_scale_factor = 0'
    end

    let(:candidate_threshold) { 10 }
    let(:candidate_dead_tuples) { 10_001 }

    # Each statement commits on its own: a pending counter is flushed when its transaction ends,
    # and the forced flush has to land before ANALYZE, which overwrites the live and dead counts.
    around do |example|
      drop_test_schema
      [
        "CREATE SCHEMA #{schema}",
        # No dead tuples, so autovacuum can stay enabled here
        "CREATE TABLE #{schema}._test_clean (id bigint)",
        # autovacuum would vacuum or analyze the rest behind the example's back
        "CREATE TABLE #{schema}._test_default (id bigint) WITH (autovacuum_enabled = false)",
        "CREATE TABLE #{schema}._test_at_threshold (id bigint) WITH (autovacuum_enabled = false, #{stock_thresholds})",
        "CREATE TABLE #{schema}._test_over_threshold (id bigint) " \
          "WITH (autovacuum_enabled = false, #{stock_thresholds})",
        "CREATE TABLE #{schema}._test_own_settings (id bigint) WITH (autovacuum_enabled = false, #{low_thresholds})",
        "CREATE TABLE #{schema}._test_candidate (id bigint) WITH (autovacuum_enabled = false, " \
          "autovacuum_vacuum_threshold = #{candidate_threshold}, autovacuum_vacuum_scale_factor = 0)",
        "CREATE TABLE #{schema}._test_zero_threshold (id bigint) WITH (autovacuum_enabled = false, " \
          "autovacuum_vacuum_threshold = 0, autovacuum_vacuum_scale_factor = 0)",
        "CREATE TABLE #{schema}._test_parent (id bigint) PARTITION BY RANGE (id)",
        "CREATE TABLE #{schema}._test_leaf PARTITION OF #{schema}._test_parent " \
          "FOR VALUES FROM (MINVALUE) TO (MAXVALUE) WITH (autovacuum_enabled = false, #{stock_thresholds})",
        "INSERT INTO #{schema}._test_default SELECT g FROM generate_series(1, #{server_vacuum_threshold} + 10) g",
        "INSERT INTO #{schema}._test_clean SELECT g FROM generate_series(1, 10) g",
        "INSERT INTO #{schema}._test_at_threshold SELECT g FROM generate_series(1, 1000) g",
        "INSERT INTO #{schema}._test_over_threshold SELECT g FROM generate_series(1, 1000) g",
        "INSERT INTO #{schema}._test_own_settings SELECT g FROM generate_series(1, 100) g",
        "INSERT INTO #{schema}._test_candidate SELECT g FROM generate_series(1, #{candidate_dead_tuples} + 10) g",
        "INSERT INTO #{schema}._test_zero_threshold SELECT g FROM generate_series(1, 10) g",
        "INSERT INTO #{schema}._test_parent SELECT g FROM generate_series(1, 100) g",
        'SELECT pg_stat_force_next_flush()',
        # reltuples becomes 1000, so the vacuum threshold is 50 + 0.2 * 1000 = 250
        "ANALYZE #{schema}._test_at_threshold",
        "ANALYZE #{schema}._test_over_threshold",
        # never analyzed, so its threshold is the server's autovacuum_vacuum_threshold alone
        "DELETE FROM #{schema}._test_default WHERE id <= #{server_vacuum_threshold} + 1",
        "DELETE FROM #{schema}._test_at_threshold WHERE id <= 250",
        "DELETE FROM #{schema}._test_over_threshold WHERE id <= 251",
        "DELETE FROM #{schema}._test_own_settings WHERE id <= 30",
        "DELETE FROM #{schema}._test_candidate WHERE id <= #{candidate_dead_tuples}",
        "DELETE FROM #{schema}._test_zero_threshold WHERE id <= 1",
        "DELETE FROM #{schema}._test_parent WHERE id <= 60",
        'SELECT pg_stat_force_next_flush()'
      ].each { |statement| connection.execute(statement) }
      example.run
    ensure
      drop_test_schema
    end

    def drop_test_schema
      connection.execute("DROP SCHEMA IF EXISTS #{schema} CASCADE")
    end

    # @note The query covers the schemas on the search path, so the test schema joins it for one
    #   transaction. Statistics are cached per transaction, so every read in the block sees the same counts.
    def with_test_schema
      connection.transaction do
        connection.execute(
          "SELECT set_config('search_path', '#{schema}, ' || current_setting('search_path'), true)"
        )

        yield
      end
    end

    # @note Both readings are taken in one transaction, so they see the same counts for the
    #   tables outside the test schema.
    def added_by_test_schema(count, min_dead_tuples: 0)
      without_schema, with_schema = connection.transaction do
        [
          backlog_rows(min_dead_tuples: min_dead_tuples).first,
          with_test_schema { backlog_rows(min_dead_tuples: min_dead_tuples) }.first
        ]
      end

      (with_schema || { count => 0 })[count] - (without_schema || { count => 0 })[count]
    end

    # @note Without a minimum unless an example sets one, so that small tables can show the thresholds.
    def backlog_rows(limit: 100_000, min_dead_tuples: 0)
      connection.select_all(
        format(described_class::BACKLOG_SQL, limit: limit, min_dead_tuples: min_dead_tuples)
      ).to_a
    end

    def test_rows
      with_test_schema { backlog_rows }.select { |row| row['schema_name'] == schema }
    end

    def test_row(table_name)
      test_rows.find { |row| row['table_name'] == table_name }
    end

    # _test_default takes the server settings, so its place in the order depends on them.
    it 'lists every ordinary table that is due, most urgent first', :aggregate_failures do
      names = test_rows.pluck('table_name')

      expect(names - ['_test_default']).to eq(%w[
        _test_zero_threshold _test_candidate _test_own_settings _test_leaf _test_over_threshold
      ])
      expect(names).to include('_test_default')
    end

    it 'builds the vacuum threshold on reltuples and compares strictly', :aggregate_failures do
      rows = test_rows

      expect(rows.pluck('table_name')).not_to include('_test_at_threshold')
      expect(rows.find { |row| row['table_name'] == '_test_over_threshold' }).to include(
        'reltuples' => 1000.0, 'dead_tuples' => 251, 'vacuum_threshold' => 250.0
      )
    end

    it 'uses the server settings alone for a table that was never vacuumed or analyzed' do
      server = connection.select_one(<<~SQL)
        SELECT current_setting('autovacuum_vacuum_threshold')::real AS vacuum_threshold,
          current_setting('autovacuum_analyze_threshold')::real AS analyze_threshold
      SQL

      expect(test_row('_test_default')).to include(
        'reltuples' => -1.0, 'dead_tuples' => server_vacuum_threshold + 1,
        'vacuum_threshold' => server['vacuum_threshold'], 'analyze_threshold' => server['analyze_threshold']
      )
    end

    it 'prefers the storage parameters of a table over the server settings', :aggregate_failures do
      expect(test_row('_test_own_settings')).to include(
        'dead_tuples' => 30, 'vacuum_threshold' => 10.0, 'vacuum_urgency' => 3.0,
        'analyze_threshold' => 5.0, 'analyze_due' => true, 'autovacuum_enabled' => false
      )
      expect(test_row('_test_zero_threshold')).to include(
        'dead_tuples' => 1, 'vacuum_threshold' => 0.0, 'vacuum_urgency' => nil
      )
    end

    it 'reports no vacuum age for a table that has no vacuum on record' do
      expect(test_row('_test_over_threshold')).to include(
        'last_vacuum' => nil, 'last_autovacuum' => nil, 'vacuum_age_seconds' => nil, 'analyze_count' => 1
      )
    end

    it 'compares changes since the last analyze with the analyze threshold' do
      expect(test_row('_test_over_threshold')).to include(
        'modifications_since_analyze' => 251, 'analyze_threshold' => 150.0, 'analyze_due' => true
      )
    end

    it 'counts every table that is due' do
      expect(added_by_test_schema('tables_count')).to eq(6)
    end

    describe 'with the minimum of dead tuples' do
      let(:minimum) { described_class::MIN_DEAD_TUPLES }

      where(:case_name, :candidate_threshold, :candidate_dead_tuples, :reported, :overdue) do
        'over its threshold, one dead tuple past the minimum'     | 4_000  | 10_001 | 1 | 0
        'over its threshold, at exactly the minimum'              | 4_000  | 10_000 | 0 | 0
        'over its threshold, far under the minimum'               | 10     | 31     | 0 | 0
        'past the minimum, under its threshold'                   | 20_000 | 15_000 | 0 | 0
        'past the minimum, at exactly three times its threshold'  | 4_000  | 12_000 | 1 | 0
        'past the minimum, one dead tuple past three times'       | 4_000  | 12_001 | 1 | 1
        'far past its threshold, one dead tuple past the minimum' | 10     | 10_001 | 1 | 1
        'far past its threshold, at exactly the minimum'          | 10     | 10_000 | 0 | 0
        'with a threshold of zero, past the minimum'              | 0      | 10_001 | 1 | 1
        'with a threshold of zero, under the minimum'             | 0      | 1      | 0 | 0
      end

      with_them do
        it 'reports the table only when it is past both, and counts it as overdue past three times',
          :aggregate_failures do
          expect(added_by_test_schema('tables_count', min_dead_tuples: minimum)).to eq(reported)
          expect(added_by_test_schema('overdue_count', min_dead_tuples: minimum)).to eq(overdue)
        end
      end

      it 'leaves out every table under it, whatever its share of the threshold' do
        names = with_test_schema { backlog_rows(min_dead_tuples: minimum) }
          .select { |row| row['schema_name'] == schema }.pluck('table_name')

        expect(names).to eq(['_test_candidate'])
      end
    end

    it 'applies the limit after counting', :aggregate_failures do
      limited = with_test_schema { backlog_rows(limit: 2) }

      expect(limited.size).to eq(2)
      expect(limited.first['tables_count']).to be >= 6
    end

    it 'reports the backlog and the workers through the check', :aggregate_failures do
      result = with_test_schema { described_class.new(connection).execute }

      expect(result[:tables].select { |table| table[:schema_name] == schema }).to contain_exactly(
        a_hash_including(
          table_name: '_test_candidate', estimated_rows: nil, dead_tuples: 10_001, vacuum_threshold: 10,
          autovacuum_enabled: false
        )
      )
      expect(result[:findings].pluck(:code)).to eq(['autovacuum_backlog_overdue'])
      expect(result[:workers][:max]).to be > 0

      readable = connection.select_value(described_class::ACTIVITY_READABLE_SQL)
      expect(result[:workers][:running]).to readable ? be_an(Integer) : be_nil
    end

    # @note The role is rolled back with the transaction that creates it.
    def workers_seen_by_new_role(*setup)
      result = nil

      connection.transaction do
        connection.execute("CREATE ROLE #{schema}_role")
        setup.each { |statement| connection.execute(statement) }
        connection.execute("SET LOCAL ROLE #{schema}_role")
        result = described_class.new(connection).execute

        raise ActiveRecord::Rollback
      end

      result[:workers]
    end

    it 'reports the running workers as unknown for a role that cannot see other sessions' do
      expect(workers_seen_by_new_role).to include(running: nil)
    end

    it 'reports them as unknown for a member of pg_monitor that does not inherit its privileges' do
      workers = workers_seen_by_new_role("ALTER ROLE #{schema}_role NOINHERIT", "GRANT pg_monitor TO #{schema}_role")

      expect(workers).to include(running: nil)
    end

    it 'counts them for a member of pg_monitor' do
      expect(workers_seen_by_new_role("GRANT pg_monitor TO #{schema}_role")).to include(running: be_an(Integer))
    end
  end
end

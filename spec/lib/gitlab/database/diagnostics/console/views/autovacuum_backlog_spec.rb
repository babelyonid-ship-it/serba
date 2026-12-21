# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::Database::Diagnostics::Console::Views::AutovacuumBacklog, feature_category: :database do
  let(:buffer) { StringIO.new }
  let(:printer) { Gitlab::Database::Diagnostics::Console::Printer.new(output: buffer) }

  let(:stats_reset) { nil }
  let(:workers) { { running: 1, max: 3 } }
  let(:findings) { [] }
  let(:severity) { nil }
  let(:counts) { {} }

  let(:table) do
    {
      schema_name: 'public', table_name: 'issues', estimated_rows: 1_000_000,
      dead_tuples: 500_000, vacuum_threshold: 200_050, vacuum_urgency: 2.49,
      vacuum_age_seconds: 3.days.to_i, modifications_since_analyze: 10_000, analyze_threshold: 100_050,
      analyze_urgency: 0.09, analyze_due: false, autovacuum_enabled: true
    }
  end

  let(:tables) { [table] }
  let(:tables_count) { tables.size }

  let(:payload) do
    {
      autovacuum_backlog: {
        stats_reset: stats_reset,
        workers: workers,
        tables: tables,
        tables_count: tables_count,
        findings: findings,
        severity: severity,
        counts: counts
      }
    }
  end

  subject(:view) { described_class.new(databases: { 'main' => payload }, printer: printer) }

  before do
    Rainbow.enabled = false
  end

  def rendered
    buffer.string.split("\n")
  end

  describe '.title' do
    it { expect(described_class.title).to eq('Autovacuum backlog') }
  end

  describe '#run' do
    context 'with no findings' do
      it 'reports the database as clean and renders the table', :aggregate_failures do
        expect(view.run).to eq({})

        expect(rendered.first(8)).to eq([
          '',
          '== Autovacuum backlog ==',
          '',
          'main ... OK',
          '   Statistics reset:                not recorded',
          '   Autovacuum workers running now:  1 of 3',
          '   Tables over vacuum threshold:    1 with more than 10,000 dead tuples',
          ''
        ])
        expect(rendered[8]).to match(
          /^   TABLE\s+DEAD TUPLES\s+VACUUM THRESHOLD\s+VACUUM STATUS\s+LAST VACUUM\s+ANALYZE STATUS\s+AUTOVACUUM$/
        )
        expect(rendered.last).to match(
          /^   public\.issues\s+500,000\s+200,050\s+due \(249%\)\s+3 days ago\s+not due \(9%\)\s+enabled$/
        )
      end
    end

    context 'with a finding' do
      let(:severity) { 'warning' }
      let(:counts) { { 'warning' => 1 } }
      let(:findings) do
        [{ severity: 'warning', code: 'autovacuum_backlog_overdue', message: 'Two tables are overdue.' }]
      end

      it 'reports the count and prints the finding above the table', :aggregate_failures do
        expect(view.run).to eq('warning' => 1)

        expect(rendered[3]).to eq('main ... 1 warning')
        expect(rendered[4]).to eq('   [warning] Two tables are overdue.')
      end
    end

    context 'when a table is also due for analyze' do
      let(:table) { super().merge(modifications_since_analyze: 120_100, analyze_urgency: 1.2, analyze_due: true) }

      it 'says so, with the share of the analyze threshold' do
        view.run

        expect(rendered.last).to match(/\sdue \(249%\)\s+3 days ago\s+due \(120%\)\s/)
      end
    end

    context 'when a table is one dead tuple over its vacuum threshold' do
      let(:table) { super().merge(dead_tuples: 200_051, vacuum_urgency: 1.0) }

      it 'rounds the share down' do
        view.run

        expect(rendered.last).to match(/\sdue \(100%\)\s/)
      end
    end

    context 'when a table is just under its analyze threshold' do
      let(:table) { super().merge(modifications_since_analyze: 100_049, analyze_urgency: 0.99) }

      it 'rounds the share down, so the table does not look due' do
        view.run

        expect(rendered.last).to match(/\snot due \(99%\)\s+enabled$/)
      end
    end

    context 'when the changes of a table equal its analyze threshold' do
      let(:table) { super().merge(modifications_since_analyze: 100_050, analyze_urgency: 1.0) }

      it 'prints the full share and not due, as PostgreSQL waits for one more change' do
        view.run

        expect(rendered.last).to match(/\snot due \(100%\)\s+enabled$/)
      end
    end

    context 'when the thresholds of a table are not whole numbers' do
      let(:table) do
        super().merge(dead_tuples: 212, vacuum_threshold: 70, vacuum_urgency: 2.99,
          modifications_since_analyze: 150, analyze_threshold: 150, analyze_urgency: 0.99)
      end

      it 'prints the share of the real thresholds, not of the rounded ones' do
        view.run

        expect(rendered.last).to match(/\s212\s+70\s+due \(299%\)\s+3 days ago\s+not due \(99%\)\s+enabled$/)
      end
    end

    context 'when the vacuum threshold of a table is zero' do
      let(:table) { super().merge(vacuum_threshold: 0, vacuum_urgency: nil) }

      it 'says so in place of a share' do
        view.run

        expect(rendered.last).to match(/\s0\s+due \(threshold is 0\)\s/)
      end
    end

    context 'when the vacuum threshold of a table is below one' do
      let(:table) { super().merge(dead_tuples: 12, vacuum_threshold: 0, vacuum_urgency: 15.0) }

      it 'prints no share next to a threshold of 0' do
        view.run

        expect(rendered.last).to match(/\s12\s+0\s+due \(threshold is 0\)\s/)
      end
    end

    context 'when the analyze threshold of a table is zero' do
      let(:table) { super().merge(modifications_since_analyze: 0, analyze_threshold: 0, analyze_urgency: nil) }

      it 'says so in place of a share' do
        view.run

        expect(rendered.last).to match(/\snot due \(threshold is 0\)\s+enabled$/)
      end
    end

    context 'when a table has no vacuum on record' do
      let(:table) { super().merge(vacuum_age_seconds: nil) }

      it 'does not claim it was never vacuumed' do
        view.run

        expect(rendered.last).to match(/\snot recorded\s/)
      end
    end

    context 'when a table was vacuumed one day ago' do
      let(:table) { super().merge(vacuum_age_seconds: 1.day.to_i) }

      it 'renders the unit in the singular' do
        view.run

        expect(rendered.last).to match(/\s1 day ago\s/)
      end
    end

    context 'when a table was vacuumed within the last second' do
      let(:table) { super().merge(vacuum_age_seconds: 0) }

      it 'renders an age' do
        view.run

        expect(rendered.last).to match(/\s0 seconds ago\s/)
      end
    end

    context 'when autovacuum is disabled for a table' do
      let(:table) { super().merge(autovacuum_enabled: false) }

      it 'says so' do
        view.run

        expect(rendered.last).to end_with('disabled')
      end
    end

    context 'when more tables are due than are listed' do
      let(:tables_count) { 1_234 }

      it 'counts all of them and says how many are listed', :aggregate_failures do
        view.run

        expect(rendered[6]).to eq('   Tables over vacuum threshold:    1,234 with more than 10,000 dead tuples')
        expect(rendered.last).to eq('   Only the 20 most urgent of these 1,234 tables are listed.')
      end
    end

    context 'when no table is due' do
      let(:tables) { [] }

      it 'says so', :aggregate_failures do
        view.run

        expect(rendered[6]).to eq('   Tables over vacuum threshold:    0 with more than 10,000 dead tuples')
        expect(rendered.last).to eq(
          '   No table with more than 10,000 dead tuples is over its vacuum threshold.'
        )
      end
    end

    context 'when the statistics were reset' do
      let(:stats_reset) { Time.utc(2026, 11, 30, 2, 0, 0) }

      it 'prints when' do
        view.run

        expect(rendered[4]).to eq('   Statistics reset:                2026-11-30T02:00:00Z')
      end
    end

    context 'when the running workers cannot be read' do
      let(:workers) { { running: nil, max: 3 } }

      it 'does not print a zero' do
        view.run

        expect(rendered[5]).to eq('   Autovacuum workers running now:  not available of 3')
      end
    end

    context 'when the database is unavailable' do
      let(:payload) { { error: 'Failed to gather information for database: main' } }

      it 'counts an error and prints it', :aggregate_failures do
        expect(view.run).to eq('error' => 1)

        expect(rendered[3]).to eq('main ... unavailable')
      end
    end
  end
end

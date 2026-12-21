# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::Database::Diagnostics::Console::Views::BatchedBackgroundMigrations,
  feature_category: :database do
  let(:buffer) { StringIO.new }
  let(:printer) { Gitlab::Database::Diagnostics::Console::Printer.new(output: buffer) }

  let(:migrations) { [] }
  let(:migrations_capped) { false }
  let(:findings) { [] }
  let(:severity) { nil }
  let(:counts) { {} }

  let(:payload) do
    {
      batched_background_migrations: {
        migrations: migrations,
        migrations_capped: migrations_capped,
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
    it { expect(described_class.title).to eq('Batched background migrations') }
  end

  describe '#run' do
    context 'with no failed or unfinished migrations' do
      it 'reports the database as clean without a table', :aggregate_failures do
        expect(view.run).to eq({})

        expect(buffer.string).to eq("\n== Batched background migrations ==\n\nmain ... OK\n\n")
      end
    end

    context 'with failed and unfinished migrations' do
      let(:severity) { 'error' }
      let(:counts) { { 'error' => 1, 'warning' => 1 } }

      let(:findings) do
        [
          { severity: 'error', code: 'batched_background_migrations_failed', message: 'One failed.' },
          { severity: 'warning', code: 'batched_background_migrations_unfinished', message: 'One is not finished.' }
        ]
      end

      let(:migrations) do
        [
          { id: 7, job_class_name: 'BackfillA', table_name: 'issues', column_name: 'id', status: 'failed' },
          { id: 8, job_class_name: 'BackfillB', table_name: 'users', column_name: 'id', status: 'active' }
        ]
      end

      it 'renders the findings and each migration', :aggregate_failures do
        expect(view.run).to eq({ 'error' => 1, 'warning' => 1 })

        expect(rendered).to include('main ... 1 error, 1 warning')
        expect(rendered.grep(/^   \[/)).to eq([
          '   [error]   One failed.',
          '   [warning] One is not finished.'
        ])
        expect(rendered.last(4)).to match([
          /^   ID\s+JOB CLASS\s+TABLE\s+COLUMN\s+STATUS$/,
          /^   -+\s+-+\s+-+\s+-+\s+-+$/,
          /^   main_7\s+BackfillA\s+issues\s+id\s+failed$/,
          /^   main_8\s+BackfillB\s+users\s+id\s+active$/
        ])
      end

      context 'when the check cut the list' do
        let(:migrations_capped) { true }

        it 'says so under the table' do
          view.run

          expect(rendered.last)
            .to eq('   Only the first 50 migrations are listed. The findings count every migration.')
        end
      end
    end

    context 'when the collector could not read the database' do
      let(:payload) { { error: 'Failed to gather information for database: main' } }

      it 'counts an error and points at the logs for the cause', :aggregate_failures do
        expect(view.run).to eq({ 'error' => 1 })

        expect(rendered).to include(
          'main ... unavailable',
          '   Failed to gather information for database: main'
        )
        expect(buffer.string).to include('sent to the exception tracker')
      end
    end
  end
end

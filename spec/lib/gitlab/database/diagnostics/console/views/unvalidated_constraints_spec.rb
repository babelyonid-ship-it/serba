# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::Database::Diagnostics::Console::Views::UnvalidatedConstraints, feature_category: :database do
  let(:buffer) { StringIO.new }
  let(:printer) { Gitlab::Database::Diagnostics::Console::Printer.new(output: buffer) }

  let(:constraints) { [] }
  let(:constraints_capped) { false }
  let(:checked_count) { 0 }
  let(:findings) { [] }
  let(:severity) { nil }
  let(:counts) { {} }

  let(:payload) do
    {
      constraints: constraints,
      constraints_capped: constraints_capped,
      checked_count: checked_count,
      findings: findings,
      severity: severity,
      counts: counts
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
    it { expect(described_class.title).to eq('Unvalidated constraints') }
  end

  describe '.collector' do
    it { expect(described_class.collector).to eq(Gitlab::Database::UnvalidatedConstraintsInformation) }
  end

  describe '#run' do
    context 'with no violating or unchecked constraints' do
      let(:checked_count) { 37 }

      it 'reports the database as clean with the number of constraints checked', :aggregate_failures do
        expect(view.run).to eq({})

        expect(buffer.string)
          .to eq("\n== Unvalidated constraints ==\n\nmain ... OK\n   Constraints checked: 37\n\n")
      end
    end

    context 'with violated and unchecked constraints' do
      let(:severity) { 'warning' }
      let(:counts) { { 'warning' => 2 } }

      let(:findings) do
        [
          { severity: 'warning', code: 'unvalidated_constraints_violated', message: 'Rows violate it.' },
          { severity: 'warning', code: 'unvalidated_constraints_not_checked', message: 'Not checked.' }
        ]
      end

      let(:constraints) do
        [
          { schema_name: 'public', table_name: '_diagnostics_probe', constraint_name: 'probe_not_null',
            definition: '(v IS NOT NULL)', status: 'violated' },
          { schema_name: 'public', table_name: 'releases', constraint_name: 'check_tag',
            definition: '(tag IS NOT NULL)', status: 'not_checked' }
        ]
      end

      it 'renders the findings and each constraint', :aggregate_failures do
        expect(view.run).to eq({ 'warning' => 2 })

        expect(rendered).to include('main ... 2 warnings')
        expect(rendered.grep(/^   \[/)).to match_array(['   [warning] Rows violate it.', '   [warning] Not checked.'])
        expect(rendered.last(4)).to match([
          /^   TABLE\s+CONSTRAINT\s+DEFINITION\s+STATUS$/,
          /^   -+\s+-+\s+-+\s+-+$/,
          /^   public\._diagnostics_probe\s+probe_not_null\s+\(v IS NOT NULL\)\s+violated$/,
          /^   public\.releases\s+check_tag\s+\(tag IS NOT NULL\)\s+not checked$/
        ])
      end

      context 'when the check cut the list' do
        let(:constraints_capped) { true }

        it 'says so under the table' do
          view.run

          expect(rendered.last)
            .to eq('   Only the first 50 constraints are listed. The findings count every constraint.')
        end
      end
    end

    context 'when the collector could not read the database' do
      let(:payload) { { error: 'Failed to gather information for database: main' } }

      it 'counts an error and points at the logs for the cause', :aggregate_failures do
        expect(view.run).to eq({ 'error' => 1 })

        expect(rendered).to include('main ... unavailable', '   Failed to gather information for database: main')
        expect(buffer.string).to include('sent to the exception tracker')
      end
    end
  end
end

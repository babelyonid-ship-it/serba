# frozen_string_literal: true

require 'fast_spec_helper'

require_relative '../../../tooling/quality/value_class_baseline'

RSpec.describe Quality::ValueClassBaseline, feature_category: :tooling do
  def line(key, state: 'seeded', covered: '-', missing: '-', type: 'integer')
    "#{key} #{type} #{state} #{covered} #{missing}\n"
  end

  subject(:comparison) { described_class.new(baseline: baseline, current: current) }

  describe '#regressions' do
    context 'when a column no longer covers a class it used to' do
      let(:baseline) { line('widgets.size', covered: 'zero,positive', missing: 'negative') }
      let(:current)  { line('widgets.size', covered: 'positive', missing: 'zero,negative') }

      it 'names the column and the class it lost' do
        expect(comparison.regressions.map(&:summary)).to eq(['widgets.size: zero'])
      end
    end

    context 'when a seeded table stops holding rows' do
      let(:baseline) { line('widgets.name', covered: 'present,null', missing: 'empty') }
      let(:current)  { line('widgets.name', state: 'empty', covered: '-', missing: 'present,null,empty') }

      it 'reports every class the column held as lost' do
        expect(comparison.regressions.map(&:summary)).to contain_exactly('widgets.name: null, present')
      end
    end

    context 'when a column that had no gaps loses its only class' do
      let(:baseline) { line('widgets.size', covered: 'zero', missing: '-') }
      let(:current)  { line('widgets.size', covered: '-', missing: 'zero') }

      it 'reports the loss and claims no gap was closed', :aggregate_failures do
        expect(comparison.regressions.map(&:summary)).to contain_exactly('widgets.size: zero')
        expect(comparison.covered_since).to be_empty
      end
    end

    context 'when a schema change puts a class out of reach' do
      let(:baseline) { line('widgets.name', covered: 'present,null', missing: 'empty') }
      let(:current)  { line('widgets.name', covered: 'present', missing: 'empty') }

      it 'is not a regression, because the class left both sets', :aggregate_failures do
        expect(comparison.regressions).to be_empty
        expect(comparison.covered_since).to be_empty
      end
    end

    context 'when coverage is unchanged' do
      let(:baseline) { line('widgets.size', covered: 'zero', missing: 'negative') }
      let(:current)  { line('widgets.size', covered: 'zero', missing: 'negative') }

      it 'reports nothing' do
        expect(comparison.regressions).to be_empty
      end
    end

    context 'when a column gains a class' do
      let(:baseline) { line('widgets.size', covered: 'zero', missing: 'negative') }
      let(:current)  { line('widgets.size', covered: 'zero,negative', missing: '-') }

      it 'is not a regression' do
        expect(comparison.regressions).to be_empty
      end
    end
  end

  describe '#unlisted' do
    let(:baseline) { line('widgets.size', covered: 'zero') }

    context 'with a seeded column the baseline has never seen' do
      let(:current) { baseline + line('gadgets.size', covered: 'zero') }

      it 'names it' do
        expect(comparison.unlisted).to eq(['gadgets.size'])
      end
    end

    context 'with a column of a table that holds no rows' do
      let(:current) { baseline + line('gadgets.size', state: 'empty', missing: 'zero') }

      it 'ignores it' do
        expect(comparison.unlisted).to be_empty
      end
    end
  end

  describe '#covered_since' do
    let(:baseline) { line('widgets.size', covered: 'zero', missing: 'negative,positive') }
    let(:current)  { line('widgets.size', covered: 'zero,negative', missing: 'positive') }

    it 'names the gap that is now covered' do
      expect(comparison.covered_since.map(&:summary)).to eq(['widgets.size: negative'])
    end
  end

  describe '#absent' do
    let(:baseline) { line('widgets.size', covered: 'zero') + line('widgets.gone', covered: 'zero') }
    let(:current)  { line('widgets.size', covered: 'zero') }

    it 'names the baseline column that the report no longer has' do
      expect(comparison.absent).to eq(['widgets.gone'])
    end
  end

  describe '#exempt' do
    let(:column) { 'application_settings.dns_rebinding_protection_enabled' }

    context 'when the environment flipped the class the column covers' do
      let(:baseline) { line(column, type: 'boolean', covered: 'true', missing: 'false') }
      let(:current)  { line(column, type: 'boolean', covered: 'false', missing: 'true') }

      it 'names it and reports neither a loss nor a closed gap', :aggregate_failures do
        expect(comparison.exempt).to eq([column])
        expect(comparison.regressions).to be_empty
        expect(comparison.covered_since).to be_empty
        expect(comparison).not_to be_stale
      end
    end

    context 'when the report no longer holds the column' do
      let(:baseline) { line(column, type: 'boolean', covered: 'true') }
      let(:current)  { line('widgets.size', covered: 'zero') }

      it 'leaves it to the absent list rather than calling it exempt', :aggregate_failures do
        expect(comparison.exempt).to be_empty
        expect(comparison.absent).to eq([column])
      end
    end
  end

  describe 'parsing' do
    let(:baseline) { line('widgets.size', covered: 'zero') }

    context 'with a truncated line' do
      let(:current) { "widgets.size integer seeded\n" }

      it 'ignores it rather than reading every class as lost', :aggregate_failures do
        expect(comparison.regressions).to be_empty
        expect(comparison.absent).to eq(['widgets.size'])
      end
    end

    context 'with the same column repeated' do
      let(:current) { line('widgets.size', covered: 'zero') * 3 }

      it 'counts it once', :aggregate_failures do
        expect(comparison.current_size).to eq(1)
        expect(comparison.regressions).to be_empty
      end
    end
  end

  describe 'measurement guards' do
    let(:baseline) { line('widgets.size', covered: 'zero') }

    context 'when the report could not be written' do
      let(:current) { '' }

      it 'reads as a measurement that did not run' do
        expect(comparison).not_to be_measured
      end
    end

    context 'when the report holds nothing parseable' do
      let(:current) { "\n\n" }

      it 'is not a measurement either' do
        expect(comparison).not_to be_measured
      end
    end

    context 'when no baseline has been recorded' do
      let(:baseline) { '' }
      let(:current) { line('widgets.size', covered: 'zero') }

      it 'says so instead of reporting every column as unlisted' do
        expect(comparison).not_to be_recorded
      end
    end

    context 'with both sides present' do
      let(:current) { baseline }

      it { expect(comparison).to be_measured }
      it { expect(comparison).to be_recorded }
    end
  end

  describe '#stale?' do
    let(:baseline) { line('widgets.size', covered: 'zero', missing: 'negative') }

    context 'when the report matches the baseline' do
      let(:current) { baseline }

      it { expect(comparison).not_to be_stale }
    end

    context 'when the report has a column the baseline does not list' do
      let(:current) { baseline + line('gadgets.size', covered: 'zero') }

      it { expect(comparison).to be_stale }
    end

    context 'when the baseline lists a column the report no longer holds' do
      let(:baseline) do
        line('widgets.size', covered: 'zero', missing: 'negative') + line('gadgets.size', covered: 'zero')
      end

      let(:current) { line('widgets.size', covered: 'zero', missing: 'negative') }

      it { expect(comparison).to be_stale }
    end

    context 'when a gap the baseline recorded is now covered' do
      let(:current) { line('widgets.size', covered: 'zero,negative') }

      it { expect(comparison).to be_stale }
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'

require_relative '../../../../tooling/quality/value_class_baseline'

RSpec.describe 'gitlab:seed:value_class_baseline_check', :silence_stdout, feature_category: :tooling do
  let(:baseline_file) { Tempfile.new('baseline') }
  let(:report_file) { Tempfile.new('coverage') }

  before do
    Rake.application.rake_require 'tasks/gitlab/seed'
    stub_env('FIXTURE_COVERAGE_FILE', report_file.path)
    allow(Gitlab).to receive(:ee?).and_return(true)
  end

  after do
    baseline_file.close!
    report_file.close!
  end

  def write(file, *lines)
    File.write(file.path, lines.map { |line| "#{line}\n" }.join)
  end

  it 'reports a column that no longer covers a class it used to' do
    write(baseline_file, 'widgets.size integer seeded zero,positive negative')
    write(report_file, 'widgets.size integer seeded positive zero,negative')

    expect do
      run_rake_task('gitlab:seed:value_class_baseline_check', baseline_file.path)
    end.to output(/1 column\(s\) lost a class they covered:\s+widgets\.size: zero/).to_stdout
  end

  it 'says so when nothing regressed' do
    write(baseline_file, 'widgets.size integer seeded zero -')
    write(report_file, 'widgets.size integer seeded zero -')

    expect do
      run_rake_task('gitlab:seed:value_class_baseline_check', baseline_file.path)
    end.to output(/No column has lost a class it covered/).to_stdout
  end

  it 'never fails the job, whatever it finds' do
    write(baseline_file, 'widgets.size integer seeded zero -')
    write(report_file, 'widgets.size integer seeded - zero')

    expect { run_rake_task('gitlab:seed:value_class_baseline_check', baseline_file.path) }.not_to raise_error
  end

  it 'counts what a gate would fail on' do
    write(baseline_file, 'widgets.size integer seeded zero -')
    write(report_file, 'widgets.size integer seeded - zero')

    expect do
      run_rake_task('gitlab:seed:value_class_baseline_check', baseline_file.path)
    end.to output(/A gate would fail this job on 1 column\(s\)/).to_stdout
  end

  context 'with more regressions than the log should carry' do
    it 'caps the list and says how many it left out' do
      columns = (1..21).map { |n| format('widgets.c%<n>02d integer seeded', n: n) }
      write(baseline_file, *columns.map { |c| "#{c} zero -" })
      write(report_file, *columns.map { |c| "#{c} - zero" })

      expect { run_rake_task('gitlab:seed:value_class_baseline_check', baseline_file.path) }
        .to output(/\.\.\. and 1 more/).to_stdout
    end
  end

  context 'when the report holds no columns' do
    it 'says the baseline was not checked rather than printing a false all-clear' do
      write(baseline_file, 'widgets.size integer seeded zero -')
      File.unlink(report_file.path)

      expect do
        run_rake_task('gitlab:seed:value_class_baseline_check', baseline_file.path)
      end.to output(/holds no report, so the baseline was not checked/).to_stdout
    end
  end

  context 'when no baseline has been committed' do
    it 'says there is nothing to compare' do
      File.unlink(baseline_file.path)
      write(report_file, 'widgets.size integer seeded zero -')

      expect do
        run_rake_task('gitlab:seed:value_class_baseline_check', baseline_file.path)
      end.to output(/nothing to compare/).to_stdout
    end
  end

  context 'when the report lists a column the baseline does not' do
    it 'points at the script that refreshes it' do
      write(baseline_file, 'widgets.size integer seeded zero -')
      write(report_file, 'widgets.size integer seeded zero -', 'gadgets.size integer seeded zero -')

      expect { run_rake_task('gitlab:seed:value_class_baseline_check', baseline_file.path) }
        .to output(%r{Refresh it with scripts/regenerate-value-class-baseline}).to_stdout
    end
  end

  context 'when no baseline path is given' do
    it 'falls back to the committed baseline' do
      write(report_file, 'widgets.size integer seeded zero -')

      expect { run_rake_task('gitlab:seed:value_class_baseline_check') }
        .to output(/column\(s\) recorded/).to_stdout
    end
  end

  context 'when the run is a real install' do
    before do
      allow(Gitlab).to receive(:dev_or_test_env?).and_return(false)
    end

    it 'refuses to compare anything' do
      write(baseline_file, 'widgets.size integer seeded zero -')
      write(report_file, 'widgets.size integer seeded - zero')

      expect { run_rake_task('gitlab:seed:value_class_baseline_check', baseline_file.path) }
        .to output(/only runs in development and test/).to_stdout
    end
  end

  context 'when the run is not EE' do
    before do
      allow(Gitlab).to receive(:ee?).and_return(false)
    end

    it 'skips, because the baseline records the EE database' do
      write(baseline_file, 'widgets.size integer seeded zero -')
      write(report_file, 'widgets.size integer seeded - zero')

      expect do
        run_rake_task('gitlab:seed:value_class_baseline_check', baseline_file.path)
      end.to output(/only applies to an EE run/).to_stdout
    end
  end

  context 'when the comparison itself raises' do
    before do
      allow(Quality::ValueClassBaseline).to receive(:new).and_raise(ArgumentError, 'boom')
    end

    it 'reports the failure instead of failing the job', :aggregate_failures do
      write(baseline_file, 'widgets.size integer seeded zero -')
      write(report_file, 'widgets.size integer seeded zero -')

      expect { run_rake_task('gitlab:seed:value_class_baseline_check', baseline_file.path) }.not_to raise_error
      expect { run_rake_task('gitlab:seed:value_class_baseline_check', baseline_file.path) }
        .to output(/baseline check skipped: ArgumentError: boom/).to_stdout
    end
  end

  context 'with a column whose value comes from the environment' do
    let(:column) { 'application_settings.dns_rebinding_protection_enabled boolean seeded' }

    it 'leaves it uncompared and counts no loss', :aggregate_failures do
      write(baseline_file, "#{column} true false")
      write(report_file, "#{column} false true")

      expect do
        run_rake_task('gitlab:seed:value_class_baseline_check', baseline_file.path)
      end.to output(/1 column\(s\) left uncompared/).to_stdout

      expect do
        run_rake_task('gitlab:seed:value_class_baseline_check', baseline_file.path)
      end.to output(/A gate would fail this job on 0 column\(s\)/).to_stdout
    end
  end
end

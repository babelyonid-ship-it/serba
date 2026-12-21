# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'gitlab:lefthook:rails_checks', feature_category: :tooling do
  using RSpec::Parameterized::TableSyntax

  before do
    Rake.application.rake_require 'tasks/gitlab/lefthook'

    Rake::Task.define_task('lefthook_spec:fail') { abort 'fail output' }
    Rake::Task.define_task('lefthook_spec:pass') { puts 'pass output' }
    Rake::Task.define_task('lefthook_spec:error') { raise 'error output' }
    Rake::Task.define_task('lefthook_spec:load_error') { raise LoadError, 'load error output' }
    stub_env('CHECKS', "lefthook_spec:fail\nlefthook_spec:pass")
  end

  it 'runs every check, and fails with the names of the failed checks' do
    report = /==> lefthook_spec:fail: failed\nfail output.*==> lefthook_spec:pass: passed\npass output/m

    expect { run_rake_task('gitlab:lefthook:rails_checks') }
      .to raise_error(SystemExit, /Failed: lefthook_spec:fail\./)
      .and output(report).to_stdout_from_any_process
  end

  context 'when a check raises' do
    it 'prints the error of the check' do
      stub_env('CHECKS', 'lefthook_spec:error lefthook_spec:load_error')
      report = /==> lefthook_spec:error: failed\n.*error output.*==> lefthook_spec:load_error: failed\n.*load error/m

      expect { run_rake_task('gitlab:lefthook:rails_checks') }
        .to raise_error(SystemExit, /Failed: lefthook_spec:error, lefthook_spec:load_error\./)
        .and output(report).to_stdout_from_any_process
    end
  end

  context 'when the forked process runs a check' do
    before do
      allow(main_object).to receive(:fork).and_yield
      allow(main_object).to receive(:exit!).and_raise(Interrupt)
    end

    where(:check, :status) do
      'lefthook_spec:pass'       | 0
      'lefthook_spec:fail'       | 1
      'lefthook_spec:error'      | 1
      'lefthook_spec:load_error' | 1
    end

    with_them do
      it 'keeps the output off the terminal, and exits with the status of the check', :aggregate_failures do
        stub_env('CHECKS', check)

        expect { run_rake_task('gitlab:lefthook:rails_checks') }
          .to raise_error(Interrupt)
          .and output('').to_stdout_from_any_process
          .and output('').to_stderr_from_any_process

        expect(main_object).to have_received(:exit!).once.with(status)
      end
    end
  end

  context 'when CHECKS is empty' do
    it 'passes' do
      stub_env('CHECKS', '')

      expect { run_rake_task('gitlab:lefthook:rails_checks') }.not_to raise_error
    end
  end
end

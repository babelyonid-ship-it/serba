# frozen_string_literal: true

require 'fast_spec_helper'
require 'open3'
require 'tmpdir'

RSpec.describe 'install_locked_gem shell function', feature_category: :tooling do
  let(:utils_path) { File.expand_path('../../../scripts/utils.sh', __dir__) }
  let(:tmp_dir) { Dir.mktmpdir }
  let(:args_file) { File.join(tmp_dir, 'gem_args.txt') }

  before do
    File.write(File.join(tmp_dir, 'Gemfile.lock'), "GEM\n  specs:\n    test_file_finder (0.3.1)\n")
  end

  after do
    FileUtils.rm_rf(tmp_dir)
  end

  # @note Kills the shell after `limit` seconds, so the example fails instead of hanging when the timeout is missing.
  def install_locked_gem(fake_gem_body, timeout_seconds: 1, limit: 15)
    bin_dir = File.join(tmp_dir, 'bin')
    FileUtils.mkdir_p(bin_dir)
    File.write(File.join(bin_dir, 'gem'), "#!/bin/sh\necho \"$@\" > '#{args_file}'\n#{fake_gem_body}\n")
    FileUtils.chmod('+x', File.join(bin_dir, 'gem'))

    env = {
      'PATH' => "#{bin_dir}:#{ENV.fetch('PATH')}",
      'GLCI_GEM_INSTALL_TIMEOUT' => timeout_seconds.to_s,
      'GLCI_OTEL_ENDPOINT' => nil
    }
    started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    Open3.popen2e(env, 'bash', '-c', <<~SH, chdir: tmp_dir, pgroup: true) do |_stdin, output, wait_thread|
      set -eo pipefail
      . '#{utils_path}'
      install_locked_gem test_file_finder
    SH

      unless wait_thread.join(limit)
        Process.kill('KILL', -wait_thread.pid)
        wait_thread.join
      end

      [wait_thread.value, Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at, output.read]
    end
  end

  it 'installs the version locked in Gemfile.lock', :aggregate_failures do
    status, _elapsed, _output = install_locked_gem('exit 0')

    expect(status).to be_success
    expect(File.read(args_file).strip).to eq('install test_file_finder --no-document --version 0.3.1')
  end

  it 'passes the gem exit status and output through', :aggregate_failures do
    status, _elapsed, output = install_locked_gem('echo "ERROR:  While executing gem"; exit 2', timeout_seconds: 30)

    expect(status.exitstatus).to eq(2)
    expect(output).to include('ERROR:  While executing gem')
    expect(output).not_to include('did not finish within')
  end

  it 'fails and says so when gem install does not finish within GLCI_GEM_INSTALL_TIMEOUT', :aggregate_failures do
    status, elapsed, output = install_locked_gem('exec sleep 60')

    expect(status).not_to be_success
    expect(status.signaled?).to be(false)
    expect(elapsed).to be < 10
    expect(output).to include('gem install test_file_finder did not finish within 1 seconds (GLCI_GEM_INSTALL_TIMEOUT)')
  end
end

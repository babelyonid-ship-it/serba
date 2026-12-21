# frozen_string_literal: true

require 'fast_spec_helper'
require 'support/shared_examples/lib/gitlab/memory/watchdog/monitor_result_shared_examples'
require 'gitlab/cluster/lifecycle_events'
require 'labkit/fields'

RSpec.describe Gitlab::Memory::Watchdog::Monitor::UniqueMemoryGrowth, feature_category: :durability_metrics do
  let(:primary_pid) { Process.pid + 1 }
  let(:primary_memory) { 2048 }
  let(:worker_memory) { 0 }
  let(:max_mem_growth) { 2 }
  let(:track_primary_memory) { false }
  let(:logger) { instance_double(::Logger, warn: nil) }

  subject(:monitor) do
    described_class.new(max_mem_growth: max_mem_growth, track_primary_memory: track_primary_memory, logger: logger)
  end

  before do
    stub_const('Gitlab::Cluster::PRIMARY_PID', primary_pid)

    allow(Gitlab::Metrics::System).to receive(:memory_usage_uss_pss).and_return({ uss: worker_memory })
    allow(Gitlab::Metrics::System).to receive(:memory_usage_uss_pss).with(
      pid: primary_pid
    ).and_return({ uss: primary_memory })
  end

  describe '#call' do
    it 'gets memory_usage_uss_pss' do
      expect(Gitlab::Metrics::System).to receive(:memory_usage_uss_pss).with(no_args)
      expect(Gitlab::Metrics::System).to receive(:memory_usage_uss_pss).with(pid: primary_pid)

      monitor.call
    end

    context 'when track_primary_memory is not passed' do
      subject(:monitor) { described_class.new(max_mem_growth: max_mem_growth) }

      it 'reads the reference memory of the primary process only once' do
        expect(Gitlab::Metrics::System).to receive(:memory_usage_uss_pss).with(pid: primary_pid).once

        monitor.call
        monitor.call
      end
    end

    context 'when track_primary_memory is disabled' do
      it 'reads the reference memory of the primary process only once' do
        expect(Gitlab::Metrics::System).to receive(:memory_usage_uss_pss).with(no_args).twice
        expect(Gitlab::Metrics::System).to receive(:memory_usage_uss_pss).with(pid: primary_pid).once

        monitor.call
        monitor.call
      end
    end

    context 'when track_primary_memory is enabled' do
      let(:track_primary_memory) { true }

      it 'reads the reference memory of the primary process on every call' do
        expect(Gitlab::Metrics::System).to receive(:memory_usage_uss_pss).with(no_args).twice
        expect(Gitlab::Metrics::System).to receive(:memory_usage_uss_pss).with(pid: primary_pid).twice

        monitor.call
        monitor.call
      end

      context 'when the reference memory of the primary process grows between calls' do
        let(:worker_memory) { (max_mem_growth * primary_memory) + 1 }

        it 'compares the worker memory with the current reference', :aggregate_failures do
          allow(Gitlab::Metrics::System).to receive(:memory_usage_uss_pss).with(pid: primary_pid)
            .and_return({ uss: primary_memory }, { uss: primary_memory * 2 })

          expect(monitor.call[:threshold_violated]).to be(true)
          expect(monitor.call[:threshold_violated]).to be(false)
        end
      end

      context 'when the reference memory of the primary process drops between calls' do
        let(:worker_memory) { (max_mem_growth * primary_memory / 2) + 1 }

        it 'keeps the highest reference', :aggregate_failures do
          allow(Gitlab::Metrics::System).to receive(:memory_usage_uss_pss).with(pid: primary_pid)
            .and_return({ uss: primary_memory }, { uss: primary_memory / 2 })

          expect(monitor.call[:threshold_violated]).to be(false)
          expect(monitor.call).to eq(threshold_violated: false, payload: {})
        end
      end

      context 'when the first reading of the reference memory is 0' do
        let(:worker_memory) { 1 }

        it 'uses a later reading of the reference', :aggregate_failures do
          allow(Gitlab::Metrics::System).to receive(:memory_usage_uss_pss).with(pid: primary_pid)
            .and_return({ uss: 0 }, { uss: primary_memory })

          expect(monitor.call[:threshold_violated]).to be(true)
          expect(monitor.call[:threshold_violated]).to be(false)
        end
      end

      context 'when the process is not a forked worker' do
        let(:primary_pid) { Process.pid }

        it 'reads the reference memory only once' do
          expect(Gitlab::Metrics::System).to receive(:memory_usage_uss_pss).with(no_args).twice
          expect(Gitlab::Metrics::System).to receive(:memory_usage_uss_pss).with(pid: primary_pid).once

          monitor.call
          monitor.call
        end
      end
    end

    context 'when the reference memory cannot be read' do
      let(:primary_memory) { 0 }
      let(:worker_memory) { 1 }
      let(:payload) do
        {
          message: 'memory limit exceeded',
          memwd_max_uss_bytes: 0,
          memwd_ref_uss_bytes: 0,
          memwd_uss_bytes: worker_memory
        }
      end

      include_examples 'returns Watchdog Monitor result', threshold_violated: true

      it 'logs a warning only once' do
        allow(::Prometheus::PidProvider).to receive(:worker_id).and_return('puma_1')

        expect(logger).to receive(:warn).with({
          Labkit::Fields::CLASS_NAME.to_s => described_class.name,
          'message' => 'unique memory reference could not be read',
          'pid' => Process.pid,
          'worker_id' => 'puma_1'
        }).once

        monitor.call
        monitor.call
      end
    end

    context 'when process exceeds threshold' do
      let(:worker_memory) { (max_mem_growth * primary_memory) + 1 }
      let(:payload) do
        {
          message: 'memory limit exceeded',
          memwd_max_uss_bytes: max_mem_growth * primary_memory,
          memwd_ref_uss_bytes: primary_memory,
          memwd_uss_bytes: worker_memory
        }
      end

      include_examples 'returns Watchdog Monitor result', threshold_violated: true
    end

    context 'when process does not exceed threshold' do
      let(:worker_memory) { (max_mem_growth * primary_memory) - 1 }
      let(:payload) { {} }

      include_examples 'returns Watchdog Monitor result', threshold_violated: false
    end
  end
end

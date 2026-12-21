# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ChaosController, feature_category: :tooling do
  it_behaves_like 'Base action controller' do
    before do
      # Stub leak_mem so we don't actually leak memory for the base action controller tests.
      allow(Gitlab::Chaos).to receive(:leak_mem).with(100, 30.seconds)
    end

    subject(:request) { get leakmem_chaos_path }
  end

  describe 'GET /-/chaos/leakmem' do
    it 'calls synchronously' do
      expect(Gitlab::Chaos).to receive(:leak_mem).with(100, 30.seconds)

      get leakmem_chaos_path

      expect(response).to have_gitlab_http_status(:ok)
    end

    it 'calls synchronously with params' do
      expect(Gitlab::Chaos).to receive(:leak_mem).with(1, 2.seconds)

      get leakmem_chaos_path, params: { memory_mb: 1, duration_s: 2 }

      expect(response).to have_gitlab_http_status(:ok)
    end

    it 'calls asynchronously' do
      expect(Chaos::LeakMemWorker).to receive(:perform_async).with(100, 30.seconds)

      get leakmem_chaos_path, params: { async: 1 }

      expect(response).to have_gitlab_http_status(:ok)
    end
  end

  describe 'GET /-/chaos/cpu_spin' do
    it 'calls synchronously' do
      expect(Gitlab::Chaos).to receive(:cpu_spin).with(30.seconds)

      get cpu_spin_chaos_path

      expect(response).to have_gitlab_http_status(:ok)
    end

    it 'calls synchronously with params' do
      expect(Gitlab::Chaos).to receive(:cpu_spin).with(3.seconds)

      get cpu_spin_chaos_path, params: { duration_s: 3 }

      expect(response).to have_gitlab_http_status(:ok)
    end

    it 'calls asynchronously' do
      expect(Chaos::CpuSpinWorker).to receive(:perform_async).with(30.seconds)

      get cpu_spin_chaos_path, params: { async: 1 }

      expect(response).to have_gitlab_http_status(:ok)
    end
  end

  describe 'GET /-/chaos/db_spin' do
    it 'calls synchronously' do
      expect(Gitlab::Chaos).to receive(:db_spin).with(30.seconds, 1.second)

      get db_spin_chaos_path

      expect(response).to have_gitlab_http_status(:ok)
    end

    it 'calls synchronously with params' do
      expect(Gitlab::Chaos).to receive(:db_spin).with(4.seconds, 5.seconds)

      get db_spin_chaos_path, params: { duration_s: 4, interval_s: 5 }

      expect(response).to have_gitlab_http_status(:ok)
    end

    it 'calls asynchronously' do
      expect(Chaos::DbSpinWorker).to receive(:perform_async).with(30.seconds, 1.second)

      get db_spin_chaos_path, params: { async: 1 }

      expect(response).to have_gitlab_http_status(:ok)
    end
  end

  describe 'GET /-/chaos/sleep' do
    it 'calls synchronously' do
      expect(Gitlab::Chaos).to receive(:sleep).with(30.seconds)

      get sleep_chaos_path

      expect(response).to have_gitlab_http_status(:ok)
    end

    it 'calls synchronously with params' do
      expect(Gitlab::Chaos).to receive(:sleep).with(5.seconds)

      get sleep_chaos_path, params: { duration_s: 5 }

      expect(response).to have_gitlab_http_status(:ok)
    end

    it 'calls asynchronously' do
      expect(Chaos::SleepWorker).to receive(:perform_async).with(30.seconds)

      get sleep_chaos_path, params: { async: 1 }

      expect(response).to have_gitlab_http_status(:ok)
    end
  end

  describe 'GET /-/chaos/kill' do
    it 'calls synchronously' do
      expect(Gitlab::Chaos).to receive(:kill).with('KILL')

      get kill_chaos_path

      expect(response).to have_gitlab_http_status(:ok)
    end

    it 'calls asynchronously' do
      expect(Chaos::KillWorker).to receive(:perform_async).with('KILL')

      get kill_chaos_path, params: { async: 1 }

      expect(response).to have_gitlab_http_status(:ok)
    end
  end

  describe 'GET /-/chaos/quit' do
    it 'calls synchronously' do
      expect(Gitlab::Chaos).to receive(:kill).with('QUIT')

      get quit_chaos_path

      expect(response).to have_gitlab_http_status(:ok)
    end

    it 'calls asynchronously' do
      expect(Chaos::KillWorker).to receive(:perform_async).with('QUIT')

      get quit_chaos_path, params: { async: 1 }

      expect(response).to have_gitlab_http_status(:ok)
    end
  end

  describe 'POST /-/chaos/gc' do
    let(:gc_stat) { GC.stat.stringify_keys }

    it 'runs a full GC on the current web worker', :aggregate_failures do
      allow(Prometheus::PidProvider).to receive(:worker_id).and_return('worker-0')
      allow(Gitlab::Chaos).to receive(:run_gc).and_return(gc_stat)

      post gc_chaos_path

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response['worker_id']).to eq('worker-0')
      expect(json_response['gc_stat']).to eq(gc_stat)
    end
  end
end

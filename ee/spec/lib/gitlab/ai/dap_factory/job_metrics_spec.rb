# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Ai::DapFactory::JobMetrics, feature_category: :dap_triggers do
  describe '.record' do
    let(:jobs_counter) { instance_double(Prometheus::Client::Counter, increment: nil) }
    let(:gitaly_seconds_counter) { instance_double(Prometheus::Client::Counter, increment: nil) }
    let(:gitaly_calls_counter) { instance_double(Prometheus::Client::Counter, increment: nil) }

    before do
      allow(Gitlab::Metrics).to receive(:counter)
        .with(:gitlab_dap_factory_configuration_jobs_total, anything).and_return(jobs_counter)
      allow(Gitlab::Metrics).to receive(:counter)
        .with(:gitlab_dap_factory_configuration_gitaly_seconds_total, anything).and_return(gitaly_seconds_counter)
      allow(Gitlab::Metrics).to receive(:counter)
        .with(:gitlab_dap_factory_configuration_gitaly_calls_total, anything).and_return(gitaly_calls_counter)

      allow(Gitlab::GitalyClient).to receive_messages(query_time: 0.25, get_request_count: 2)
    end

    it 'counts the job and the Gitaly time and calls it spent, by worker and outcome' do
      described_class.record(worker: Ai::DapFactory::SyncWorker, outcome: :applied, path: :publish)

      labels = { worker: 'Ai::DapFactory::SyncWorker', outcome: 'applied', path: 'publish' }

      expect(jobs_counter).to have_received(:increment).with(labels)
      expect(gitaly_seconds_counter).to have_received(:increment).with(labels, 0.25)
      expect(gitaly_calls_counter).to have_received(:increment).with(labels, 2)
    end

    it 'records no path when none is given' do
      described_class.record(worker: Ai::DapFactory::ValidateMergeRequestWorker, outcome: :not_open)

      labels = { worker: 'Ai::DapFactory::ValidateMergeRequestWorker', outcome: 'not_open', path: 'none' }

      expect(jobs_counter).to have_received(:increment).with(labels)
      expect(gitaly_seconds_counter).to have_received(:increment).with(labels, 0.25)
      expect(gitaly_calls_counter).to have_received(:increment).with(labels, 2)
    end
  end
end

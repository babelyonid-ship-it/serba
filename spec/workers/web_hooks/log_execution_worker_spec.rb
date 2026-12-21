# frozen_string_literal: true

require 'spec_helper'

RSpec.describe WebHooks::LogExecutionWorker, feature_category: :webhooks do
  it_behaves_like 'worker with data consistency', described_class, data_consistency: :delayed

  describe '#perform' do
    let_it_be_with_reload(:project_hook) { create(:project_hook) }

    let(:log_data) do
      {
        'trigger' => 'push_hooks',
        'url' => 'https://example.com',
        'request_headers' => { 'Content-Type' => 'application/json' },
        'request_data' => {},
        'response_body' => '',
        'response_headers' => {},
        'response_status' => '200',
        'execution_duration' => 0.1,
        'internal_error_message' => nil
      }
    end

    subject(:worker) { described_class.new }

    context 'when the hook exists' do
      it 'logs the execution with the response category as a symbol' do
        expect_next_instance_of(
          WebHooks::LogExecutionService,
          hook: project_hook, log_data: log_data, response_category: :ok
        ) do |service|
          expect(service).to receive(:execute)
        end

        worker.perform(project_hook.id, log_data, 'ok', 'parent-jid')
      end

      it_behaves_like 'an idempotent worker' do
        let(:job_args) { [project_hook.id, log_data, 'ok', 'parent-jid'] }
      end
    end

    context 'when the hook no longer exists' do
      it 'does not log the execution' do
        expect(WebHooks::LogExecutionService).not_to receive(:new)

        worker.perform(non_existing_record_id, log_data, 'ok', 'parent-jid')
      end
    end

    context 'with empty log data while delivery logging is on' do
      before do
        project_hook.update!(recent_failures: 2)
      end

      it 'updates the failure state without writing a log record' do
        expect { worker.perform(project_hook.id, {}, 'ok', 'jid') }
          .to not_change { WebHookLog.count }
          .and change { project_hook.reload.recent_failures }.from(2).to(0)
      end
    end
  end
end

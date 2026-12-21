# frozen_string_literal: true

require 'spec_helper'

RSpec.describe WebHookService, feature_category: :webhooks do
  let_it_be(:project) { create(:project) }
  let_it_be_with_reload(:project_hook) { create(:project_hook, project: project) }

  let(:service_instance) { described_class.new(project_hook, {}, :push_hooks) }

  describe '#async_execute' do
    context 'when hook has custom context attributes', :request_store do
      it 'includes the subscription plan in the worker context' do
        expect(WebHookWorker).to receive(:perform_async) do
          expect(Gitlab::ApplicationContext.current).to include(
            'meta.subscription_plan' => 'default'
          )
        end

        service_instance.async_execute
      end
    end
  end

  describe '#execute' do
    context 'with a group hook that does not log successful deliveries' do
      let_it_be(:group) { create(:group) }
      let_it_be(:group_hook) { create(:group_hook, group: group, log_successful_deliveries: false) }

      let(:service_instance) { described_class.new(group_hook, {}, :push_hooks) }

      before do
        stub_full_request(group_hook.url, method: :post).to_return(status: 200, body: 'Success')
      end

      it 'queues LogExecutionWorker without the payload' do
        expect(WebHooks::LogExecutionWorker).to receive(:perform_async)
          .with(group_hook.id, {}, 'ok', a_string_matching(/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/))

        service_instance.execute
      end
    end
  end
end

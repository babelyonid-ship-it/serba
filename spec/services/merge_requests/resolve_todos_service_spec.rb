# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequests::ResolveTodosService, feature_category: :code_review_workflow do
  let_it_be(:merge_request) { create(:merge_request, :skip_diff_creation) }
  let_it_be(:user) { create(:user) }

  let(:service) { described_class.new(merge_request, user) }

  describe '#async_execute' do
    def async_execute
      service.async_execute
    end

    it 'performs MergeRequests::ResolveTodosWorker asynchronously' do
      expect(MergeRequests::ResolveTodosWorker)
        .to receive(:perform_async)
        .with(
          merge_request.id,
          user.id
        )

      async_execute
    end

    context 'with a composite identity', :request_store do
      let_it_be(:service_account) { create(:user, :service_account, composite_identity_enforced: true) }

      before do
        ::Gitlab::Auth::Identity.link_from_scoped_user(service_account, user, context: :authentication)
      end

      it 'enqueues the worker with the service account id when the feature flag is enabled' do
        expect(MergeRequests::ResolveTodosWorker).to receive(:perform_async).with(merge_request.id, service_account.id)

        async_execute
      end

      it 'enqueues the worker with the human id when the feature flag is disabled' do
        stub_feature_flags(todo_resolve_composite_identity_actor: false)

        expect(MergeRequests::ResolveTodosWorker).to receive(:perform_async).with(merge_request.id, user.id)

        async_execute
      end
    end
  end

  describe '#execute' do
    it 'marks pending todo as done' do
      pending_todo = create(:todo, :pending, user: user, project: merge_request.project, target: merge_request)

      service.execute

      expect(pending_todo.reload).to be_done
    end
  end
end

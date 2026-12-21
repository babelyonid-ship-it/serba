# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequests::ResolveTodosWorker, feature_category: :code_review_workflow do
  include AfterNextHelpers

  let_it_be(:merge_request) { create(:merge_request, :skip_diff_creation) }
  let_it_be(:user) { create(:user) }

  let(:worker) { described_class.new }

  it_behaves_like 'an idempotent worker' do
    let(:job_args) { [merge_request.id, user.id] }
  end

  describe '#data_consistency' do
    it 'has data_consistency sticky' do
      expect(described_class.get_data_consistency_per_database.values).to be_present.and all(eq(:sticky))
    end
  end

  describe '#perform' do
    it 'calls MergeRequests::ResolveTodosService#execute' do
      expect_next(::MergeRequests::ResolveTodosService, merge_request, user)
        .to receive(:execute)

      worker.perform(merge_request.id, user.id)
    end

    context 'with a composite identity' do
      let_it_be(:service_account) { create(:user, :service_account, composite_identity_enforced: true) }
      let_it_be(:project) { merge_request.project }
      let_it_be(:human_todo) do
        create(:todo, :pending, user: user, target: merge_request, project: project, author: user)
      end

      let_it_be(:service_account_todo) do
        create(:todo, :pending, user: service_account, target: merge_request, project: project, author: user)
      end

      before do
        ::Gitlab::Auth::Identity.link_from_scoped_user(service_account, user, context: :authentication)
      end

      it 'resolves only the service account todos', :request_store, :aggregate_failures do
        worker.perform(merge_request.id, user.id)

        expect(human_todo.reload).to be_pending
        expect(service_account_todo.reload).to be_done
      end

      it 'resolves the scoped user todos when the feature flag is disabled', :request_store, :aggregate_failures do
        stub_feature_flags(todo_resolve_composite_identity_actor: false)

        worker.perform(merge_request.id, user.id)

        expect(human_todo.reload).to be_done
        expect(service_account_todo.reload).to be_pending
      end
    end

    context 'with a non-existing merge request' do
      it 'does nothing' do
        expect(::MergeRequests::ResolveTodosService).not_to receive(:new)

        worker.perform(non_existing_record_id, user.id)
      end
    end

    context 'with a non-existing user' do
      it 'does nothing' do
        expect(::MergeRequests::ResolveTodosService).not_to receive(:new)

        worker.perform(merge_request.id, non_existing_record_id)
      end
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequests::DeleteExternalDiffFilesWorker, :geo, feature_category: :code_review_workflow do
  let_it_be(:merge_request) { create(:merge_request, :skip_diff_creation) }

  let!(:regular_diff) { create(:merge_request_diff, :external, merge_request: merge_request) }
  let!(:merge_head_diff) { create(:merge_request_diff, :external, :merge_head, merge_request: merge_request) }

  let(:rows) { MergeRequestDiff.pluck_external_diff_attributes([merge_request.id]) }

  describe '.enqueue' do
    subject(:enqueue) { described_class.enqueue(rows) }

    context 'on a primary when secondary nodes exist' do
      before do
        allow(::Geo::EventStore).to receive(:can_create_event?).and_return(true)
      end

      it 'publishes, per batch, the Geo delete events a destroy of the diffs would publish' do
        stub_const("#{described_class}::BATCH_SIZE", 1)

        [regular_diff, merge_head_diff].each do |diff|
          expect(::Geo::MergeRequestDiffReplicator).to receive(:bulk_create_delete_events_async)
            .with([diff.reload.replicator.deleted_params])
        end

        rows
        MergeRequestDiff.where(merge_request_id: merge_request.id).delete_all
        enqueue
      end

      it 'enqueues the file removal' do
        allow(::Geo::MergeRequestDiffReplicator).to receive(:bulk_create_delete_events_async)

        expect(described_class).to receive(:bulk_perform_async).with([[rows]])

        enqueue
      end
    end

    context 'when Geo events cannot be created' do
      before do
        allow(::Geo::EventStore).to receive(:can_create_event?).and_return(false)
      end

      it 'publishes no Geo events' do
        expect(::Geo::MergeRequestDiffReplicator).not_to receive(:bulk_create_delete_events_async)

        enqueue
      end
    end
  end
end

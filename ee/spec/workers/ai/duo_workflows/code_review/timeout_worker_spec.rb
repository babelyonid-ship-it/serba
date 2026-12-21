# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DuoWorkflows::CodeReview::TimeoutWorker, feature_category: :dap_code_review do
  using RSpec::Parameterized::TableSyntax

  subject(:worker) { described_class.new }

  let_it_be(:duo_code_review_bot) { create(:user, :duo_code_review_bot) }
  let_it_be(:project) { create(:project) }
  let_it_be(:merge_request) { create(:merge_request, source_project: project, target_project: project) }

  it 'defers only on the Patroni apdex and WAL rate indicators' do
    expect(described_class.database_health_check_attrs).to include(
      indicators: [
        Gitlab::Database::HealthStatus::Indicators::PatroniApdex,
        Gitlab::Database::HealthStatus::Indicators::WalRate
      ]
    )
  end

  describe '#perform' do
    let(:update_service) { instance_double(MergeRequests::UpdateReviewerStateService) }
    let(:service_result) { ServiceResponse.success }

    before do
      allow(MergeRequests::UpdateReviewerStateService)
        .to receive(:new)
        .with(project: merge_request.project, current_user: duo_code_review_bot)
        .and_return(update_service)

      allow(update_service).to receive(:execute).and_return(service_result)
      allow(Gitlab::AppLogger).to receive(:info)
    end

    context 'when merge request does not exist' do
      it 'returns early when merge request is not found' do
        expect(update_service).not_to receive(:execute)

        worker.perform(non_existing_record_id)
      end
    end

    context 'when the reviewer has already submitted a review' do
      where(:state) { %w[reviewed approved requested_changes] }

      with_them do
        before do
          merge_request.merge_request_reviewers.create!(reviewer: duo_code_review_bot, state: state)
        end

        it 'returns early without updating state' do
          expect(update_service).not_to receive(:execute)

          worker.perform(merge_request.id)
        end

        it 'does not post an error comment' do
          expect(Notes::CreateService).not_to receive(:new)

          worker.perform(merge_request.id)
        end
      end
    end

    context 'when the bot is not a reviewer' do
      it 'does not treat the review as finished' do
        expect(update_service).to receive(:execute).with(merge_request, 'review_failed')

        worker.perform(merge_request.id)
      end
    end

    context 'when a review flow exists for the merge request' do
      let(:code_review_definition) { ::Ai::Catalog::FoundationalFlow.code_review_v1.foundational_flow_reference }
      let(:timeout) { ::Ai::DuoWorkflows::CodeReview::ReviewMergeRequestService::TIMEOUT_DURATION }

      before do
        merge_request.merge_request_reviewers.create!(reviewer: duo_code_review_bot, state: 'review_started')
      end

      context 'when the newest review flow is younger than the timeout' do
        before do
          create(
            :duo_workflows_workflow,
            project: project,
            merge_request: merge_request,
            workflow_definition: code_review_definition,
            created_at: 5.minutes.ago
          )
        end

        it 'leaves the review alone' do
          expect(update_service).not_to receive(:execute)
          expect(Notes::CreateService).not_to receive(:new)

          worker.perform(merge_request.id)
        end
      end

      context 'when the newest review flow is as old as the timeout' do
        before do
          create(
            :duo_workflows_workflow,
            project: project,
            merge_request: merge_request,
            workflow_definition: code_review_definition,
            created_at: timeout.ago
          )
        end

        it 'times the review out' do
          worker.perform(merge_request.id)

          expect(update_service).to have_received(:execute).with(merge_request, 'review_failed')
        end
      end

      context 'when a recent Duo conversation exists alongside a timed-out review' do
        before do
          create(
            :duo_workflows_workflow,
            project: project,
            merge_request: merge_request,
            workflow_definition: code_review_definition,
            created_at: timeout.ago
          )

          create(
            :duo_workflows_workflow,
            project: project,
            merge_request: merge_request,
            workflow_definition: code_review_definition,
            messaging_callback_context: { 'adapter' => 'gitlab_duo_note' },
            created_at: 1.minute.ago
          )
        end

        it 'times the review out' do
          worker.perform(merge_request.id)

          expect(update_service).to have_received(:execute).with(merge_request, 'review_failed')
        end
      end
    end

    context 'when reviewer is not in reviewed state' do
      before do
        merge_request.merge_request_reviewers.create!(reviewer: duo_code_review_bot, state: 'review_started')
      end

      it 'resets the review with the timeout error' do
        expect(Ai::DuoWorkflows::CodeReview::ResetReviewService)
          .to receive(:execute)
          .with(merge_request, error_message: ::Gitlab::Duo::CodeReview::Messages.timeout_error)
          .and_return(ServiceResponse.success)

        worker.perform(merge_request.id)
      end

      it 'does not log a reset when the service does not reset the review' do
        allow(Ai::DuoWorkflows::CodeReview::ResetReviewService)
          .to receive(:execute)
          .and_return(ServiceResponse.error(message: 'Review already submitted', reason: :review_already_submitted))

        worker.perform(merge_request.id)

        expect(Gitlab::AppLogger).not_to have_received(:info)
      end

      it 'logs timeout reset message' do
        expect(Gitlab::AppLogger).to receive(:info).with(
          message: "Duo Code Review Flow timed out and was reset",
          event: "duo_code_review_flow_timeout_reset",
          unit_primitive: 'review_merge_request',
          merge_request_id: merge_request.id,
          Labkit::Fields::GL_PROJECT_ID => project.id,
          Labkit::Fields::GL_ORGANIZATION_ID => project.organization_id
        )

        worker.perform(merge_request.id)
      end

      it 'sets Current.organization to the project organization while resetting the review' do
        expect(Ai::DuoWorkflows::CodeReview::ResetReviewService).to receive(:execute) do
          expect(Current.organization).to eq(project.organization)

          ServiceResponse.success
        end

        worker.perform(merge_request.id)
      end
    end

    context 'when an error occurs' do
      before do
        merge_request.merge_request_reviewers.create!(reviewer: duo_code_review_bot, state: 'review_started')
        allow(update_service).to receive(:execute).and_raise(StandardError.new('Something went wrong'))
      end

      it 'tracks the exception' do
        expect(Gitlab::ErrorTracking).to receive(:track_exception).with(
          instance_of(StandardError),
          merge_request_id: merge_request.id,
          Labkit::Fields::GL_ORGANIZATION_ID => project.organization_id
        )

        worker.perform(merge_request.id)
      end

      it 'does not raise the error' do
        expect { worker.perform(merge_request.id) }.not_to raise_error
      end

      context 'when loading the merge request raises an error' do
        before do
          allow(MergeRequest).to receive(:find_by_id).and_raise(StandardError.new('DB error'))
        end

        it 'tracks the exception with a nil organization id' do
          expect(Gitlab::ErrorTracking).to receive(:track_exception).with(
            instance_of(StandardError),
            merge_request_id: merge_request.id,
            Labkit::Fields::GL_ORGANIZATION_ID => nil
          )

          worker.perform(merge_request.id)
        end
      end
    end
  end
end

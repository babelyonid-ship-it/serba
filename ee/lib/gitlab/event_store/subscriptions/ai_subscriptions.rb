# frozen_string_literal: true

module Gitlab
  module EventStore
    module Subscriptions
      class AiSubscriptions < BaseSubscriptions
        def register
          register_active_context_events
          register_workloads_events
          register_workflows_events
          register_merge_requests_events
          register_work_items_events
        end

        private

        def register_active_context_events
          store.subscribe ::Ai::ActiveContext::Code::CreateEnabledNamespaceEventWorker,
            to: ::Ai::ActiveContext::Code::CreateEnabledNamespaceEvent

          store.subscribe ::Ai::ActiveContext::Code::MarkRepositoryAsReadyEventWorker,
            to: ::Ai::ActiveContext::Code::MarkRepositoryAsReadyEvent

          store.subscribe ::Ai::ActiveContext::Code::MarkRepositoryAsPendingDeletionEventWorker,
            to: ::Ai::ActiveContext::Code::MarkRepositoryAsPendingDeletionEvent

          store.subscribe ::Ai::ActiveContext::Code::ProcessPendingEnabledNamespaceEventWorker,
            to: ::Ai::ActiveContext::Code::ProcessPendingEnabledNamespaceEvent

          store.subscribe ::Ai::ActiveContext::Code::ProcessInvalidEnabledNamespaceEventWorker,
            to: ::Ai::ActiveContext::Code::ProcessInvalidEnabledNamespaceEvent
        end

        def register_workloads_events
          store.subscribe ::Ai::DuoWorkflows::UpdateWorkflowStatusEventWorker,
            to: ::Ci::Workloads::WorkloadFinishedEvent

          store.subscribe ::Ai::Messaging::CallbackWorker,
            to: ::Ci::Workloads::WorkloadFinishedEvent
        end

        def register_workflows_events
          store.subscribe ::Ai::FlowTriggers::ApplyOnFinishSettingsWorker,
            to: [::Ai::DuoWorkflows::WorkflowFinishedCloudEvent, ::Ai::DuoWorkflows::WorkflowTurnEndedEvent],
            if: ->(event) { ::Ai::FlowTriggers::ApplyOnFinishSettingsWorker.dispatch?(event) }

          store.subscribe ::Ai::FlowTriggers::FixLoop::FixRunEndedWorker,
            to: [
              ::Ai::DuoWorkflows::WorkflowFinishedCloudEvent,
              ::Ai::DuoWorkflows::WorkflowFailedEvent,
              ::Ai::DuoWorkflows::WorkflowStoppedEvent,
              ::Ai::DuoWorkflows::WorkflowTurnEndedEvent
            ],
            if: ->(event) { ::Ai::FlowTriggers::FixLoop::FixRunEndedWorker.dispatch?(event) }

          store.subscribe ::Ai::Messaging::CallbackWorker,
            to: ::Ai::DuoWorkflows::WorkflowStartedEvent

          store.subscribe ::Ai::Messaging::CallbackWorker,
            to: ::Ai::DuoWorkflows::WorkflowFinishedEvent

          store.subscribe ::Ai::Messaging::CallbackWorker,
            to: ::Ai::DuoWorkflows::WorkflowTurnEndedEvent

          store.subscribe ::Ai::Messaging::CallbackWorker,
            to: ::Ai::DuoWorkflows::WorkflowApprovalRequiredEvent

          store.subscribe ::Ai::Messaging::CallbackWorker,
            to: ::Ai::DuoWorkflows::WorkflowInputRequiredEvent

          store.subscribe ::Ai::Messaging::CallbackWorker,
            to: ::Ai::DuoWorkflows::WorkflowFailedEvent,
            if: ->(event) { event.event_data[:adapter].present? }

          store.subscribe ::Ai::Messaging::CallbackWorker,
            to: ::Ai::DuoWorkflows::WorkflowStoppedEvent,
            if: ->(event) { event.event_data[:adapter].present? }

          [
            ::Ai::DuoWorkflows::WorkflowFinishedCloudEvent,
            ::Ai::DuoWorkflows::WorkflowFailedEvent,
            ::Ai::DuoWorkflows::WorkflowStoppedEvent
          ].each do |event_class|
            store.subscribe ::Ai::DuoWorkflows::SessionLifecycleWorker,
              to: event_class,
              if: ->(event) {
                ::Ai::Catalog::FoundationalFlow.session_hook?(event.event_data[:workflow_definition], event_class)
              }
          end
        end

        def register_merge_requests_events
          store.subscribe ::Ai::Catalog::Flows::ExecuteMergeRequestCreatedWorkflowTriggersWorker,
            to: ::MergeRequests::AfterCreateCloudEvent,
            if: ->(event) {
              ::Ai::FlowTrigger.registered_for?(event.event_data[:project_id], :merge_request)
            }

          store.subscribe ::Ai::DapFactory::MergeRequestCreatedWorker,
            to: ::MergeRequests::AfterCreateCloudEvent,
            if: ->(event) { ::Ai::DapFactory::MergeRequestCreatedWorker.dispatch?(event) }

          store.subscribe ::Ai::Catalog::Flows::ExecuteMergeRequestReadyWorkflowTriggersWorker,
            to: ::MergeRequests::ReadyEvent,
            if: ->(event) {
              ::Ai::FlowTrigger.registered_for?(event.event_data[:project_id], :merge_request_ready)
            }

          store.subscribe ::Ai::Catalog::Flows::ExecuteCodeConflictAiWorkflowTriggersWorker,
            to: ::MergeRequests::CodeConflictEvent,
            if: ->(event) {
              ::Ai::FlowTrigger.registered_for?(event.event_data[:project_id], :merge_request_code_conflict)
            }

          store.subscribe ::Ai::Catalog::Flows::ExecuteMergeRequestApprovedWorkflowTriggersWorker,
            to: ::MergeRequests::ApprovedCloudEvent,
            if: ->(event) {
              ::Ai::FlowTrigger.registered_for?(event.event_data[:project_id], :merge_request)
            }

          store.subscribe ::Ai::FlowTriggers::FixLoop::ReviewerApprovedWorker,
            to: ::MergeRequests::ApprovedCloudEvent,
            if: ->(event) { ::Ai::FlowTriggers::FixLoop::ReviewerApprovedWorker.dispatch?(event) }

          store.subscribe ::Ai::Catalog::Flows::ExecuteMergeRequestMergedWorkflowTriggersWorker,
            to: ::MergeRequests::MergedCloudEvent,
            if: ->(event) {
              ::Ai::FlowTrigger.registered_for?(event.event_data[:project_id], :merge_request)
            }

          store.subscribe ::Ai::Catalog::Flows::ExecuteMergeRequestRequestedChangesWorkflowTriggersWorker,
            to: ::MergeRequests::RequestedChangesCloudEvent,
            if: ->(event) {
              ::Ai::FlowTrigger.registered_for?(event.event_data[:project_id], :merge_request)
            }

          store.subscribe ::Ai::Catalog::Flows::ExecuteMergeRequestPushedWorkflowTriggersWorker,
            to: ::MergeRequests::PushedCloudEvent,
            if: ->(event) {
              ::Ai::FlowTrigger.registered_for?(event.event_data[:project_id], :merge_request)
            }
        end

        def register_work_items_events
          store.subscribe ::Ai::Catalog::Flows::ExecuteWorkItemCreatedWorkflowTriggersWorker,
            to: ::WorkItems::CreatedEvent,
            if: ->(event) {
              ::Ai::FlowTrigger.registered_for?(event.event_data[:project_id], :work_item)
            }

          store.subscribe ::Ai::Catalog::Flows::ExecuteWorkItemStatusChangedWorkflowTriggersWorker,
            to: ::WorkItems::StatusChangedEvent,
            if: ->(event) {
              ::Ai::FlowTrigger.registered_for?(event.event_data[:project_id], :work_item)
            }
        end
      end
    end
  end
end

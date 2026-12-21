# frozen_string_literal: true

module Ai
  module DuoWorkflows
    # Gives the mailbox messages still queued after a session's CI job failed one more run.
    #
    # @note A message still queued after its job failed never reached its turn, so one more run delivers it. If that
    #   run's job fails too, the message waits for the next message's turn, so a broken job can't loop. Counted from
    #   the newest message, so each new message gets its one run.
    class RetryQueuedMessagesService
      include ::Gitlab::Loggable

      # The job of the turn the newest message started, and no other.
      MAX_WORKLOADS_SINCE_NEWEST_MESSAGE = 1
      NOT_STARTED_MESSAGE = 'No turn started for the queued messages'

      def initialize(workflow)
        @workflow = workflow
      end

      # @note `duo_workflow_mailbox_messages` turns these runs off. It is the rollout flag of the mailbox
      #   (https://gitlab.com/gitlab-org/gitlab/-/work_items/643729), and the messages stay queued for the next reply. A
      #   success means a turn started.
      def execute
        return not_started(:flag_off) unless ::Feature.enabled?(:duo_workflow_mailbox_messages, workflow.project)
        return not_started(:not_due) unless due?
        return log_refused(not_started(:not_allowed)) unless allowed?

        result = ExecuteRunService.new(workflow, event: { type: :pending }).execute
        result.error? ? log_refused(result) : result
      end

      private

      attr_reader :workflow

      def due?
        newest_at = Event.newest_queued_mailbox_message_created_at(workflow: workflow)
        return false unless newest_at

        # Counts the session's CI jobs since the newest message. Once each run is recorded
        # (https://gitlab.com/gitlab-org/gitlab/-/work_items/629005#note_4190003600), the count can go.
        # One past the limit is enough to know, however many jobs the session has.
        WorkflowsWorkload.count_workloads_since(workflow, newest_at, limit: MAX_WORKLOADS_SINCE_NEWEST_MESSAGE + 1) <=
          MAX_WORKLOADS_SINCE_NEWEST_MESSAGE
      end

      # @note The run starts with nobody making a request, so it asks what a reply on the catalog path asks. The
      #   consumer policy also refuses a flow that the catalog settings block now, and those can change while a job
      #   waits for a runner. A copy of the REST resume's checks until both share one:
      #   https://gitlab.com/gitlab-org/gitlab/-/work_items/646324
      def allowed?
        user = workflow.user
        return false unless Ability.allowed?(user, :send_duo_workflow_message, workflow)

        consumer = catalog_consumer
        return false unless consumer

        Ability.allowed?(user, :execute_ai_catalog_item, consumer.authorization_subject(project: workflow.project))
      end

      def catalog_consumer
        item = workflow.ai_catalog_item_version&.item
        return unless item && workflow.project

        ::Ai::Catalog::ItemConsumersFinder.new(workflow.user, params: {
          project_id: workflow.project.id,
          item_id: item.id
        }).execute.first
      end

      def not_started(reason)
        ServiceResponse.error(message: NOT_STARTED_MESSAGE, reason: reason)
      end

      # @note The messages stay queued until the next reply, so this says why they did.
      def log_refused(result)
        Gitlab::AppLogger.info(
          build_structured_payload_labkit(
            message: 'duo_workflow_queued_message_run_refused',
            ::Labkit::Fields::DUO_WORKFLOW_ID => workflow.id,
            ::Labkit::Fields::GL_ORGANIZATION_ID => workflow.organization_id,
            reason: result.reason
          )
        )

        result
      end
    end
  end
end

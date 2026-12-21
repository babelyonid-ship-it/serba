# frozen_string_literal: true

module EE
  module EventCreateService
    include ::Ai::DuoWorkflows::Concerns::LinkArtifact
    include ::Gitlab::Utils::StrongMemoize
    extend ::Gitlab::Utils::Override

    def open_epic(epic, current_user)
      create_record_event(epic, current_user, :created)
    end

    def close_epic(epic, current_user)
      create_record_event(epic, current_user, :closed)
    end

    def reopen_epic(epic, current_user)
      create_record_event(epic, current_user, :reopened)
    end

    private

    override :create_record_event
    def create_record_event(record, current_user, status, fingerprint = nil)
      super.tap do |event|
        # Events whose actor isn't the session's service account, such as notes stored under the human,
        # use the record's own link.
        workflow = request_session(current_user) || session_that_created(record, status)

        link_artifact(workflow, event, link_type: :created)
      end
    end

    override :event_author
    def event_author(record, current_user, status)
      actor = super
      return actor unless actor.service_account?

      workflow = request_session(current_user)
      return workflow.output_author(actor) if workflow

      workflow = session_that_created(record, status)
      return actor unless workflow&.service_account_id == actor.id

      # Follow the stored author so the event never disagrees with the record it describes.
      record.author == workflow.user ? record.author : actor
    end

    def request_session(current_user)
      strong_memoize_with(:request_session, current_user) do
        ::Ai::FlowTriggers::CallerContext.request_session_for(current_user)
      end
    end

    def session_that_created(record, status)
      strong_memoize_with(:session_that_created, record, status) do
        case record
        when ::Note
          record.agent_session
        when ::Issue, ::MergeRequest
          ::Ai::DuoWorkflows::AgentPresence.created_session(record) if status == :created
        end
      end
    end
  end
end

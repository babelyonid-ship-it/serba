# frozen_string_literal: true

module EE
  module Notes
    module CreateService
      include ::Ai::DuoWorkflows::Concerns::LinkArtifact
      include ::Gitlab::Utils::StrongMemoize
      extend ::Gitlab::Utils::Override

      # Server-side callers can pass the flow that posts the note as params[:workflow]. Unlike the
      # client-supplied workflow header, it is not authorized against the current user.
      override :execute
      def execute(...)
        caller_duo_workflow
        session_author
        skip_new_note_worker

        super
      end

      private

      # NewNoteWorker resolves a flow-to-flow mention through this link. AfterCommitQueue runs callbacks
      # last in, first out, so registering after super writes the link before the worker is queued.
      # A service account that skips the worker queues it itself once the note's session link exists.
      override :after_commit
      def after_commit(note)
        super unless skip_new_note_worker && current_user.service_account?

        workflow = posting_workflow
        return unless workflow

        link = -> { link_artifact(workflow, note, link_type: :created) }
        note.run_after_commit { link.call }
      end

      # @note A flow the note mentions signs the IP for its server-side turns, so group IP restrictions check
      #   the author's IP: https://gitlab.com/gitlab-org/gitlab/-/work_items/644386. It is carried only when this
      #   request is the author's own. A note posted by a flow, as a composite identity, or by an integration on
      #   the author's behalf carries none.
      override :new_note_worker_params
      def new_note_worker_params(note)
        client_ip = ::Gitlab::IpAddressState.current
        return super unless client_ip.present? && forward_client_ip?(note)

        super.merge('client_ip' => client_ip)
      end

      def forward_client_ip?(note)
        return false if params[:on_behalf_of_user]
        return false unless note.author == current_user && current_user.human?
        return false if posting_workflow

        ::Feature.enabled?(:duo_workflow_execute_forward_client_ip, current_user)
      end

      override :build_note
      def build_note(executing_user)
        note = super

        assign_agent_session_author(note)

        note
      end

      override :when_saved
      def when_saved(note, **)
        super

        workflow = creating_duo_workflow
        return unless workflow

        create_duo_question_decision(note, workflow)
      end

      # Taken out of params before Notes::BuildService passes them to Note.new
      def caller_duo_workflow
        params.delete(:workflow)
      end
      strong_memoize_attr :caller_duo_workflow

      def creating_duo_workflow
        ::Ai::FlowTriggers::CallerContext.request_session_for(current_user)
      end
      strong_memoize_attr :creating_duo_workflow

      def posting_workflow
        caller_duo_workflow || creating_duo_workflow
      end

      def assign_agent_session_author(note)
        return unless note.errors.empty?

        workflow = posting_workflow
        if workflow
          note.author = workflow.output_author(note.author)
        elsif session_author && current_user.service_account?
          note.author = session_author
        end
      end

      def session_author
        params.delete(:session_author)
      end
      strong_memoize_attr :session_author

      def skip_new_note_worker
        params.delete(:skip_new_note_worker)
      end
      strong_memoize_attr :skip_new_note_worker

      def create_duo_question_decision(note, workflow)
        ::WorkItems::Decisions::CreateFromDuoQuestionService.new(
          note: note,
          workflow: workflow,
          current_user: current_user
        ).execute
      rescue StandardError => e
        ::Gitlab::ErrorTracking.track_exception(e, workflow_id: workflow.id, note_id: note.id)
      end

      override :track_event
      def track_event(note, user)
        track_note_creation_usage_for_epics(user, note) if note.for_epic?

        super
      end

      def track_note_creation_usage_for_epics(user, note)
        ::Gitlab::UsageDataCounters::EpicActivityUniqueCounter.track_epic_note_created_action(
          author: user,
          namespace: note.noteable.group
        )
      end
    end
  end
end

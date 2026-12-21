# frozen_string_literal: true

module EE
  module SystemNotes # rubocop:disable Gitlab/BoundedContexts -- SystemNotes module already exists and holds the other services
    module BaseService
      extend ::Gitlab::Utils::Override
      include ::Gitlab::Utils::StrongMemoize
      include ::Ai::DuoWorkflows::Concerns::LinkArtifact

      protected

      override :create_note
      def create_note(note_summary, **)
        workflow = request_session_workflow
        note_summary.note[:author] = workflow.output_author(note_summary.note[:author]) if workflow

        super.tap do |note|
          link_request_session(note, workflow) if workflow && note.persisted?
        end
      end

      def agent_session_note?
        false
      end

      private

      def link_request_session(note, workflow)
        # Most system notes are created outside a transaction, where a plain run_after_commit block
        # never runs. The lambda keeps `self` as the service inside the note's instance_eval.
        link = -> { link_artifact(workflow, note, link_type: :session_event) }
        note.run_after_commit_or_now { link.call }
      end

      def request_session_workflow
        return if agent_session_note?

        workflow = ::Ai::FlowTriggers::CallerContext.request_session_for(author)
        return unless workflow
        return unless ::Ai::DuoWorkflows::AgentPresence.session_user_as_author?(workflow.resource_parent.root_ancestor)

        workflow
      end
      strong_memoize_attr :request_session_workflow
    end
  end
end

# frozen_string_literal: true

module Ai
  module Catalog
    class FoundationalFlow
      module BlSecurity
        # Runs when a business logic scan session is dropped, for example by
        # Ai::DuoWorkflows::CleanStuckWorkflowsService. Ends the scan's CI job and tells the merge
        # request author, so a dropped scan does not pass for a clean one.
        class SessionFailedHook
          NoteNotSavedError = Class.new(StandardError)

          def self.call(workflow:)
            new(workflow).call
          end

          def initialize(workflow)
            @workflow = workflow
          end

          def call
            project = workflow.project
            return unless project && ::Feature.enabled?(:bl_security_session_failed_hook, project.root_ancestor)

            return unless workflow.failed?

            lease = ::Gitlab::ExclusiveLease.new(lease_key, timeout: 1.day.to_i)
            lease_uuid = lease.try_obtain
            return unless lease_uuid

            begin
              drop_running_build
              post_note
            rescue StandardError
              # Release the lease so the worker retry can post the note.
              release_lease(lease_uuid)
              raise
            end
          end

          private

          attr_reader :workflow

          def lease_key
            "bl_security_flow:session_failed:#{workflow.id}"
          end

          def release_lease(lease_uuid)
            ::Gitlab::ExclusiveLease.cancel(lease_key, lease_uuid)
          end

          def workload
            workflow.last_workload
          end

          def drop_running_build
            build = workload&.last_build
            return unless build

            ::Gitlab::OptimisticLocking.retry_lock(build, 3, name: 'bl_security_session_failed_hook_drop_build') do |b|
              b.drop!(:no_updates_running) unless b.complete?
            end
          end

          def merge_request_for_goal
            ::Ai::Catalog::FoundationalFlow::BlSecurity::Definition.merge_request_for_goal(
              project: workflow.project, goal: workflow.goal
            )
          end

          def note_text
            s_('FoundationalFlow|The business logic scan did not complete. ' \
              'Run a new pipeline to scan this merge request again.')
          end

          def with_note_context(&block)
            # The session id in the context would link the note to the dropped session.
            wrapped = -> { ::Gitlab::ApplicationContext.with_context(duo_workflow_id: nil, &block) }

            if workflow.service_account && workflow.user
              ::Gitlab::Auth::Identity.link_temporarily(
                workflow.service_account, workflow.user, context: :authentication, &wrapped
              )
            else
              wrapped.call
            end
          end

          def can_post?(author, merge_request)
            # Notes::BuildService drops `internal` without an error when the author may not set it.
            note = ::Note.new(noteable: merge_request, project: workflow.project, author: author)
            ::Ability.allowed?(author, :create_note, merge_request) &&
              ::Ability.allowed?(author, :mark_note_as_internal, note)
          end

          def post_note
            # A pipeline-triggered scan has no workflow.merge_request; the goal is the only link.
            merge_request = workflow.merge_request || merge_request_for_goal
            author = workflow.service_account || workflow.user
            return unless merge_request&.open? && author

            with_note_context do
              next unless can_post?(author, merge_request)

              # rubocop:disable CodeReuse/ServiceClass -- a flow hook has no service layer of its own, so it calls the service directly
              note = ::Notes::CreateService.new(
                workflow.project, author, noteable: merge_request, note: note_text, internal: true
              ).execute
              # rubocop:enable CodeReuse/ServiceClass

              next if note.persisted?

              # Raising lets the worker retry; call releases the lease first.
              raise NoteNotSavedError,
                "workflow #{workflow.id}, merge request #{merge_request.id}: " \
                  "#{note.errors.full_messages.to_sentence}"
            end
          end
        end
      end
    end
  end
end

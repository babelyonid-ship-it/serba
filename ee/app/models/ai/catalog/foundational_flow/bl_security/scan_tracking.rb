# frozen_string_literal: true

module Ai
  module Catalog
    class FoundationalFlow
      module BlSecurity
        # Counts each new business logic scan with its effort level. A restart repeats a scan already
        # counted, and a resume never creates a session, so neither fires the event.
        module ScanTracking
          EVENT_NAME = 'create_business_logic_security_scan'

          module_function

          def call(workflow:, restarted:)
            return if restarted

            project = workflow.project
            return unless project

            ::Gitlab::InternalEvents.track_event(
              EVENT_NAME,
              user: workflow.user,
              project: project,
              namespace: project.namespace,
              additional_properties: { label: Context.scan_effort_for(project) }
            )
          end
        end
      end
    end
  end
end

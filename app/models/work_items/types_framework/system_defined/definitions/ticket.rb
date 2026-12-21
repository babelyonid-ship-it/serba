# frozen_string_literal: true

module WorkItems
  module TypesFramework
    module SystemDefined
      module Definitions
        module Ticket
          class << self
            def widgets
              %w[
                agent_plan
                ai_session
                assignees
                award_emoji
                crm_contacts
                current_user_todos
                custom_fields
                decision_log
                description
                designs
                development
                email_participants
                error_tracking
                health_status
                hierarchy
                iteration
                labels
                linked_items
                linked_resources
                milestone
                notes
                notifications
                participants
                requester
                start_and_due_date
                status
                time_tracking
                vulnerabilities
                weight
              ]
            end

            def widget_options
              {}
            end

            def configuration
              {
                id: 9,
                name: 'Ticket',
                base_type: 'ticket',
                icon_name: "work-item-ticket"
              }
            end

            def allowed_child_types
              [{ type: :task, maximum_depth: 1 }]
            end

            def licenses_for_parent
              { 'epic' => :epics }
            end

            def supports_move_action?
              true
            end

            def filterable_board_view?
              true
            end

            # @note Tickets must have requester email, and conversion source might not have it
            def can_be_conversion_target?
              false
            end

            def configurable?
              false
            end

            # @note Tickets can only be created by Service Desk email or /convert_to_ticket quick action
            def creatable?
              false
            end

            def service_desk?
              true
            end
          end
        end
      end
    end
  end
end

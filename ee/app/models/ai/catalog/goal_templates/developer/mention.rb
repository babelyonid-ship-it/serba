# frozen_string_literal: true

module Ai
  module Catalog
    module GoalTemplates
      class Developer
        class Mention
          # No wrapper tag or position words: it can reach the model before or after the message.
          CLIENT_CONTEXT_TEMPLATE = <<~CONTEXT.strip
            %{source_context}
            Requesting user: @%{triggered_by_username}

            The earlier messages of the conversation provide context for the message you are answering.
            Your final response is delivered automatically to this discussion. Include @%{triggered_by_username} in it to notify them. No tool call is needed to deliver your final response.

            Use the final response to answer questions and report investigation findings. A request made in this discussion does not by itself require posting a separate comment through a tool.

            Post a separate comment when the requester explicitly asks for one or when the requested work needs a discussion artifact separate from your answer. If you post a separate comment through a tool, use the final response to briefly confirm or summarize that work rather than repeat the comment.
            If you open a merge request as part of the requested work, assign it to @%{triggered_by_username} unless instructed otherwise.%{workplan_section}%{earlier_messages_section}
          CONTEXT

          # @note The goal is only the comment that mentioned Duo Developer, so the session page shows what the
          #   person wrote.
          def self.parts(resource:, user_input:, params:)
            earlier = params[:earlier_messages]
            # '' still gets the wrapper: RunService measures the template's overhead by rendering it.
            section = earlier.nil? ? '' : "\n\n<conversation>\n#{earlier}\n</conversation>"
            vars = vars(resource: resource, params: params).merge(earlier_messages_section: section)
            # Without the note, the conversation's newest message is the rendered triggering comment.
            goal = triggering_comment(resource, params) || params[:conversation]&.messages&.last || user_input

            { goal: goal, client_context: Developer.interpolate(CLIENT_CONTEXT_TEMPLATE, vars: vars) }
          end

          def self.vars(resource:, params:)
            resource_url = Gitlab::UrlBuilder.build(resource)
            triggered_by_username = params[:triggered_by_username].to_s
            note_id = params[:note_id]
            note_url = note_id ? "#{resource_url}#note_#{note_id}" : resource_url

            default_context = "#{Developer.resource_display_name(resource).capitalize}: #{note_url}"
            source_context = params[:source_context] || default_context

            {
              triggered_by_username: triggered_by_username,
              source_context: source_context,
              workplan_section: workplan_section(resource)
            }
          end

          # @note An inlined workplan leaves less room for the conversation, which
          #   RunService#resolve_goal shortens to fit.
          def self.workplan_section(resource)
            return '' unless resource.is_a?(::Issue)

            ImplementWorkItem.workplan_section(
              resource, Developer.resource_display_name(resource), only_to_implement: true
            )
          end

          # @note Escaped like the conversation it used to be part of. A caller that renders repeatedly passes
          #   the note as `triggering_note`, so it is read once.
          def self.triggering_comment(resource, params)
            note = params.fetch(:triggering_note) do
              resource.notes.find_by_id(params[:note_id]) if params[:note_id]
            end
            CGI.escapeHTML(note.note) if note&.note.present?
          end

          private_class_method :workplan_section, :triggering_comment
        end
      end
    end
  end
end

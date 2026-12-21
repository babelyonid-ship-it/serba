# frozen_string_literal: true

module Ai
  module Catalog
    module GoalTemplates
      # An @GitLabDuo mention in a comment thread. Who Duo is and how it answers live in the assistant's system
      # prompt; the client context says where it was mentioned and where the reply goes.
      class GitlabDuo < Base
        # No wrapper tag: the assistant's config wraps the client context itself.
        CLIENT_CONTEXT_TEMPLATE = <<~CONTEXT.strip
          %{source_context}
          Requesting user: @%{triggered_by_username}
          Thread visibility: %{thread_visibility}

          You were mentioned as @GitLabDuo in this comment thread, and the message you are answering is the comment that mentioned you. Your final response is posted as a reply in this thread.%{earlier_messages_section}
        CONTEXT

        def self.resolve(event_type:, resource:, user_input:, params: {})
          collapse(**parts(event_type: event_type, resource: resource, user_input: user_input, params: params))
        end

        # @note The goal is only the comment that mentioned Duo, so the session page shows what the person wrote.
        def self.parts(event_type:, resource:, user_input:, params: {}) # rubocop:disable Lint/UnusedMethodArgument -- shared goal template interface
          raise UnsupportedEventError, "Unsupported event type: #{event_type.inspect}" unless event_type == :mention

          client_context = interpolate(CLIENT_CONTEXT_TEMPLATE, vars: {
            source_context: params.fetch(:source_context),
            triggered_by_username: params.fetch(:triggered_by_username),
            thread_visibility: params.fetch(:thread_visibility),
            earlier_messages_section: earlier_messages_section(params[:earlier_messages])
          })

          { goal: user_input, client_context: client_context }
        end

        # @note '' still gets the wrapper: MentionService measures the template's overhead by rendering it.
        def self.earlier_messages_section(earlier)
          return '' if earlier.nil?

          "\n\nEarlier messages in the thread:\n<conversation>\n#{earlier}\n</conversation>"
        end
        private_class_method :earlier_messages_section
      end
    end
  end
end

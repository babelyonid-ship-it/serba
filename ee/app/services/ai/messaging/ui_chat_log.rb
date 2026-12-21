# frozen_string_literal: true

module Ai
  module Messaging
    # Reads the flow's own ui_chat_log format, so the adapters that render live
    # progress cannot drift from each other as that format evolves.
    module UiChatLog
      def latest_todos(messages)
        todo_info = messages.reverse_each.detect { |m| todo_write?(m) }&.dig('tool_info')

        todo_info&.dig('args', 'todos') || []
      end

      def latest_agent_content(messages)
        messages
          .reverse_each
          .detect { |m| m['message_type'] == 'agent' && m['content'].present? }
          &.dig('content')
      end

      # @note The model's own search and the fallback tool both log as web_search, with the
      #   query in args and the pages found in sources.
      def latest_web_searches(messages)
        current_turn(messages).filter_map { |m| m['tool_info'] if web_search?(m) }
      end

      def renders_progress?(message)
        (message['message_type'] == 'agent' && message['content'].present?) ||
          todo_write?(message) ||
          web_search?(message)
      end

      private

      # @note The log is cumulative across a session's turns.
      def current_turn(messages)
        last_user_message = messages.rindex { |m| m['message_type'] == 'user' }
        last_user_message ? messages.drop(last_user_message + 1) : messages
      end

      def todo_write?(message)
        tool_named?(message, 'todo_write')
      end

      def web_search?(message)
        tool_named?(message, 'web_search')
      end

      # tool_info is absent on plain agent messages and has been seen as a string.
      def tool_named?(message, name)
        message['tool_info'].is_a?(Hash) && message['tool_info']['name'] == name
      end
    end
  end
end

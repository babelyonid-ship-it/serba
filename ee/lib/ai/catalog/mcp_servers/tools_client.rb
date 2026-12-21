# frozen_string_literal: true

module Ai
  module Catalog
    module McpServers
      class ToolsClient
        Error = Class.new(StandardError)
        Session = Struct.new(:id, :protocol_version)

        PROTOCOL_VERSION = '2025-06-18'
        PROTOCOL_VERSION_FORMAT = /\A\d{4}-\d{2}-\d{2}\z/
        REQUEST_TIMEOUT = 10
        MAX_RESPONSE_BYTES = 1.megabyte
        MAX_PAGES = 10
        MAX_ERROR_MESSAGE_LENGTH = 200
        INITIALIZE_REQUEST_ID = 0

        def initialize(url:, headers: {})
          @url = url
          @headers = headers.transform_keys(&:to_s)
        end

        def list_tools
          session = initialize_session
          notify_initialized(session)
          fetch_tools(session)
        end

        private

        attr_reader :url, :headers

        def initialize_session
          response = post(jsonrpc_request(INITIALIZE_REQUEST_ID, 'initialize', initialize_params))
          result = result_from(response, INITIALIZE_REQUEST_ID)

          Session.new(response.headers['mcp-session-id'], negotiated_version(result))
        end

        def negotiated_version(result)
          version = result['protocolVersion']
          version.is_a?(String) && version.match?(PROTOCOL_VERSION_FORMAT) ? version : PROTOCOL_VERSION
        end

        def notify_initialized(session)
          post({ jsonrpc: '2.0', method: 'notifications/initialized' }, session)
        end

        def fetch_tools(session)
          tools = []
          cursor = nil

          (1..MAX_PAGES).each do |request_id|
            request = jsonrpc_request(request_id, 'tools/list', { cursor: cursor }.compact)
            result = result_from(post(request, session), request_id)

            tools.concat(tools_in(result))
            cursor = result['nextCursor']
            return tools if cursor.blank?
          end

          raise Error, "MCP server listed more than #{MAX_PAGES} pages of tools"
        end

        def tools_in(result)
          tools = result['tools']
          raise Error, 'MCP server sent a tools list that is not an array' unless tools.is_a?(Array)

          tools
        end

        def initialize_params
          {
            protocolVersion: PROTOCOL_VERSION,
            capabilities: {},
            clientInfo: { name: 'GitLab', version: Gitlab::VERSION }
          }
        end

        def jsonrpc_request(id, method, params)
          { jsonrpc: '2.0', id: id, method: method, params: params }
        end

        def post(body, session = nil)
          Gitlab::HTTP.post(
            url,
            body: Gitlab::Json.dump(body),
            headers: request_headers(session),
            timeout: REQUEST_TIMEOUT,
            max_bytes: MAX_RESPONSE_BYTES,
            follow_redirects: false
          )
        end

        def request_headers(session)
          headers.merge(
            'Content-Type' => 'application/json',
            'Accept' => 'application/json, text/event-stream',
            'MCP-Protocol-Version' => session&.protocol_version,
            'Mcp-Session-Id' => session&.id
          ).compact
        end

        def result_from(response, request_id)
          raise Error, "MCP server responded with HTTP #{response.code}" unless response.success?

          message = response_to(request_id, messages_in(response))
          raise Error, 'MCP server sent no response to the request' unless message
          raise Error, "MCP server returned an error: #{error_message(message)}" if message.key?('error')
          raise Error, 'MCP server sent a result that is not an object' unless message['result'].is_a?(Hash)

          message['result']
        end

        def response_to(request_id, messages)
          messages.find do |message|
            message.is_a?(Hash) && message['id'] == request_id && !message.key?('method')
          end
        end

        def error_message(message)
          error = message['error']
          text = error.is_a?(Hash) ? error['message'] : error

          text.to_s.truncate(MAX_ERROR_MESSAGE_LENGTH)
        end

        def messages_in(response)
          body = response.body.to_s.dup.force_encoding(Encoding::UTF_8).scrub
          return [parse(body)] unless event_stream?(response)

          body.split(/\r?\n\r?\n/).map { |event| parse(event_data(event)) }
        end

        def event_data(event)
          event.lines.filter_map { |line| line.delete_prefix('data:').strip if line.start_with?('data:') }.join("\n")
        end

        def parse(data)
          return if data.blank?

          scrub_strings(Gitlab::Json::SafeParser.parse(data))
        rescue JSON::ParserError
          nil
        end

        def scrub_strings(value)
          case value
          when String then value.scrub
          when Array then value.map { |item| scrub_strings(item) }
          when Hash then value.to_h { |key, item| [scrub_strings(key), scrub_strings(item)] }
          else value
          end
        end

        def event_stream?(response)
          response.headers['content-type'].to_s.start_with?('text/event-stream')
        end
      end
    end
  end
end

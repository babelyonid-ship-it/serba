# frozen_string_literal: true

module API
  module Orbit
    module McpHandlers
      class Base
        OrbitQuery = ::Analytics::Orbit::CommandInterceptor::OrbitQuery

        attr_reader :access_token, :current_user, :params, :grpc_client, :mcp_request_id, :request_context, :request

        def initialize(
          params, access_token, current_user,
          grpc_client: nil, mcp_request_id: nil,
          request_context: ::Analytics::KnowledgeGraph::RequestContext.new,
          request: nil
        )
          @params = params
          @access_token = access_token
          @current_user = current_user
          @grpc_client = grpc_client || ::Analytics::KnowledgeGraph::GrpcClient.new(
            user: current_user,
            request_context: request_context
          )
          @mcp_request_id = mcp_request_id
          @request_context = request_context
          @request = request
        end

        def invoke
          raise NoMethodError
        end
      end
    end
  end
end

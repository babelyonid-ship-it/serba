# frozen_string_literal: true

module RuboCop
  module Cop
    module API
      # Checks that a route which calls `destroy_conditionally!` or `no_content!` anywhere
      # declares a `204` success response without a body, alone or in a success list.
      #
      # Both helpers answer `204 No Content`: `no_content!` halts the route, and the `204` status that
      # `destroy_conditionally!` sets stays even if the route presents an entity later. A desc block that
      # declares only an entity or another code makes the OpenAPI spec promise a response the route never sends.
      # A `destroy_conditionally!` block that sets another status does not count. A status set after the call,
      # such as `accepted!`, is not detected, so disable the cop with a reason there.
      #
      # @example
      #
      #   # bad
      #   desc 'Delete a thing' do
      #     success Entities::Thing
      #   end
      #   delete ':id' do
      #     destroy_conditionally!(thing)
      #   end
      #
      #   # good
      #   desc 'Delete a thing' do
      #     success code: 204, message: 'Thing was deleted'
      #   end
      #   delete ':id' do
      #     destroy_conditionally!(thing)
      #   end
      #
      #   # bad
      #   desc 'Get a thing' do
      #     success Entities::Thing
      #   end
      #   get ':id' do
      #     no_content! unless thing
      #     present thing, with: Entities::Thing
      #   end
      #
      #   # good
      #   desc 'Get a thing' do
      #     success [{ code: 200, model: Entities::Thing }, { code: 204, message: 'No thing' }]
      #   end
      #   get ':id' do
      #     no_content! unless thing
      #     present thing, with: Entities::Thing
      #   end
      class NoContentSuccessResponse < RuboCop::Cop::Base
        MSG = 'This route can answer `204 No Content` without a body. ' \
          "Declare `success code: 204, message: '...'`, in a success list if other branches answer otherwise. " \
          'https://docs.gitlab.com/development/api_styleguide/#defining-endpoint-success'

        HTTP_METHODS = %i[get post put patch delete].to_set.freeze

        # @!method no_content_calls(node)
        def_node_search :no_content_calls, '(send nil? {:destroy_conditionally! :no_content!} ...)'

        # @!method block_sets_other_status?(node)
        def_node_matcher :block_sets_other_status?,
          '(any_block (send nil? :destroy_conditionally! ...) _ `(send nil? :status ...))'

        # @!method success_call(node)
        def_node_search :success_call, '(send nil? :success $_)'

        def on_block(node)
          return unless route?(node)
          return unless can_answer_no_content?(node)

          desc = preceding_desc(node)
          return unless desc

          success = success_call(desc).first
          return unless success
          return if responses(success).any? { |response| no_content_response?(response) }

          add_offense(success.parent)
        end

        alias_method :on_numblock, :on_block
        alias_method :on_itblock, :on_block

        private

        def route?(node)
          node.receiver.nil? && HTTP_METHODS.include?(node.method_name)
        end

        def can_answer_no_content?(route)
          no_content_calls(route).any? { |call| !block_sets_other_status?(call.parent) }
        end

        def responses(success)
          success.array_type? ? success.values : [success]
        end

        def no_content_response?(response)
          return false unless response.hash_type?

          options = response.pairs.select { |pair| pair.key.sym_type? }.to_h { |pair| [pair.key.value, pair.value] }
          options[:code]&.int_type? && options[:code].value == 204 && !options.key?(:model) && !options.key?(:schema)
        end

        def preceding_desc(route)
          blocks = route.left_siblings.grep(RuboCop::AST::BlockNode).reverse
          blocks.take_while { |sibling| !route?(sibling) }.find { |sibling| sibling.method?(:desc) }
        end
      end
    end
  end
end

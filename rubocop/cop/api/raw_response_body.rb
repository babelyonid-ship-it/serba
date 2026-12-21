# frozen_string_literal: true

module RuboCop
  module Cop
    module API
      # Checks that an endpoint does not return raw data as its response body.
      #
      # The OpenAPI spec infers the response body from the `success` declaration of the route.
      # Raw data gets no schema, or a wrong one. The cop reports two cases:
      #
      # - A `present` call without an entity in `with:`.
      # - A route that declares neither `model:` nor `schema:` in its desc block
      #   and ends with a hash literal, an array literal or a `payload` call.
      #
      # The cop does not follow helpers or variables. Routes that declare only
      # `204`, `205` or `3xx` codes are skipped, as are `present` calls with a
      # `with:` value that is not `nil`, a `**splat`, or a non-hash second argument.
      #
      # @example
      #
      #   # bad
      #   desc 'Get a thing' do
      #     success code: 200, message: 'OK'
      #   end
      #   get ':id' do
      #     present thing
      #   end
      #
      #   # bad
      #   desc 'Get a thing' do
      #     success code: 200, message: 'OK'
      #   end
      #   get ':id' do
      #     { id: thing.id }
      #   end
      #
      #   # good
      #   desc 'Get a thing' do
      #     success Entities::Thing
      #   end
      #   get ':id' do
      #     present thing, with: Entities::Thing
      #   end
      #
      #   # good
      #   desc 'Get a thing' do
      #     success code: 200, schema: 'thing'
      #   end
      #   get ':id' do
      #     { id: thing.id }
      #   end
      class RawResponseBody < RuboCop::Cop::Base
        MSG = 'Do not return raw data. Present an entity with `present ..., with: Entity` ' \
          'and declare it with `success model: Entity`, or declare a `schema:` in the `success` call. ' \
          'https://docs.gitlab.com/development/api_styleguide/#defining-endpoint-success'

        HTTP_METHODS = %i[get post put patch delete].to_set.freeze
        DEFAULT_CODE = 200
        BODYLESS_CODES = [204, 205].freeze

        # @!method success_call(node)
        def_node_search :success_call, '(send nil? :success $_)'

        # @!method present_call?(node)
        def_node_matcher :present_call?, '(send nil? :present ...)'

        def on_send(node)
          return unless present_call?(node)
          return unless missing_entity?(node.arguments)

          add_offense(node)
        end

        alias_method :on_csend, :on_send

        def on_block(node)
          return unless route?(node)

          desc = preceding_desc(node)
          return unless desc

          success = success_call(desc).first
          return unless success
          return unless undeclared_body?(success)

          last = last_expression(node.body)
          add_offense(last) if raw_data?(last)
        end

        alias_method :on_numblock, :on_block
        alias_method :on_itblock, :on_block

        private

        def missing_entity?(args)
          return false if args.empty? || args.any?(&:splat_type?)
          return true if args.one? && !args.first.hash_type?

          options = args.last
          return false unless options.hash_type?
          return false if options.children.any?(&:kwsplat_type?)

          with = options.pairs.find { |pair| pair.key.sym_type? && pair.key.value == :with }
          with.nil? || with.value.nil_type?
        end

        def undeclared_body?(success)
          responses = success.array_type? ? success.values : [success]
          codes = []

          responses.each do |response|
            return false if response.const_type?
            return false unless response.hash_type?
            return false if option(response, :model) || option(response, :schema)

            code = option(response, :code)
            return false if code && !code.int_type?

            codes << (code ? code.value : DEFAULT_CODE)
          end

          codes.any? { |code| !BODYLESS_CODES.include?(code) && !code.between?(300, 399) }
        end

        def option(hash, name)
          hash.pairs.find { |pair| pair.key.sym_type? && pair.key.value == name }&.value
        end

        def last_expression(body)
          return unless body

          body.type?(:begin, :kwbegin) ? body.children.last : body
        end

        def raw_data?(node)
          return false unless node

          node.type?(:hash, :array) || (node.send_type? && node.method?(:payload))
        end

        def route?(node)
          node.receiver.nil? && HTTP_METHODS.include?(node.method_name)
        end

        def preceding_desc(route)
          blocks = route.left_siblings.grep(RuboCop::AST::BlockNode).reverse
          blocks.take_while { |sibling| !route?(sibling) }.find { |sibling| sibling.method?(:desc) }
        end
      end
    end
  end
end

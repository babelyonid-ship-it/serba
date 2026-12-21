# frozen_string_literal: true

module RuboCop
  module Cop
    module API
      # Checks that a route presents the entity its desc block declares as success.
      #
      # The OpenAPI spec documents the declared entity. When the route presents
      # another one, the spec describes fields the response does not have.
      #
      # The cop compares entity names after dropping a leading `::`, `API::` or
      # `EE::API::`. It does not follow helpers, and skips `with:` values that are
      # not a constant.
      #
      # @example
      #
      #   # bad
      #   desc 'Get a thing' do
      #     success Entities::Thing
      #   end
      #   get ':id' do
      #     present thing, with: Entities::ThingDetails
      #   end
      #
      #   # good
      #   desc 'Get a thing' do
      #     success Entities::ThingDetails
      #   end
      #   get ':id' do
      #     present thing, with: Entities::ThingDetails
      #   end
      class PresentedEntityMatchesSuccess < RuboCop::Cop::Base
        MSG = 'This route presents `%<presented>s`, but its desc block declares `%<declared>s` as success. ' \
          'https://docs.gitlab.com/development/api_styleguide/#defining-endpoint-success'

        HTTP_METHODS = %i[get post put patch delete].to_set.freeze

        # @!method success_call(node)
        def_node_search :success_call, '(send nil? :success $_)'

        # @!method presented_entities(node)
        def_node_search :presented_entities, <<~PATTERN
          (send nil? :present _ (hash <(pair (sym :with) $const) ...>))
        PATTERN

        def on_block(node)
          return unless route?(node)

          desc = preceding_desc(node)
          return unless desc

          success = success_call(desc).first
          return unless success

          declared = declared_entities(success)
          return if declared.empty?

          names = declared.map { |entity| entity_name(entity) }

          presented_entities(node).each do |presented|
            next if names.include?(entity_name(presented))

            message = format(MSG, presented: presented.source, declared: declared.map(&:source).join('`, `'))
            add_offense(presented, message: message)
          end
        end

        alias_method :on_numblock, :on_block
        alias_method :on_itblock, :on_block

        private

        def route?(node)
          node.receiver.nil? && HTTP_METHODS.include?(node.method_name)
        end

        def declared_entities(success)
          responses = success.array_type? ? success.values : [success]

          responses.filter_map do |response|
            next response if response.const_type?
            next unless response.hash_type?

            model = response.pairs.find { |pair| pair.key.sym_type? && pair.key.value == :model }&.value
            model if model&.const_type?
          end
        end

        def entity_name(const)
          const.source.delete_prefix('::').delete_prefix('EE::').delete_prefix('API::')
        end

        def preceding_desc(route)
          blocks = route.left_siblings.grep(RuboCop::AST::BlockNode).reverse
          blocks.take_while { |sibling| !route?(sibling) }.find { |sibling| sibling.method?(:desc) }
        end
      end
    end
  end
end

# frozen_string_literal: true

module RuboCop
  module Cop
    module Gitlab
      # Prefer using `.strong_memoize_attr()` over `#strong_memoize()`. See
      # https://docs.gitlab.com/development/utilities/#strongmemoize.
      #
      # Good:
      #
      #     def memoized_method
      #       'This is a memoized method'
      #     end
      #     strong_memoize_attr :memoized_method
      #
      # Bad, can be autocorrected:
      #
      #     def memoized_method
      #       strong_memoize(:memoized_method) do
      #         'This is a memoized method'
      #       end
      #     end
      #
      # Very bad, can't be autocorrected:
      #
      #     def memoized_method
      #       return unless enabled?
      #
      #       strong_memoize(:memoized_method) do
      #         'This is a memoized method'
      #       end
      #     end
      #
      class StrongMemoizeAttr < RuboCop::Cop::Base
        include RuboCop::Cop::RangeHelp
        extend RuboCop::Cop::AutoCorrector

        STRONG_MEMOIZE_MSG = 'Use `strong_memoize_attr`, instead of using `strong_memoize` directly.'
        STRONG_MEMOIZE_WITH_MSG =
          'Use `strong_memoize_attr`, instead of using `strong_memoize_with` without parameters.'

        # @!method strong_memoize?(node)
        def_node_matcher :strong_memoize?, <<~PATTERN
          (block
            $(send nil? {:strong_memoize | :strong_memoize_with}
              (sym _)
            )
            (args)
            _
          )
        PATTERN

        # @!method include_strong_memoize?(node)
        def_node_matcher :include_strong_memoize?, <<~PATTERN
          (send nil? :include (const _ :StrongMemoize))
        PATTERN

        def on_block(node)
          send_node = strong_memoize?(node)
          return unless send_node

          # Don't flag methods with parameters.
          return if send_node.each_ancestor(:def).first&.arguments&.any?

          # Don't flag singleton methods.
          return if send_node.each_ancestor(:defs).any?

          corrector = autocorrect_pure_definitions(node) if autocorrectable?(node, send_node)

          message = case send_node.method_name
                    when :strong_memoize
                      STRONG_MEMOIZE_MSG
                    when :strong_memoize_with
                      STRONG_MEMOIZE_WITH_MSG
                    end

          add_offense(send_node, message: message, &corrector)
        end

        alias_method :on_numblock, :on_block
        alias_method :on_itblock, :on_block

        private

        def autocorrectable?(block_node, send_node)
          def_node = block_node.parent

          def_node.def_type? &&
            same_memoization_name?(send_node, def_node) &&
            strong_memoize_attr_defined?(def_node) &&
            !skips_memoization?(block_node)
        end

        # @note A memo stored under another name, which includes a `?` or `!` method's, lives in another instance
        #   variable that code elsewhere can read or clear.
        def same_memoization_name?(send_node, def_node)
          send_node.first_argument.value == def_node.method_name
        end

        # @note `strong_memoize_attr` exists only where `StrongMemoize` is included, or in a subclass. We can't see a
        #   superclass, so we require the include in the enclosing class or module itself.
        def strong_memoize_attr_defined?(def_node)
          scope = def_node.each_ancestor(:class, :module, :sclass, :any_block).first
          return false unless scope&.type?(:class, :module)

          statements = scope.body.begin_type? ? scope.body.children : [scope.body]
          statements.any? { |statement| include_strong_memoize?(statement) }
        end

        # @note A `break` or `return` leaves the block before the memo is stored, but under `strong_memoize_attr` the
        #   method's return value is always stored.
        def skips_memoization?(block_node)
          block_exits(block_node, :break).any? ||
            block_node.each_descendant(:return).any? { |node| returns_from_method?(node, block_node) }
        end

        def returns_from_method?(return_node, block_node)
          scope = return_node.each_ancestor(:def, :defs, :any_block).find do |node|
            node == block_node || !node.any_block_type? || node.lambda?
          end

          scope == block_node
        end

        def autocorrect_pure_definitions(block_node)
          def_node = block_node.parent

          proc do |corrector|
            corrector.insert_after(def_node, "\n#{indent(def_node)}strong_memoize_attr :#{def_node.method_name}")
            # A heredoc's text and the comments in the block lie outside the body's range, so we remove only the wrapper
            opener = block_node.source_range.with(end_pos: block_node.loc.begin.end_pos)
            corrector.remove(range_with_surrounding_space(opener, side: :right, whitespace: true))
            corrector.remove(range_with_surrounding_space(block_node.loc.end, side: :left, whitespace: true))

            # A `next` that leaves the memoized block is a syntax error once the block is gone
            block_exits(block_node, :next).each { |node| corrector.replace(node.loc.keyword, 'return') }
          end
        end

        def block_exits(block_node, type)
          block_node.each_descendant(type).select do |node|
            node.each_ancestor(:any_block, :while, :until, :while_post, :until_post, :for).first == block_node
          end
        end
      end
    end
  end
end

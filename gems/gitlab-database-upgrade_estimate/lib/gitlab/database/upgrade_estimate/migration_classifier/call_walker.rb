# frozen_string_literal: true

module Gitlab
  module Database
    module UpgradeEstimate
      class MigrationClassifier
        # Lists the helper calls that `up` or `change` can reach. A helper call has no receiver, or
        # `self`, and is not a method of the migration class. Calls to methods of the class are followed.
        # A call inside a conditional, or after a `return`, is marked as conditional.
        class CallWalker
          # Rails runs `change` when a migration has both.
          ENTRY_POINTS = %i[change up].freeze
          CONDITIONAL_NODES = [
            Prism::IfNode, Prism::UnlessNode, Prism::CaseNode, Prism::CaseMatchNode, Prism::AndNode, Prism::OrNode
          ].freeze

          HelperCall = Struct.new(:node, :conditional) do
            def name
              node.name
            end

            def arguments
              node.arguments&.arguments || []
            end
          end

          def initialize(source)
            @source = source
          end

          def calls
            entry_point = ENTRY_POINTS.find { |name| source.method?(name) }

            [].tap { |found| visit(source.method_body(entry_point), found, false, [entry_point]) }
          end

          private

          attr_reader :source

          def visit(node, found, conditional, followed)
            case node
            when nil then nil
            when Prism::CallNode then visit_call(node, found, conditional, followed)
            when Prism::StatementsNode then visit_statements(node, found, conditional, followed)
            when *CONDITIONAL_NODES then visit_children(node, found, true, followed)
            else visit_children(node, found, conditional, followed)
            end
          end

          def visit_children(node, found, conditional, followed)
            node.compact_child_nodes.each { |child| visit(child, found, conditional, followed) }
          end

          def visit_statements(node, found, conditional, followed)
            node.body.each do |statement|
              visit(statement, found, conditional, followed)
              # A `return` in a statement can end the method before the statements after it run.
              conditional ||= returns?(statement)
            end
          end

          def returns?(node)
            node.is_a?(Prism::ReturnNode) || node.compact_child_nodes.any? { |child| returns?(child) }
          end

          def visit_call(node, found, conditional, followed)
            visit_children(node, found, conditional, followed)
            return unless node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)

            if follow?(node.name)
              # A method that is already being followed calls itself, directly or through another method.
              return if followed.include?(node.name)

              visit(source.method_body(node.name), found, conditional, followed + [node.name])
            else
              found << HelperCall.new(node, conditional)
            end
          end

          # @note A method that overrides an index helper reaches the helper with `super`,
          #   so its call counts as a call of the helper.
          def follow?(name)
            return false if INDEX_HELPERS.include?(name)

            source.method?(name)
          end
        end
      end
    end
  end
end

# frozen_string_literal: true

require 'prism'

module Tasks
  module Gitlab
    module Permissions
      module Routes
        # Reads the permissions an API endpoint always checks for users: literal symbols passed to `authorize!`
        # or `authorize_any!` in the endpoint block, or in an `authorize_*` helper it calls, outside conditionals.
        # Checks in `before` blocks, services or deeper helpers are not found.
        class UserPermissionExtractor
          AUTHORIZE_METHODS = %i[authorize! authorize_any!].freeze
          HELPER_PREFIX = 'authorize_'
          HELPER_GLOB = '{,ee/}lib/{,ee/}api/**/*.rb'
          VERBS = %i[get post put patch delete head options route].freeze
          CONDITIONAL_NODES = [
            Prism::IfNode, Prism::UnlessNode, Prism::CaseNode, Prism::CaseMatchNode,
            Prism::AndNode, Prism::OrNode, Prism::RescueNode, Prism::RescueModifierNode,
            Prism::LambdaNode, Prism::WhileNode, Prism::UntilNode, Prism::ForNode
          ].freeze
          DEFERRED_BLOCK_CALLS = [[nil, :lambda], [nil, :proc], ['Proc', :new]].freeze

          Checks = Data.define(:required, :found) do
            alias_method :found?, :found
          end
          NO_CHECKS = Checks.new(required: Set.new.freeze, found: false)

          def initialize(helper_files: Dir[Rails.root.join(HELPER_GLOB)])
            @helper_files = helper_files
            @trees = {}
            @file_helpers = {}
          end

          def checks_for(file, line)
            block = find_block(parse(file), line)
            return NO_CHECKS unless block

            checks_in(block.body) { |name| file_helpers(file)[name] || helpers[name] }
          end

          private

          attr_reader :helper_files

          def parse(file)
            @trees[file] ||= Prism.parse_file(file).value
          end

          def checks_in(node)
            required = Set.new
            found = false

            unconditional_calls(node).each do |call|
              if AUTHORIZE_METHODS.include?(call.name)
                arguments = call.arguments ? call.arguments.arguments : []
                permissions = symbols(arguments.first)
                next if permissions.empty?

                found = true
                # `authorize_any!` passes with any one of several permissions, so it guarantees none of them.
                required.merge(permissions) if call.name == :authorize! || permissions.one?
              elsif call.name.start_with?(HELPER_PREFIX)
                helper = yield(call.name)
                next unless helper

                found ||= helper.found?
                required.merge(helper.required)
              end
            end

            Checks.new(required: required, found: found)
          end

          def file_helpers(file)
            @file_helpers[file] ||= helper_definitions(file)
          end

          # @note A helper defined in several files is merged, which can only hide a mismatch.
          def helpers
            @helpers ||= helper_files.each_with_object({}) do |file, index|
              file_helpers(file).each do |name, checks|
                existing = index[name]
                index[name] = existing ? merge(existing, checks) : checks
              end
            end
          end

          def helper_definitions(file)
            each_node(parse(file)).grep(Prism::DefNode).each_with_object({}) do |definition, index|
              next unless definition.name.start_with?(HELPER_PREFIX)

              checks = checks_in(definition.body) { nil }
              index[definition.name] = index.key?(definition.name) ? merge(index[definition.name], checks) : checks
            end
          end

          def merge(left, right)
            Checks.new(required: left.required | right.required, found: left.found? || right.found?)
          end

          # @note For a call that spans lines, Ruby 3.3 reports the block's source line as the line the call
          #   starts on, while Ruby 3.4 reports the line of `do`, so match either.
          def find_block(tree, line)
            blocks = each_node(tree).grep(Prism::CallNode).filter_map do |call|
              next unless call.block.is_a?(Prism::BlockNode)

              call if [call.location.start_line, call.block.location.start_line].include?(line)
            end

            (blocks.find { |call| VERBS.include?(call.name) } || blocks.last)&.block
          end

          def symbols(node)
            case node
            when Prism::SymbolNode then [node.unescaped.to_sym]
            when Prism::ArrayNode then node.elements.flat_map { |element| symbols(element) }
            else []
            end
          end

          def unconditional_calls(node)
            each_node(node, skip: method(:sometimes_runs?)).grep(Prism::CallNode)
          end

          def sometimes_runs?(node)
            return true if CONDITIONAL_NODES.any? { |klass| node.is_a?(klass) }
            return false unless node.is_a?(Prism::CallNode) && node.block.is_a?(Prism::BlockNode)

            DEFERRED_BLOCK_CALLS.include?([node.receiver&.slice, node.name])
          end

          def each_node(node, skip: ->(_node) { false })
            return [].each unless node

            Enumerator.new do |yielder|
              stack = [node]
              until stack.empty?
                current = stack.pop
                next if skip.call(current)

                yielder << current
                stack.concat(current.compact_child_nodes.reverse)
              end
            end
          end
        end
      end
    end
  end
end

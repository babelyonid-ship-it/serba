# frozen_string_literal: true

require "prism"

module Gitlab
  module Database
    module UpgradeEstimate
      class MigrationClassifier
        # The syntax tree of one migration file: its class, constants and methods, and the values that can
        # be read from the tree without running it. A value that cannot be read this way is UNRESOLVED.
        class Source
          UNRESOLVED = Object.new.tap { |value| value.define_singleton_method(:inspect) { "UNRESOLVED" } }.freeze
          VISIBILITY_MODIFIERS = %i[private protected public].freeze
          STRING_METHODS = {
            freeze: ->(value) { value },
            squish: ->(value) { value.gsub(/[[:space:]]+/, " ").strip }
          }.freeze

          def initialize(path)
            @class_node = find_class(path)
            @constants = {}
            @method_definitions = {}
            @class_calls = {}

            class_statements.each { |statement| register(statement) }
          end

          def class_name
            class_node.constant_path.slice
          end

          def method?(name)
            method_definitions.key?(name)
          end

          def method_body(name)
            method_definitions[name]&.body
          end

          def class_call_value(name, option: nil)
            arguments = class_calls[name]&.arguments&.arguments
            return unless arguments

            value = option ? option_value(arguments.last, option) : resolve(arguments.first)

            value if value.is_a?(String)
          end

          def resolve_options(node)
            return {} if node.nil?
            return UNRESOLVED unless hash?(node)

            options = node.elements.map { |element| resolve_option(element) }
            return UNRESOLVED unless options.all?(Hash)

            options = options.reduce({}, :merge)

            options.keys.all?(String) ? options : UNRESOLVED
          end

          def resolve(node, seen = [])
            case node
            when Prism::SymbolNode, Prism::StringNode then resolve_text(node.unescaped)
            when Prism::TrueNode then true
            when Prism::FalseNode then false
            when Prism::NilNode then nil
            when Prism::IntegerNode then node.value
            when Prism::ArrayNode then resolve_all(node.elements, seen)
            when Prism::HashNode, Prism::KeywordHashNode then resolve_hash(node, seen)
            when Prism::ConstantReadNode then resolve_constant(node.name, seen)
            when Prism::InterpolatedStringNode then resolve_interpolation(node, seen)
            when Prism::CallNode then resolve_string_method(node, seen)
            else UNRESOLVED
            end
          end

          private

          attr_reader :class_node, :constants, :method_definitions, :class_calls

          def find_class(path)
            result = Prism.parse(File.binread(path))

            unless result.success?
              error = result.errors.first
              raise ParseError, "#{path}:#{error.location.start_line}: #{error.message}"
            end

            result.value.statements.body.grep(Prism::ClassNode).first ||
              raise(ParseError, "#{path}: no migration class found")
          rescue SystemCallError => e
            raise Error, e.message
          end

          def class_statements
            body = class_node.body
            body = body.statements if body.is_a?(Prism::BeginNode)

            body.is_a?(Prism::StatementsNode) ? body.body : []
          end

          def register(statement)
            case statement
            when Prism::ConstantWriteNode then constants[statement.name] = statement.value
            when Prism::DefNode then method_definitions[statement.name] = statement unless statement.receiver
            when Prism::CallNode then register_call(statement)
            end
          end

          def register_call(call)
            return unless call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode)

            if VISIBILITY_MODIFIERS.include?(call.name)
              call.arguments&.arguments&.each { |argument| register(argument) }
            else
              class_calls[call.name] = call
            end
          end

          def resolve_text(text)
            text.valid_encoding? ? text : UNRESOLVED
          end

          def resolve_all(nodes, seen)
            values = nodes.map { |node| resolve(node, seen) }

            values.any? { |value| value.equal?(UNRESOLVED) } ? UNRESOLVED : values
          end

          def option_value(node, option)
            options = resolve_options(node)

            options[option] if options.is_a?(Hash)
          end

          def resolve_option(element)
            return resolve(element.value) unless element.is_a?(Prism::AssocNode)

            { resolve(element.key) => resolve(element.value) }
          end

          def hash?(node)
            node.is_a?(Prism::HashNode) || node.is_a?(Prism::KeywordHashNode)
          end

          def resolve_hash(node, seen)
            return UNRESOLVED unless node.elements.all?(Prism::AssocNode)

            pairs = resolve_all(node.elements.flat_map { |element| [element.key, element.value] }, seen)

            pairs.equal?(UNRESOLVED) ? UNRESOLVED : pairs.each_slice(2).to_h
          end

          def resolve_constant(name, seen)
            return UNRESOLVED if seen.include?(name)

            resolve(constants[name], seen + [name])
          end

          def resolve_interpolation(node, seen)
            parts = node.parts.map do |part|
              part.is_a?(Prism::EmbeddedStatementsNode) ? part.statements&.body&.last : part
            end

            values = resolve_all(parts, seen)

            return UNRESOLVED if values.equal?(UNRESOLVED)

            values.all? { |value| value.is_a?(String) || value.is_a?(Integer) } ? values.join : UNRESOLVED
          end

          def resolve_string_method(node, seen)
            method = STRING_METHODS[node.name]
            return UNRESOLVED unless method && node.arguments.nil?

            value = resolve(node.receiver, seen)

            value.is_a?(String) ? method.call(value) : value
          end
        end
      end
    end
  end
end

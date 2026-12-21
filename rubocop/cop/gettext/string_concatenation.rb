# frozen_string_literal: true

module RuboCop
  module Cop
    module Gettext
      # Checks for translated strings that are concatenated or interpolated
      # into other strings. Translators need the full sentence in one string.
      #
      # @example
      #
      #   # bad
      #   _('Hello') + ' world'
      #   'Hello ' + _('world')
      #   "#{_('Hello')} #{name}"
      #
      #   # good
      #   _('Hello %{name}') % { name: name }
      #   icon + _('Hello')
      #   errors << _('Hello')
      class StringConcatenation < RuboCop::Cop::Base
        MSG = 'Do not concatenate or interpolate translated strings. Use a single string with placeholders.'

        RESTRICT_ON_SEND = %i[+ <<].freeze

        # @!method gettext_call?(node)
        def_node_matcher :gettext_call?, <<~PATTERN
          (send nil? {:_ :s_ :n_ :N_} ...)
        PATTERN

        # @!method interpolated_gettext_call?(node)
        def_node_matcher :interpolated_gettext_call?, <<~PATTERN
          (begin #gettext_call?)
        PATTERN

        def on_send(node)
          receiver = node.receiver
          argument = node.first_argument
          return unless receiver && argument
          return unless gettext_call?(receiver) || gettext_call?(argument)

          add_offense(node) if string_operand?(receiver) && string_operand?(argument)
        end
        alias_method :on_csend, :on_send

        def on_dstr(node)
          # Adjacent literals (`"a" \ "b"`) nest a `dstr` per literal; inspect them together at the outermost one.
          return if node.parent&.dstr_type?

          parts = node.children.flat_map { |part| part.dstr_type? ? part.children : [part] }
          wrapped, others = parts.partition { |part| interpolated_gettext_call?(part) }
          return if wrapped.empty?
          return if wrapped.one? && others.none? { |part| meaningful_part?(part) }

          wrapped.each { |part| add_offense(part) }
        end

        private

        def string_operand?(node)
          node.type?(:str, :dstr) || gettext_call?(node)
        end

        def meaningful_part?(node)
          node.begin_type? || (node.str_type? && !node.value.strip.empty?)
        end
      end
    end
  end
end

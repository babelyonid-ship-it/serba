# frozen_string_literal: true

module RuboCop
  module Cop
    module Gettext
      # Checks for translatable strings with leading or trailing whitespace.
      # For `s_`, whitespace right after the `Namespace|` prefix is also flagged.
      #
      # @example
      #
      #   # bad
      #   _(' Hello')
      #   _('Hello ')
      #   n_('%d item ', '%d items ', count)
      #   s_('Namespace| Hello')
      #
      #   # good
      #   _('Hello')
      #   s_('Namespace|Hello')
      #   _('Hello | World')
      class LeadingTrailingWhitespace < RuboCop::Cop::Base
        MSG = 'Translatable strings must not have leading or trailing whitespace.'

        # Number of leading msgid arguments to check per translation method.
        PARAMETERS_TO_CHECK = {
          _: 1,
          s_: 1,
          N_: 1,
          n_: 2
        }.freeze

        RESTRICT_ON_SEND = PARAMETERS_TO_CHECK.keys.freeze

        NAMESPACE_REGEX = /\A\w(?:[\w ]*\w)?\|/
        SURROUNDING_WHITESPACE_REGEX = /\A\s|\s\z/

        def on_send(node)
          node.arguments.take(PARAMETERS_TO_CHECK.fetch(node.method_name)).each do |argument|
            value = static_value(argument)
            next if value.nil? || value.empty?

            value = value.sub(NAMESPACE_REGEX, '') if node.method?(:s_)

            add_offense(argument) if SURROUNDING_WHITESPACE_REGEX.match?(value)
          end
        end
        alias_method :on_csend, :on_send

        private

        # @note Dynamic arguments are handled by `Gettext/StaticIdentifier`.
        def static_value(node)
          if node.str_type?
            node.value
          elsif node.dstr_type? && node.children.all?(&:str_type?)
            node.children.map(&:value).join
          end
        end
      end
    end
  end
end

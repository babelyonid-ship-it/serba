# frozen_string_literal: true

require_relative '../../comment_helpers'

module RuboCop
  module Cop
    module Gitlab
      # Allows only YARD tags in the comment block directly above a method,
      # and flags the tags listed in `ForbiddenTags` outside `ForbiddenTagsExclude`.
      # See https://docs.gitlab.com/development/code_comments/#class-and-method-documentation
      #
      # @example
      #   # bad
      #   # Finds a user for the given email.
      #   def find_by_any_email(email); end
      #
      #   # good
      #   # @note Secondary emails are unconfirmed until verified, so they're checked last.
      #   def find_by_any_email(email); end
      class MethodCommentYardOnly < RuboCop::Cop::Base
        include CommentHelpers

        MSG = 'Use only YARD tags in the comment above a method. ' \
          'If the names say enough, delete the comment. ' \
          'A @note says why the method works this way, never what an argument is. ' \
          'Move the rest to the MR or issue. ' \
          'See https://docs.gitlab.com/development/code_comments/#class-and-method-documentation'

        MSG_FORBIDDEN_TAG = 'Delete this tag. ' \
          'It repeats the method signature and goes stale when the signature changes. ' \
          'Do not restate it in a @note or in prose. If the names say enough, write no comment. ' \
          'If a name is unclear, rename the argument or the method. ' \
          'Keep a @note only for what the names cannot say, such as why the method works this way. ' \
          'See https://docs.gitlab.com/development/code_comments/#class-and-method-documentation'

        MSG_ARGUMENT_NOTE = 'Do not describe an argument in a @note. ' \
          'A @note says why the method works this way. ' \
          'See https://docs.gitlab.com/development/code_comments/#class-and-method-documentation'

        # @!method override?(node)
        def_node_matcher :override?, '(send nil? :override sym)'

        def on_new_investigation
          tags = Array(cop_config['ForbiddenTags'])
          @enforce_signature_tags = tags.any? &&
            !file_name_matches_any?(processed_source.file_path, 'ForbiddenTagsExclude', false)
          @forbidden_tag = /\A#\s*@(#{tags.join('|')})\b/
        end

        def on_def(node)
          [node.first_line, override_line(node)].compact.each do |line|
            block = comment_block_above(line)
            tags = block.select { |comment| forbidden_tag?(comment) }.map { |tag| with_continuation(block, tag) }
            notes = argument_notes(block, node).map { |note| with_continuation(block, note) }
            tags.each { |lines| add_offense(span(lines), message: MSG_FORBIDDEN_TAG) }
            notes.each { |lines| add_offense(span(lines), message: MSG_ARGUMENT_NOTE) }
            add_prose_offense(block, (tags + notes).flatten)
          end
        end
        alias_method :on_defs, :on_def

        private

        def add_prose_offense(block, flagged)
          prose = prose_comments(block)
          return if prose.empty?

          add_offense(flagged.include?(block.last) ? prose.last : block.last)
        end

        def forbidden_tag?(comment)
          @enforce_signature_tags && comment.text.match?(@forbidden_tag)
        end

        def with_continuation(block, comment)
          rest = block.drop(block.index(comment) + 1)
          [comment, *rest.take_while { |line| line.text.match?(INDENTED) }]
        end

        def span(lines)
          lines.first.source_range.join(lines.last.source_range)
        end

        def argument_notes(block, node)
          return [] unless @enforce_signature_tags

          names = node.arguments.filter_map do |argument|
            Regexp.escape(argument.name.to_s) if argument.respond_to?(:name) && argument.name
          end
          return [] if names.empty?

          pattern = /\A#\s*@note\s+`?(#{names.join('|')})\b/
          block.select { |comment| comment.text.match?(pattern) }
        end

        def override_line(node)
          sibling = node.left_sibling
          sibling.first_line if override?(sibling)
        end

        def comment_block_above(line)
          numbers = (1...line).reverse_each.take_while do |number|
            comment_line?(processed_source.lines[number - 1]) && processed_source.comment_at_line(number)
          end

          numbers.reverse.map { |number| processed_source.comment_at_line(number) }
        end

        def prose_comments(block)
          in_tag = false

          block.reject do |comment|
            if skip_comment?(comment)
              true
            elsif comment.text.match?(YARD_TAG)
              in_tag = true
            else
              in_tag && comment.text.match?(INDENTED)
            end
          end
        end
      end
    end
  end
end

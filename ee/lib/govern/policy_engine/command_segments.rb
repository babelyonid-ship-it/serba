# frozen_string_literal: true

module Govern
  module PolicyEngine
    # Returns a shell command followed by the commands it runs, so a pattern for `npm publish` also matches
    # `cd app && npm publish`, `env CI=1 npm publish` or `bash -c 'npm publish'`. Ports the subset of glab's
    # toolcallmatcher.CommandForms (gitlab-org/cli!4471) for control operators, `env` and `sh -c`.
    class CommandSegments
      MAX_SHELL_DEPTH = 3
      SHELLS = %w[bash dash ksh sh zsh].freeze
      RESERVED_WORDS = %w[! coproc do done elif else esac fi if then until while { }].freeze
      ENV_OPTIONS_WITH_VALUE = %w[-u --unset -C --chdir -S --split-string].freeze
      SHELL_LONG_OPTIONS_WITH_VALUE = %w[--rcfile --init-file].freeze
      END_OF_OPTIONS = %w[-- -].freeze
      ASSIGNMENT = /\A[A-Za-z_][A-Za-z0-9_]*(\[[^\]]*\])?\+?=/

      def self.for(command)
        new(command).segments
      end

      def initialize(command)
        @command = command
      end

      def segments
        segments = [command]
        collect(command, 0, segments)
        segments.uniq
      end

      private

      attr_reader :command

      def collect(source, depth, segments)
        CommandTokenizer.new(source).simple_commands.each do |words|
          words = strip_prefixes(words)
          next if words.empty?

          segments << join(words)
          next if depth >= MAX_SHELL_DEPTH

          script = shell_script(words)
          next unless script

          segments << script
          collect(script, depth + 1, segments)
        end
      end

      def strip_prefixes(words)
        loop do
          return words if words.empty?

          name = words.first.text
          if words.first.operator || RESERVED_WORDS.include?(name) || ASSIGNMENT.match?(name)
            words = words.drop(1)
          elsif name.rpartition('/').last == 'env'
            words = skip_options(words.drop(1), ENV_OPTIONS_WITH_VALUE)
          else
            return words
          end
        end
      end

      def skip_options(words, options_with_value)
        until words.empty?
          name = words.first.text
          return words.drop(1) if END_OF_OPTIONS.include?(name)
          return words if name.length < 2 || !name.start_with?('-')

          words = words.drop(1)
          takes_value = options_with_value.include?(name)
          unless takes_value || name.start_with?('--')
            # In a cluster such as `-iu`, the first option taking a value takes the rest or the next word.
            letters = name.chars
            index = (1...letters.length).find { |i| options_with_value.include?("-#{letters[i]}") }
            takes_value = index == letters.length - 1
          end

          words = words.drop(1) if takes_value
        end

        words
      end

      def shell_script(words)
        return unless SHELLS.include?(words.first.text.rpartition('/').last)

        reads_script = false
        index = 1
        while index < words.length
          option = words[index].text
          if option.empty? || !option.start_with?('-', '+')
            return option if reads_script && !option.empty?

            return
          end

          unless END_OF_OPTIONS.include?(option)
            reads_script ||= option.start_with?('-') && !option.start_with?('--') && option.include?('c')
            index += option_values(option)
          end

          index += 1
        end

        nil
      end

      def option_values(option)
        return SHELL_LONG_OPTIONS_WITH_VALUE.include?(option) ? 1 : 0 if option.start_with?('--')

        # Each -o or -O in a cluster takes the next word as its value.
        option[1..].count('oO')
      end

      def join(words)
        words.map { |word| join_word(word) }.join(' ')
      end

      def join_word(word)
        return word.text unless word.requote

        operator = word.operator.to_s
        "#{operator}'#{word.text.delete_prefix(operator).gsub("'") { %q('\'') }}'"
      end
    end
  end
end

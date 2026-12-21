# frozen_string_literal: true

module Govern
  module PolicyEngine
    # Splits a shell command into the words of each simple command. Control operators and quoting follow glab's
    # toolcallmatcher parser (gitlab-org/cli!4471). Redirections follow bash: the operator and its target form one
    # word, and only the target is quoted again.
    class CommandTokenizer
      # A quoted word holding one of these is quoted again, so that only real operators separate segments.
      QUOTED_METACHARACTERS = " \t\n;&|()<>`$'\"\\\\#"
      DOUBLE_QUOTE_ESCAPES = ['"', '\\', '$', '`', "\n"].freeze
      TWO_CHARACTER_OPERATORS = ['&&', '||', '|&'].freeze
      ONE_CHARACTER_OPERATORS = ["\n", ';', '|'].freeze
      REDIRECTION_OPERATORS = ['<<<', '&>>', '&>', '>>', '>&', '>|', '<<', '<&', '>', '<'].freeze
      ANSI_C_ESCAPES = {
        'a' => "\a", 'b' => "\b", 'e' => "\e", 'E' => "\e", 'f' => "\f", 'n' => "\n", 'r' => "\r", 't' => "\t",
        'v' => "\v", '\\' => '\\', "'" => "'", '"' => '"', '?' => '?'
      }.freeze
      HEX_ESCAPE_DIGITS = { 'x' => 2, 'u' => 4, 'U' => 8 }.freeze

      # `operator` is the start of a redirection word, such as `2>` in `2>/dev/null`, and nil for other words.
      Word = Struct.new(:text, :requote, :operator)

      def initialize(source)
        @chars = source.chars
        @commands = []
        @words = []
        start_word
      end

      def simple_commands
        index = 0
        index = step(index) + 1 while index < chars.length
        end_command
        @commands
      end

      private

      attr_reader :chars

      def step(index)
        char = chars[index]

        if TWO_CHARACTER_OPERATORS.include?(chars[index, 2].join)
          end_command
          index + 1
        elsif ONE_CHARACTER_OPERATORS.include?(char)
          end_command
          index
        else
          read_word_character(index, char)
        end
      end

      def read_word_character(index, char)
        case char
        when '\\' then read_escape(index + 1)
        when "'" then read_single_quoted(index + 1)
        when '"' then read_double_quoted(index + 1)
        when '#' then @in_word ? write(char, index) : skip_comment(index)
        when '&' then read_ampersand(index)
        when '$' then read_dollar(index)
        when '<', '>' then read_redirection(index, joins_word: fd_number?)
        when ' ', "\t"
          end_word unless @awaiting_target
          index
        else write(char, index)
        end
      end

      def read_escape(index)
        write_quoted(chars[index]) if index < chars.length && chars[index] != "\n"
        index
      end

      def read_single_quoted(index)
        closing = find_char("'", index) || chars.length
        write_quoted(chars[index...closing].join)
        closing
      end

      def read_dollar(index)
        case chars[index + 1]
        when "'" then read_ansi_c_quoted(index + 2)
        when '"' then read_double_quoted(index + 2)
        else write('$', index)
        end
      end

      def read_ansi_c_quoted(index)
        quoted = +''
        while index < chars.length && chars[index] != "'"
          if chars[index] == '\\' && index + 1 < chars.length
            text, length = decode_ansi_c_escape(index + 1)
            quoted << text
            index += length + 1
          else
            quoted << chars[index]
            index += 1
          end
        end

        # Escaped bytes can form invalid UTF-8. Go's utf8.DecodeRune reads each invalid byte as its own U+FFFD,
        # whereas Ruby's default scrub replaces a whole cut-off sequence with one.
        write_quoted(quoted.scrub { |bytes| "�" * bytes.bytesize })
        index
      end

      # @note Ports glab's decodeEscape, and also returns how many characters after the backslash it reads.
      def decode_ansi_c_escape(index)
        letter = chars[index]
        return [ANSI_C_ESCAPES[letter], 1] if ANSI_C_ESCAPES.key?(letter)

        if letter.match?(/[0-7]/)
          digits = chars[index, 3].join[/\A[0-7]+/]
          return [byte(digits.to_i(8)), digits.length] if digits.to_i(8) <= 0xff
        elsif HEX_ESCAPE_DIGITS.key?(letter)
          digits = chars[index + 1, HEX_ESCAPE_DIGITS[letter]].join[/\A\h*/]
          return [hex_escape(letter, digits.to_i(16)), digits.length + 1] unless digits.empty?
        end

        ["\\#{letter}", 1]
      end

      def hex_escape(letter, value)
        return byte(value) if letter == 'x'
        return "\uFFFD" if value > 0x10ffff || (0xd800..0xdfff).cover?(value)

        value.chr(Encoding::UTF_8)
      end

      def byte(value)
        value.chr.force_encoding(Encoding::UTF_8)
      end

      def read_double_quoted(index)
        quoted = +''
        while index < chars.length && chars[index] != '"'
          if chars[index] == '\\' && DOUBLE_QUOTE_ESCAPES.include?(chars[index + 1])
            index += 1
            quoted << chars[index] unless chars[index] == "\n"
          else
            quoted << chars[index]
          end

          index += 1
        end

        write_quoted(quoted)
        index
      end

      def skip_comment(index)
        (find_char("\n", index) || chars.length) - 1
      end

      def find_char(char, from)
        (from...chars.length).find { |index| chars[index] == char }
      end

      def read_ampersand(index)
        return read_redirection(index, joins_word: false) if chars[index + 1] == '>'

        end_command
        index
      end

      # @note Starts a word holding the operator and its target, as bash does.
      def read_redirection(index, joins_word:)
        end_word unless joins_word
        operator = REDIRECTION_OPERATORS.find { |candidate| chars[index, candidate.length].join == candidate }
        write(operator)
        @operator = @text.dup
        @awaiting_target = true
        index + operator.length - 1
      end

      # @note A word that already holds a redirection can't be a file descriptor, so each word gets one operator.
      def fd_number?
        return false if !@in_word || @quoted || @operator

        @text.match?(/\A\d+\z/) || (@text.start_with?('{') && @text.end_with?('}'))
      end

      def write(text, index = nil)
        @text << text
        @in_word = true
        @awaiting_target = false
        index
      end

      def write_quoted(text)
        write(text)
        @quoted = true
        @requote ||= text.count(QUOTED_METACHARACTERS) > 0
      end

      def start_word
        @text = +''
        @in_word = false
        @requote = false
        @quoted = false
        @operator = nil
        @awaiting_target = false
      end

      def end_word
        @words << Word.new(@text, @requote, @operator) if @in_word
        start_word
      end

      def end_command
        end_word
        @commands << @words if @words.any?
        @words = []
      end
    end
  end
end

# frozen_string_literal: true

module Gitlab
  module Patch
    # libyaml parses %TAG directives in quadratic time, so a YAML string with more of them
    # than any real stream needs is rejected before it reaches the parser.
    module PsychParser
      MAX_TAG_DIRECTIVES = 100
      TAG_DIRECTIVE = '%TAG'
      # libyaml also breaks lines on NEL, LS and PS, not only on LF and CR.
      LINE_BREAK = /\n|\r|\xC2\x85|\xE2\x80\xA8|\xE2\x80\xA9/n
      LINE_START_TAG_DIRECTIVE = /(?<=\A|#{LINE_BREAK.source})#{TAG_DIRECTIVE}/n
      # libyaml reads these as UTF-8 bytes. It decodes UTF-16 itself, and Psych converts the rest to UTF-8.
      UNCONVERTED_ENCODINGS = [Encoding::UTF_8, Encoding::US_ASCII, Encoding::BINARY].freeze
      UTF_16_ENCODINGS = [Encoding::UTF_16LE, Encoding::UTF_16BE].freeze

      def parse(yaml, path = yaml.respond_to?(:path) ? yaml.path : "<unknown>")
        # Like Psych, anything without #read is parsed as a string.
        string = String.try_convert(yaml) unless yaml.respond_to?(:read)

        if string
          offset = PsychParser.excess_tag_directive_offset(string)
          raise PsychParser.syntax_error(string, path, offset) if offset
        end

        super
      end

      class << self
        # @note Scans a binary copy, so invalid UTF-8 cannot raise and only line-start matches cost a loop.
        def excess_tag_directive_offset(yaml)
          yaml = libyaml_text(yaml).b
          count = 0
          offset = yaml.byteindex(LINE_START_TAG_DIRECTIVE)

          while offset
            count += 1
            return offset if count > MAX_TAG_DIRECTIVES

            offset = yaml.byteindex(LINE_START_TAG_DIRECTIVE, offset + TAG_DIRECTIVE.bytesize)
          end

          nil
        end

        def syntax_error(yaml, path, offset)
          preceding = libyaml_text(yaml).byteslice(0, offset).b
          line = preceding.gsub("\r\n", "\n").scan(LINE_BREAK).size + 1

          Psych::SyntaxError.new(path, line, 1, offset, "found more than #{MAX_TAG_DIRECTIVES} %TAG directives", nil)
        end

        private

        # @note Converts like Psych, so the scan reads what libyaml reads: the raw bytes when Psych cannot convert.
        def libyaml_text(yaml)
          case yaml.encoding
          when *UNCONVERTED_ENCODINGS then yaml
          when *UTF_16_ENCODINGS then yaml.encode(Encoding::UTF_8, invalid: :replace, undef: :replace)
          else yaml.encode(Encoding::UTF_8)
          end
        rescue EncodingError
          yaml
        end
      end
    end
  end
end

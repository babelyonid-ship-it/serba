# frozen_string_literal: true

require 'strscan'

module ArtifactRegistry
  # Reads an RFC 8288 Link header in one pass, and keeps each span it skips on a grammar error so a
  # caller can refuse a page whose skipped text names a relation it needs.
  # Each link's target is the text between the angle brackets, and its rels are the lowercase tokens
  # of its first rel parameter. The private readers return nil at the first character the grammar
  # refuses.
  class LinkHeader
    Link = Data.define(:target, :rels)

    OWS = /[ \t]*/
    LIST_SEPARATORS = /[ \t,]*/
    # A target holds no <, so a target with no > of its own cannot run into the next link.
    TARGET = /<([^<>]*)>/
    TOKEN = /[!\#$%&'*+\-.^_`|~0-9A-Za-z]+/
    QUOTED_STRING = /"((?:[^"\\]|\\.)*)"/
    SINGLE_QUOTED = /'([^']*)'/
    # Read one broken entry whole: its target, then its parameters, and a quoted value read whole,
    # to the end of the header when the quote of the value never closes.
    SKIPPED_ENTRY = /
      (?:<[^<>]*>)?                     # an optional target
      (?:
        =[\t ]*"(?:[^"\\]|\\.|\\\z)*(?:"|\z) # a double-quoted value
        |
        =[\t ]*'[^']*(?:'|\z)           # a single-quoted value
        |
        ,(?![\t ]*<)                   # a comma that starts no link
        |
        [^,]                           # any other character
      )*
    /x
    # Read loosely, because the grammar already refused the span: the value's quote may never close.
    # The rel counts only as a whole parameter name, so x-rel and my-rel name no relation.
    SKIPPED_REL = /(?<![!\#$%&*+\-.^_`|~0-9A-Za-z])rel[ \t]*=[ \t]*["']?([^"';,]*)/i

    attr_reader :links

    def initialize(header)
      @links, @skipped_spans = read(header.to_s)
    end

    def skipped_relation?(relation)
      @skipped_spans.any? do |span|
        span.scan(SKIPPED_REL).any? { |(value)| value.downcase.split.include?(relation.downcase) }
      end
    end

    def relation?(rel)
      links.any? { |link| link.rels.include?(rel) }
    end

    private

    # @note The skip runs from the start of the entry and reads a quoted parameter value whole, to the
    #   end of the header when the value never closes, so a link written inside a quoted value is
    #   never read as a link of its own.
    # @note The skip reads at least one character: it reads every character that is not a comma, and
    #   the separator skip removes every comma before an entry starts.
    def read(header)
      scanner = StringScanner.new(header)
      links = []
      skipped_spans = []

      loop do
        scanner.skip(LIST_SEPARATORS)
        break if scanner.eos?

        start = scanner.pos
        link = read_link(scanner)

        if link
          links << link
        else
          scanner.pos = start
          scanner.skip(SKIPPED_ENTRY)
          skipped_spans << header.byteslice(start, scanner.pos - start)
        end
      end

      [links.freeze, skipped_spans.freeze]
    end

    def read_link(scanner)
      return unless scanner.scan(TARGET)

      target = scanner[1]
      rels = nil

      loop do
        scanner.skip(OWS)
        return Link.new(target: target, rels: rels || []) if scanner.eos? || scanner.check(/,/)

        name, value = read_parameter(scanner)
        return unless name

        rels ||= value.to_s.downcase.split if name.casecmp?('rel')
      end
    end

    def read_parameter(scanner)
      return unless scanner.skip(/;/)

      scanner.skip(OWS)
      name = scanner.scan(TOKEN)
      return unless name

      scanner.skip(OWS)
      return [name, nil] unless scanner.skip(/=/)

      scanner.skip(OWS)
      value = read_value(scanner)
      [name, value] if value
    end

    # @note RFC 8288 has no single-quoted value; one is still read whole, so a rel written inside it
    #   names nothing. A value whose quote never closes breaks the entry, and the skip then reads it
    #   to the end of the header.
    def read_value(scanner)
      case scanner.peek(1)
      when '"' then scanner.scan(QUOTED_STRING) && scanner[1].gsub(/\\(.)/, '\1')
      when "'" then scanner.scan(SINGLE_QUOTED) && scanner[1]
      else scanner.scan(TOKEN)
      end
    end
  end
end

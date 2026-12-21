# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Patch::PsychParser, feature_category: :pipeline_composition do
  let(:max) { described_class::MAX_TAG_DIRECTIVES }
  let(:document) { "---\njob:\n  script: echo\n" }

  def tag_directives(count, line_break: "\n")
    Array.new(count) { |i| "%TAG !t#{i}! tag:example.com,2026:" }.join(line_break) + line_break
  end

  context 'when the YAML has more %TAG directives than the limit' do
    let(:yaml) { tag_directives(max + 1) + document }

    it 'raises a syntax error at the first directive over the limit without parsing' do
      expect_next_instance_of(Psych::Parser) do |parser|
        expect(parser).not_to receive(:_native_parse)
      end

      expect { YAML.safe_load(yaml, filename: 'config.yml') }.to raise_error(Psych::SyntaxError) do |error|
        expect(error.message).to eq('(config.yml): found more than 100 %TAG directives at line 101 column 1')
        expect(error.offset).to eq(yaml.index("%TAG !t#{max}!"))
      end
    end

    where(:entry_point) { %i[unsafe_load load_stream parse_stream parse] }

    with_them do
      it 'rejects it through every Psych entry point' do
        expect { Psych.public_send(entry_point, yaml) }
          .to raise_error(Psych::SyntaxError, /more than 100 %TAG directives/)
      end
    end

    it 'rejects it in a parser used directly' do
      expect { Psych::Parser.new.parse(yaml) }.to raise_error(Psych::SyntaxError, /more than 100 %TAG directives/)
    end
  end

  context 'when the YAML has as many %TAG directives as the limit' do
    let(:yaml) { tag_directives(max) + document }

    it 'parses it' do
      expect(YAML.safe_load(yaml)).to eq('job' => { 'script' => 'echo' })
    end
  end

  context 'when the directives end with other line breaks libyaml accepts' do
    where(:line_break) { ["\r\n", "\r", "\u0085", "\u2028", "\u2029"] }

    with_them do
      let(:yaml) { tag_directives(max + 1, line_break: line_break) + document }

      it 'counts them and reports the line' do
        expect { YAML.safe_load(yaml) }.to raise_error(Psych::SyntaxError, /at line 101 column 1/)
      end
    end
  end

  context 'when the YAML is encoded in UTF-16' do
    let(:yaml) { (tag_directives(max + 1) + document).encode(Encoding::UTF_16LE) }

    it 'counts the directives' do
      expect { YAML.safe_load(yaml) }.to raise_error(Psych::SyntaxError, /more than 100 %TAG directives/)
    end
  end

  context 'when Psych converts the YAML to UTF-8 before parsing' do
    let(:yaml) { tag_directives(max + 1, line_break: "\x85").force_encoding(Encoding::ISO_8859_1) }

    it 'counts the directives in the converted text' do
      expect { YAML.safe_load(yaml) }.to raise_error(Psych::SyntaxError, /more than 100 %TAG directives/)
    end
  end

  context 'when Psych cannot convert the YAML and parses the raw bytes' do
    let(:yaml) { "#{tag_directives(max + 1, line_break: "\u0085")}\x81".b.force_encoding(Encoding::Windows_1252) }

    it 'counts the directives in the raw bytes' do
      expect { YAML.safe_load(yaml) }.to raise_error(Psych::SyntaxError, /more than 100 %TAG directives/)
    end
  end

  context 'when the YAML has a dummy encoding' do
    let(:yaml) { tag_directives(max + 1).b.force_encoding(Encoding::UTF_7) }

    it 'counts the directives in the raw bytes' do
      expect { YAML.safe_load(yaml) }.to raise_error(Psych::SyntaxError, /more than 100 %TAG directives/)
    end
  end

  context 'when UTF-16 YAML has invalid bytes after the directives' do
    let(:yaml) { tag_directives(max + 1).encode(Encoding::UTF_16LE) + "\x00\xD8".dup.force_encoding(Encoding::UTF_16LE) }

    it 'counts the directives before them' do
      expect { YAML.safe_load(yaml) }.to raise_error(Psych::SyntaxError, /more than 100 %TAG directives/)
    end
  end

  context 'when invalid UTF-8 follows a %TAG' do
    let(:yaml) { "%TAG\x80\n---\na: 1\n".dup.force_encoding(Encoding::UTF_8) }

    it 'leaves the error to the parser' do
      expect { YAML.safe_load(yaml) }.to raise_error(Psych::SyntaxError, /invalid leading UTF-8 octet/)
    end
  end

  context 'when %TAG appears in the middle of a line' do
    let(:yaml) { "job:\n  script: echo '#{'%TAG ' * (max + 1)}'\n" }

    it 'does not count it' do
      expect(YAML.safe_load(yaml)).to eq('job' => { 'script' => "echo '#{'%TAG ' * (max + 1)}'" })
    end
  end

  context 'when %TAG follows a character whose last byte matches a line break' do
    let(:yaml) { "job:\n  script: echo '#{"\u00C5%TAG " * (max + 1)}'\n" }

    it 'does not count it' do
      expect(YAML.safe_load(yaml)).to eq('job' => { 'script' => "echo '#{"\u00C5%TAG " * (max + 1)}'" })
    end
  end

  context 'when the YAML is an object that converts to a string' do
    let(:yaml) { Struct.new(:to_str).new(tag_directives(max + 1) + document) }

    it 'counts the directives in the converted string' do
      expect { Psych::Parser.new.parse(yaml) }.to raise_error(Psych::SyntaxError, /more than 100 %TAG directives/)
    end
  end

  context 'when the YAML is read from an IO' do
    let(:yaml) { StringIO.new(tag_directives(max + 1) + document) }

    it 'leaves it to the parser' do
      expect(described_class).not_to receive(:excess_tag_directive_offset)

      expect(YAML.safe_load(yaml)).to eq('job' => { 'script' => 'echo' })
    end
  end
end

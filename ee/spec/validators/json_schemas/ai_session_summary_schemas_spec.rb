# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe 'AI session summary schemas', feature_category: :source_code_management do
  schemas_dir = Rails.root.join('ee/app/validators/json_schemas')
  fixtures_dir = Rails.root.join('ee/spec/fixtures/ai/session_summaries/duo')
  safe_channels = %w[goal ui_chat_log plan status].freeze
  session_redactable_fields = %w[goal plan].freeze
  redactable_paths = {
    'text' => %w[text],
    'tool_arguments' => %w[tool arguments],
    'tool_output' => %w[tool output]
  }.freeze

  let(:normalized_schema_doc) { read_json(schemas_dir.join('ai_session_summary_normalized_session.json')) }
  let(:record_schema_doc) { read_json(schemas_dir.join('ai_session_summary_record.json')) }
  let(:normalized_schema) { JSONSchemer.schema(normalized_schema_doc, regexp_resolver: 'ecma') }
  let(:record_schema) { JSONSchemer.schema(record_schema_doc, regexp_resolver: 'ecma') }

  def read_json(path)
    ::Gitlab::Json::SafeParser.parse(File.read(path))
  end

  def schema_errors(schema, document)
    schema.validate(document).map { |error| JSONSchemer::Errors.pretty(error) }
  end

  def planted_placeholder
    /<<planted:([a-z0-9_]+)>>/
  end

  def strings_in(value)
    case value
    when String then [value]
    when Array then value.flat_map { |item| strings_in(item) }
    when Hash then value.values.flat_map { |item| strings_in(item) }
    else []
    end
  end

  def planted_categories(value)
    strings_in(value).flat_map { |string| string.scan(planted_placeholder).flatten }
  end

  def commit_sha_in(turn)
    return unless %w[run_git_command run_command].include?(turn.dig('tool', 'name'))

    turn.dig('tool', 'output').to_s[/\A\[\S+ ([0-9a-f]{7,64})\]/, 1]
  end

  def linked_commit?(sha, records)
    records.any? { |record| record['commit'].start_with?(sha) }
  end

  def turns_in(record, turns)
    range = record['turn_range']
    turns[range['first_index']..range['last_index']]
  end

  def replace_planted(value)
    case value
    when String then value.gsub(planted_placeholder) { "[redacted: #{Regexp.last_match(1)}]" }
    when Array then value.map { |item| replace_planted(item) }
    when Hash then value.transform_values { |item| replace_planted(item) }
    else value
    end
  end

  it 'has schemas that are valid against the draft 2020-12 meta-schema', :aggregate_failures do
    expect(JSONSchemer.valid_schema?(normalized_schema_doc)).to be(true)
    expect(JSONSchemer.valid_schema?(record_schema_doc)).to be(true)
  end

  it 'rejects a line break in an anchored value with the Ruby regexp resolver too', :aggregate_failures do
    ruby_normalized_schema = JSONSchemer.schema(normalized_schema_doc, regexp_resolver: 'ruby')
    ruby_record_schema = JSONSchemer.schema(record_schema_doc, regexp_resolver: 'ruby')
    session = read_json(fixtures_dir.join('code_review/normalized.json'))
    record = read_json(fixtures_dir.join('code_review/summary.json'))
    line_break_key = { 'source' => 'duo', 'reference' => "1\n../x" }
    bad_records = [
      record.merge('session' => line_break_key),
      record.merge('commit' => "#{'a' * 40}\nx"),
      record.merge('generation' => record['generation'].merge('prompt_version' => "1.0.0\nx")),
      record.merge('redaction_report' => { 'counts' => { "private_key\nx" => 1 }, 'items' => [] })
    ]

    expect(ruby_normalized_schema.valid?(session)).to be(true)
    expect(ruby_normalized_schema.valid?(session.merge('session' => line_break_key))).to be(false)
    expect(ruby_record_schema.valid?(record)).to be(true)
    expect(bad_records.map { |bad| ruby_record_schema.valid?(bad) }).to all(be(false))
  end

  it 'uses the same session key definition in both schemas' do
    expect(record_schema_doc.dig('$defs', 'session_key')).to eq(normalized_schema_doc.dig('$defs', 'session_key'))
  end

  it 'has a fixture with non-ASCII content' do
    expect(File.read(fixtures_dir.join('non_ascii_chat/trace.jsonl'))).not_to be_ascii_only
  end

  it 'has fixtures whose plan starts with a record with no steps' do
    first_plan_lines = %w[code_review non_ascii_chat].map do |name|
      File.readlines(fixtures_dir.join(name, 'trace.jsonl'))
        .map { |line| ::Gitlab::Json::SafeParser.parse(line) }
        .find { |line| line['channel'] == 'plan' }
    end

    expect(first_plan_lines).to all(eq('steps' => [], 'channel' => 'plan'))
  end

  it 'has a fixture with a commit that was amended before the push' do
    turns = read_json(fixtures_dir.join('amended_commit/normalized.json'))['turns']
    record = read_json(fixtures_dir.join('amended_commit/summary.json'))
    shas = turns_in(record, turns).filter_map { |turn| commit_sha_in(turn) }

    expect(shas.map { |sha| linked_commit?(sha, [record]) }).to eq([false, true])
  end

  Dir.children(fixtures_dir).sort.each do |name|
    context "with the #{name} Duo fixture" do
      let(:dir) { fixtures_dir.join(name) }
      let(:normalized) { read_json(dir.join('normalized.json')) }
      let(:redacted_path) { dir.join('redacted.json') }
      let(:model_input) { File.exist?(redacted_path) ? read_json(redacted_path) : normalized }
      let(:summaries) { Dir.glob(dir.join('summary*.json')).map { |path| read_json(path) } }
      let(:ranged) do
        summaries.select { |record| record['turn_range'] }.sort_by { |record| record.dig('turn_range', 'first_index') }
      end

      it 'conforms to the schemas', :aggregate_failures do
        expect(schema_errors(normalized_schema, normalized)).to be_empty
        expect(schema_errors(normalized_schema, model_input)).to be_empty
        summaries.each { |record| expect(schema_errors(record_schema, record)).to be_empty }
      end

      it 'keys each summary by the session it summarizes' do
        expect(summaries.pluck('session').uniq).to eq([normalized['session']])
      end

      it 'numbers the turns in order' do
        expect(normalized['turns'].pluck('index')).to eq((0...normalized['turns'].size).to_a)
      end

      it 'splits the session into parts that follow each other from the first turn', :aggregate_failures do
        ranges = ranged.pluck('turn_range')

        expect(ranges.first&.dig('first_index')).to eq(0) if ranges.any?
        expect(ranges.each_cons(2).map { |a, b| b['first_index'] - a['last_index'] }).to all(eq(1))

        ranges.each do |range|
          expect(range['first_index']).to be <= range['last_index']
          expect(range['last_index']).to be < normalized['turns'].size
        end
      end

      it 'ends each part at the turn that made its commit, with no other linked commit in it', :aggregate_failures do
        ranged.each do |record|
          shas = turns_in(record, normalized['turns']).map { |turn| commit_sha_in(turn) }

          expect(shas.compact.select { |sha| linked_commit?(sha, summaries) }).to eq([shas.last])
          expect(record['commit']).to start_with(shas.last.to_s)
        end
      end

      it 'has evidence spans whose excerpt is the UTF-8 text they select', :aggregate_failures do
        summaries.select { |record| record['summary'] }.each do |record|
          range = record['turn_range']
          summary = record['summary']

          statements = [summary['intent'], *summary['key_decisions'], summary['outcome']]

          statements.flat_map { |statement| statement['evidence'] }.each do |span|
            text = case span['field']
                   when 'goal' then model_input['goal']
                   when 'plan' then model_input.dig('plan', 'text')
                   else
                     expect(span['turn_index']).to be_between(range['first_index'], range['last_index'])
                     model_input['turns'].fetch(span['turn_index'])['text']
                   end

            expect(text.b.byteslice(span['byte_start']...span['byte_end']).force_encoding(Encoding::UTF_8))
              .to eq(span['excerpt'])
          end
        end
      end

      it 'records a redaction item for each planted secret that the part contains', :aggregate_failures do
        summaries.select { |record| record['redaction_report'] }.each do |record|
          planted = session_redactable_fields.flat_map do |field|
            planted_categories(normalized[field]).map { |category| { 'field' => field, 'category' => category } }
          end

          turns_in(record, normalized['turns']).each do |turn|
            redactable_paths.each do |field, path|
              planted_categories(turn.dig(*path)).each do |category|
                planted << { 'field' => field, 'turn_index' => turn['index'], 'category' => category }
              end
            end
          end

          report = record['redaction_report']

          expect(report['items']).to match_array(planted)
          expect(report['counts']).to eq(report['items'].pluck('category').tally)
        end
      end

      it 'replaces each planted secret with a marker before the model reads it', :aggregate_failures do
        expect(model_input['goal']).to eq(replace_planted(normalized['goal']))
        expect(model_input['plan']).to eq(replace_planted(normalized['plan']))
        expect(model_input['turns']).to eq(replace_planted(normalized['turns']))
        expect(planted_categories(model_input) + planted_categories(summaries)).to be_empty
      end

      it 'contains no real-looking secrets' do
        content = Dir.glob(dir.join('*')).map { |path| File.read(path) }.join("\n")

        expect(content).not_to match(/glpat-[0-9A-Za-z_-]{20,}|-----BEGIN [A-Z ]*PRIVATE KEY-----/)
      end

      if File.exist?(fixtures_dir.join(name, 'trace.jsonl'))
        context 'with a raw trace' do
          let(:trace) { File.binread(dir.join('trace.jsonl')) }
          let(:lines) { trace.each_line.map { |line| ::Gitlab::Json::SafeParser.parse(line) } }
          let(:line_spans) do
            offset = 0

            trace.each_line.map do |line|
              span = { 'byte_start' => offset, 'byte_end' => offset + line.chomp.bytesize }
              offset += line.bytesize
              span
            end
          end

          it 'reads only the safe channels' do
            expect(lines.pluck('channel').uniq - safe_channels).to be_empty
          end

          it 'groups the lines by channel in the order that the trace API writes them' do
            channels = lines.pluck('channel')

            expect(channels.chunk_while { |a, b| a == b }.map(&:first)).to eq(safe_channels & channels)
          end

          it 'maps each ui_chat_log line, in order, to one turn whose source span selects it in UTF-8 bytes' do
            chat_line_spans = line_spans.zip(lines).select { |_, line| line['channel'] == 'ui_chat_log' }.map(&:first)

            expect(normalized['turns'].pluck('source_spans')).to eq(chat_line_spans.map { |span| [span] })
          end

          it 'takes the plan from the steps of every plan line that adds steps', :aggregate_failures do
            spans, plan_lines = line_spans.zip(lines).select do |_, line|
              line['channel'] == 'plan' && line['steps'].any?
            end.transpose

            steps = plan_lines&.flat_map { |line| line['steps'] }

            expect(normalized.dig('plan', 'source_spans')).to eq(spans)
            expect(normalized.dig('plan', 'text')).to eq(steps&.pluck('description')&.join("\n"))
          end

          it 'takes the goal and each turn text from the trace', :aggregate_failures do
            expect(normalized['goal']).to eq(lines.find { |line| line['channel'] == 'goal' }&.dig('value'))

            normalized['turns'].each do |turn|
              span = turn['source_spans'].sole
              line = ::Gitlab::Json::SafeParser.parse(trace.byteslice(span['byte_start']...span['byte_end']))

              expect(turn['text']).to eq(line['content'])
            end
          end

          it 'keeps the statuses that the trace reports', :aggregate_failures do
            last_status = lines.reverse.find { |line| line['channel'] == 'status' }&.dig('value')

            expect(normalized['source_status']).to eq(last_status)

            normalized['turns'].select { |turn| turn.key?('tool') }.each do |turn|
              span = turn['source_spans'].sole
              line = ::Gitlab::Json::SafeParser.parse(trace.byteslice(span['byte_start']...span['byte_end']))

              expect(turn.dig('tool', 'source_status')).to eq(line['status'])
            end
          end
        end
      end
    end
  end

  describe 'normalized session schema' do
    let(:valid) { read_json(fixtures_dir.join('code_review/normalized.json')) }
    let(:tool_turn) { valid['turns'].find { |turn| turn['kind'] == 'tool_call' } }
    let(:message_turn) { valid['turns'].find { |turn| turn['kind'] == 'message' } }

    it 'rejects an unknown schema version' do
      expect(normalized_schema.valid?(valid.merge('schema_version' => 2))).to be(false)
    end

    it 'rejects an unknown session source' do
      expect(normalized_schema.valid?(valid.merge('session' => { 'source' => 'other', 'reference' => '1' })))
        .to be(false)
    end

    it 'rejects a session reference that spans lines' do
      expect(normalized_schema.valid?(valid.merge('session' => { 'source' => 'duo', 'reference' => "1\n../x" })))
        .to be(false)
    end

    it 'rejects a tool call without a tool' do
      tool_turn.delete('tool')

      expect(normalized_schema.valid?(valid)).to be(false)
    end

    it 'rejects a message with a tool' do
      message_turn['tool'] = tool_turn['tool']

      expect(normalized_schema.valid?(valid)).to be(false)
    end

    it 'rejects a negative byte offset' do
      message_turn['source_spans'].first['byte_start'] = -1

      expect(normalized_schema.valid?(valid)).to be(false)
    end

    it 'rejects a turn without a source span' do
      message_turn['source_spans'] = []

      expect(normalized_schema.valid?(valid)).to be(false)
    end

    it 'accepts a turn from several source spans' do
      message_turn['source_spans'] << { 'byte_start' => 0, 'byte_end' => 1 }

      expect(normalized_schema.valid?(valid)).to be(true)
    end

    it 'accepts tool arguments as truncated text' do
      tool_turn['tool'].merge!('arguments' => '{"project_id":1001,', 'arguments_truncated' => true)

      expect(normalized_schema.valid?(valid)).to be(true)
    end

    it 'accepts a goal as long as Duo allows' do
      expect(normalized_schema.valid?(valid.merge('goal' => 'a' * 65_536))).to be(true)
    end

    it 'rejects a goal longer than Duo allows' do
      expect(normalized_schema.valid?(valid.merge('goal' => 'a' * 65_537))).to be(false)
    end

    it 'rejects a status turn' do
      message_turn['kind'] = 'status'

      expect(normalized_schema.valid?(valid)).to be(false)
    end

    it 'rejects a plan without a source span' do
      valid['plan']['source_spans'] = []

      expect(normalized_schema.valid?(valid)).to be(false)
    end

    it 'rejects an unknown tool status' do
      tool_turn['tool']['status'] = 'timed_out'

      expect(normalized_schema.valid?(valid)).to be(false)
    end
  end

  describe 'summary record schema' do
    let(:summarized) { read_json(fixtures_dir.join('code_review/summary.json')) }
    let(:withheld) { read_json(fixtures_dir.join('metadata_only/summary.json')) }

    it 'rejects a summarized record without a summary' do
      summarized.delete('summary')

      expect(record_schema.valid?(summarized)).to be(false)
    end

    it 'rejects a record without a commit key' do
      withheld.delete('commit')

      expect(record_schema.valid?(withheld)).to be(false)
    end

    it 'rejects a record with a null commit' do
      expect(record_schema.valid?(withheld.merge('commit' => nil))).to be(false)
    end

    it 'rejects a commit SHA followed by a line break' do
      expect(record_schema.valid?(summarized.merge('commit' => "#{'a' * 40}\n"))).to be(false)
    end

    it 'rejects a short commit SHA' do
      expect(record_schema.valid?(summarized.merge('commit' => '3f9a2c1'))).to be(false)
    end

    it 'accepts a SHA-256 commit' do
      expect(record_schema.valid?(summarized.merge('commit' => 'a' * 64))).to be(true)
    end

    it 'rejects a summarized record without a turn range' do
      summarized.delete('turn_range')

      expect(record_schema.valid?(summarized)).to be(false)
    end

    it 'rejects a summarized record without a normalizer version' do
      summarized['generation'].delete('normalizer_version')

      expect(record_schema.valid?(summarized)).to be(false)
    end

    it 'rejects a summarized record without a redaction version' do
      summarized['generation'].delete('redaction_version')

      expect(record_schema.valid?(summarized)).to be(false)
    end

    it 'rejects a record without a generated_at time' do
      withheld.delete('generated_at')

      expect(record_schema.valid?(withheld)).to be(false)
    end

    it 'rejects a record that failed generation without its generation details' do
      expect(record_schema.valid?(withheld.merge('withheld_reason' => 'generation_failed'))).to be(false)
    end

    it 'accepts a record that failed generation with its generation details' do
      record = withheld.merge('withheld_reason' => 'generation_failed', 'generation' => summarized['generation'])

      expect(record_schema.valid?(record)).to be(true)
    end

    it 'accepts a withheld record for a commit that no turn made' do
      expect(record_schema.valid?(withheld.merge('withheld_reason' => 'commit_not_in_transcript'))).to be(true)
    end

    it 'rejects a summarized record with a withheld reason' do
      expect(record_schema.valid?(summarized.merge('withheld_reason' => 'metadata_only'))).to be(false)
    end

    it 'rejects a withheld record without a reason' do
      withheld.delete('withheld_reason')

      expect(record_schema.valid?(withheld)).to be(false)
    end

    it 'rejects a withheld record with a summary' do
      expect(record_schema.valid?(withheld.merge('summary' => summarized['summary']))).to be(false)
    end

    it 'rejects more than five key decisions' do
      decision = summarized['summary']['key_decisions'].first
      summarized['summary']['key_decisions'] = Array.new(6, decision)

      expect(record_schema.valid?(summarized)).to be(false)
    end

    it 'rejects a key decision without evidence' do
      summarized['summary']['key_decisions'].first['evidence'] = []

      expect(record_schema.valid?(summarized)).to be(false)
    end

    it 'rejects an evidence span without an excerpt' do
      summarized['summary']['outcome']['evidence'].first.delete('excerpt')

      expect(record_schema.valid?(summarized)).to be(false)
    end

    it 'rejects an excerpt longer than 300 characters' do
      summarized['summary']['outcome']['evidence'].first['excerpt'] = 'a' * 301

      expect(record_schema.valid?(summarized)).to be(false)
    end

    it 'rejects a goal evidence span with a turn index' do
      summarized['summary']['intent']['evidence'].first['turn_index'] = 0

      expect(record_schema.valid?(summarized)).to be(false)
    end

    it 'rejects a turn evidence span without a turn index' do
      summarized['summary']['outcome']['evidence'].first.delete('turn_index')

      expect(record_schema.valid?(summarized)).to be(false)
    end

    it 'rejects a redaction item that carries the redacted value' do
      summarized['redaction_report'] = {
        'counts' => { 'private_key' => 1 },
        'items' => [{ 'field' => 'text', 'turn_index' => 0, 'category' => 'private_key', 'value' => 'secret' }]
      }

      expect(record_schema.valid?(summarized)).to be(false)
    end

    it 'rejects a redaction category that spans lines' do
      summarized['redaction_report'] = {
        'counts' => { "private_key\nsecret" => 1 },
        'items' => [{ 'field' => 'text', 'turn_index' => 0, 'category' => "private_key\nsecret" }]
      }

      expect(record_schema.valid?(summarized)).to be(false)
    end

    it 'rejects a goal redaction item with a turn index' do
      summarized['redaction_report'] = {
        'counts' => { 'private_key' => 1 },
        'items' => [{ 'field' => 'goal', 'turn_index' => 0, 'category' => 'private_key' }]
      }

      expect(record_schema.valid?(summarized)).to be(false)
    end

    it 'rejects a plan redaction item with a turn index' do
      summarized['redaction_report'] = {
        'counts' => { 'private_key' => 1 },
        'items' => [{ 'field' => 'plan', 'turn_index' => 0, 'category' => 'private_key' }]
      }

      expect(record_schema.valid?(summarized)).to be(false)
    end

    it 'rejects a turn redaction item without a turn index' do
      summarized['redaction_report'] = {
        'counts' => { 'private_key' => 1 },
        'items' => [{ 'field' => 'text', 'category' => 'private_key' }]
      }

      expect(record_schema.valid?(summarized)).to be(false)
    end

    it 'rejects more than 100 redaction items' do
      item = { 'field' => 'text', 'turn_index' => 0, 'category' => 'private_key' }
      summarized['redaction_report'] = {
        'counts' => { 'private_key' => 101 },
        'items' => Array.new(101, item)
      }

      expect(record_schema.valid?(summarized)).to be(false)
    end

    it 'accepts truncated redaction items whose counts hold every redaction' do
      item = { 'field' => 'text', 'turn_index' => 0, 'category' => 'private_key' }
      summarized['redaction_report'] = {
        'counts' => { 'private_key' => 101 },
        'items' => Array.new(100, item),
        'items_truncated' => true
      }

      expect(record_schema.valid?(summarized)).to be(true)
    end

    it 'rejects a redaction count of zero' do
      summarized['redaction_report'] = { 'counts' => { 'private_key' => 0 }, 'items' => [] }

      expect(record_schema.valid?(summarized)).to be(false)
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DependencyManagement::SecurityUpdate::OutputParser,
  feature_category: :dependency_management do
  using RSpec::Parameterized::TableSyntax

  def load_output_fixture(name)
    File.read(Rails.root.join("ee/spec/fixtures/dependency_management/#{name}.json"))
  end

  describe '.parse' do
    let(:raw_json) { "" }

    subject(:parsed_output) { described_class.parse(raw_json) }

    context 'with a valid output' do
      let(:raw_json) { load_output_fixture('output_valid') }

      it 'parses dependencies' do
        expect(parsed_output.dependencies.size).to eq(1)

        dep = parsed_output.dependencies.first
        expect(dep.name).to eq('rack')
        expect(dep.version).to eq('2.2.0')
        expect(dep.previous_version).to eq('2.0.9')
      end

      it 'parses updated files' do
        expect(parsed_output.updated_files.size).to eq(2)
        expect(parsed_output.updated_files.map(&:path)).to contain_exactly('Gemfile', 'Gemfile.lock')
      end

      it 'defaults encoding to text' do
        expect(parsed_output.updated_files.first.encoding).to eq('text')
      end
    end

    context 'with a binary file' do
      let(:raw_json) do
        {
          updated_files: [
            { directory: '/', name: '.yarn/install-state.gz', content: 'H4s=', binary: true },
            { directory: '/', name: 'yarn.lock', content: 'lodash@4.17.21', binary: false }
          ]
        }.to_json
      end

      it 'marks the binary file base64 and keeps its content encoded' do
        expect(parsed_output.updated_files.map(&:to_h)).to contain_exactly(
          { path: '.yarn/install-state.gz', content: 'H4s=', encoding: 'base64', deleted: false },
          { path: 'yarn.lock', content: 'lodash@4.17.21', encoding: 'text', deleted: false }
        )
      end
    end

    context 'with a deleted file' do
      let(:raw_json) do
        {
          updated_files: [
            { directory: '/', name: '.yarn/cache/lodash-npm-4.17.20.zip', content: nil, deleted: true, binary: false }
          ]
        }.to_json
      end

      it 'marks the file deleted' do
        expect(parsed_output.updated_files.map(&:to_h)).to contain_exactly(
          { path: '.yarn/cache/lodash-npm-4.17.20.zip', content: '', encoding: 'text', deleted: true }
        )
      end
    end

    context 'with multiple dependency_updates' do
      let(:raw_json) { load_output_fixture('output_multiple_deps') }

      it 'parses all dependencies' do
        expect(parsed_output.dependencies.map(&:name)).to contain_exactly('rack', 'rake')
      end
    end

    context 'with directory traversal in file paths' do
      let(:raw_json) { load_output_fixture('output_traversal') }

      it 'rejects traversal and absolute paths' do
        expect(parsed_output.updated_files.map(&:path)).to contain_exactly('valid/Gemfile', 'another/path/Gemfile')
      end
    end

    context 'with entries missing required fields' do
      let(:raw_json) { load_output_fixture('output_missing_required_fields') }

      it 'skips entries with missing required fields' do
        expect(parsed_output.dependencies.map(&:name)).to eq(['valid'])
        expect(parsed_output.updated_files.map(&:path)).to eq(['path/valid.txt'])
      end
    end

    context 'with failed dependencies' do
      let(:raw_json) do
        {
          dependency_updates: [{ name: 'nokogiri', previous_version: '1.10.0', new_version: '1.16.5' },
            { name: 'rack', previous_version: '2.0.9', new_version: '2.2.8' }],
          updated_files: [],
          failed_dependencies: [
            { name: 'nokogiri', directory: '/', stage: 'update_check',
              reason: 'Bundler::SolveFailure: version solving has failed' },
            { directory: '/' },
            'not an object'
          ]
        }.to_json
      end

      it 'parses each named entry and ignores the rest' do
        expect(parsed_output.failed_dependencies.map(&:to_h)).to eq([
          { name: 'nokogiri', directory: '/', stage: 'update_check',
            reason: 'Bundler::SolveFailure: version solving has failed', kept_dependency: nil }
        ])
      end

      it 'keeps a name in both arrays by default, as single-dependency runs expect' do
        expect(parsed_output.dependencies.map(&:name)).to eq(%w[nokogiri rack])
      end

      it 'counts a name in both arrays as failed when the failure overrides the update' do
        output = described_class.parse(raw_json, failed_overrides_updated: true)

        expect(output.dependencies.map(&:name)).to eq(['rack'])
      end
    end

    context 'with a row the retry dropped in favour of another' do
      let(:raw_json) do
        { dependency_updates: [], updated_files: [],
          failed_dependencies: [{ name: 'confb', directory: '/', stage: 'file_update', reason: 'conflict',
                                  conflicts_with: conflicts_with }] }.to_json
      end

      where(:conflicts_with, :parsed) do
        'confa'               | 'confa'
        ('a' * 255)           | ('a' * 255)
        ('a' * 256)           | nil
        ['confa']             | nil
        42                    | nil
        ''                    | nil
        '  '                  | nil
        nil                   | nil
        { 'name' => 'confa' } | nil
        "conf\u0000a"         | nil
      end

      with_them do
        it { expect(parsed_output.failed_dependencies.first.kept_dependency).to eq(parsed) }
      end
    end

    context 'with a failed name spelled in a different case' do
      let(:raw_json) do
        {
          dependency_updates: [{ name: 'pyyaml', previous_version: '5.3', new_version: '5.4' }],
          updated_files: [],
          failed_dependencies: [{ name: 'PyYAML', directory: '/', stage: 'file_update', reason: 'conflict' }]
        }.to_json
      end

      it 'still counts it as failed when the failure overrides the update' do
        expect(described_class.parse(raw_json, failed_overrides_updated: true).dependencies).to be_empty
      end
    end

    context 'when looking up a version' do
      let(:raw_json) do
        { dependency_updates: [{ name: 'pyyaml', previous_version: '5.3', new_version: '5.4' }] }.to_json
      end

      it 'matches a name spelled in another case' do
        expect(parsed_output.version_for('PyYAML')).to eq('5.4')
      end
    end

    context 'when looking up a failure' do
      let(:raw_json) do
        { failed_dependencies: [{ name: 'PyYAML', directory: '/', stage: 'update_check', reason: 'timeout' }] }.to_json
      end

      it 'matches a name spelled in another case', :aggregate_failures do
        expect(parsed_output.failure_for('pyyaml')).to have_attributes(stage: 'update_check', reason: 'timeout')
        expect(parsed_output.failure_for('rake')).to be_nil
      end
    end

    context 'without failed dependencies' do
      let(:raw_json) { load_output_fixture('output_valid') }

      it 'returns an empty list' do
        expect(parsed_output.failed_dependencies).to eq([])
      end
    end

    context 'with missing keys' do
      it 'returns empty arrays when dependency_updates key is absent' do
        output = described_class.parse({ 'updated_files' => [] }.to_json)
        expect(output.dependencies).to be_empty
      end

      it 'returns empty arrays when updated_files key is absent' do
        output = described_class.parse({ 'dependency_updates' => [] }.to_json)
        expect(output.updated_files).to be_empty
      end
    end

    context 'with output.json that is not a usable JSON object' do
      let(:nested) { "#{'{"a":' * 33}1#{'}' * 33}" }
      let(:lone_name) { '{"dependency_updates":[{"name":"\ud800"}]}' }
      let(:lone_reason) { '{"failed_dependencies":[{"name":"x","reason":"\ud800"}]}' }
      let(:lone_key) { '{"failed_dependencies":[{"name":"x","\ud800":"y"}]}' }

      where(:raw_json, :error) do
        'not json'        | /\AInvalid JSON in output\.json: /
        %({"a":"x\ny"})   | /\AInvalid JSON in output\.json: /
        ref(:nested)      | 'Invalid JSON in output.json: Parameters nested too deeply'
        ref(:lone_name)   | 'Invalid JSON in output.json: a string is not valid UTF-8'
        ref(:lone_reason) | 'Invalid JSON in output.json: a string is not valid UTF-8'
        ref(:lone_key)    | 'Invalid JSON in output.json: a string is not valid UTF-8'
        '"just a string"' | 'output.json must be a JSON object'
        '{"a":1}{"b":2}'  | 'output.json must be a JSON object'
        ''                | 'output.json must be a JSON object'
        nil               | 'output.json must be a JSON object'
      end

      with_them do
        it { expect { parsed_output }.to raise_error(described_class::ParseError, error) }
      end
    end

    context 'with an escaped surrogate pair in a reason' do
      let(:raw_json) { '{"failed_dependencies":[{"name":"x","reason":"\ud83d\ude00"}]}' }

      it { expect(parsed_output.failed_dependencies.first.reason).to eq("\u{1F600}") }
    end
  end
end

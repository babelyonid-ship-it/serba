# frozen_string_literal: true

require 'rubocop_spec_helper'
require 'tmpdir'
require_relative '../../rubocop/result_cache_patch'

RSpec.describe RuboCop::ResultCachePatch, feature_category: :tooling do
  let(:project_dir) { Dir.mktmpdir }
  let(:excluded_file) { File.join(project_dir, 'excluded.rb') }
  let(:other_file) { File.join(project_dir, 'other.rb') }

  before do
    File.write(excluded_file, "# frozen_string_literal: true\n")
    File.write(other_file, "# frozen_string_literal: true\n")
  end

  after do
    FileUtils.remove_entry(project_dir)
  end

  def config_from(hash)
    RuboCop::Config.create(hash, File.join(project_dir, '.rubocop.yml'))
  end

  def config_with(exclude:, max: 120)
    config_from('Layout/LineLength' => { 'Max' => max, 'Exclude' => exclude })
  end

  describe '.signature' do
    it 'names the cop excluding the file, and only for that file', :aggregate_failures do
      config = config_with(exclude: ['excluded.rb'])

      expect(described_class.signature(config, excluded_file)).to include('Layout/LineLength')
      expect(described_class.signature(config, other_file)).not_to include('Layout/LineLength')
    end

    it 'is unchanged when a different file is un-excluded' do
      before_removal = described_class.signature(config_with(exclude: %w[excluded.rb other.rb]), excluded_file)
      after_removal = described_class.signature(config_with(exclude: ['excluded.rb']), excluded_file)

      expect(after_removal).to eq(before_removal)
    end

    it 'changes when this file is un-excluded' do
      before_removal = described_class.signature(config_with(exclude: ['excluded.rb']), excluded_file)
      after_removal = described_class.signature(config_with(exclude: []), excluded_file)

      expect(after_removal).not_to eq(before_removal)
    end

    it 'changes when a rule value changes' do
      before_change = described_class.signature(config_with(exclude: [], max: 120), excluded_file)
      after_change = described_class.signature(config_with(exclude: [], max: 160), excluded_file)

      expect(after_change).not_to eq(before_change)
    end

    it 'changes when a cop is enabled or disabled' do
      enabled = config_from('Layout/LineLength' => { 'Enabled' => true })
      disabled = config_from('Layout/LineLength' => { 'Enabled' => false })

      expect(described_class.signature(disabled, other_file))
        .not_to eq(described_class.signature(enabled, other_file))
    end

    it 'changes for this file when another cop starts excluding it' do
      one_cop = config_with(exclude: ['excluded.rb'])
      two_cops = config_from(
        'Layout/LineLength' => { 'Max' => 120, 'Exclude' => ['excluded.rb'] },
        'Style/FrozenStringLiteralComment' => { 'Exclude' => ['excluded.rb'] }
      )

      expect(described_class.signature(two_cops, excluded_file))
        .not_to eq(described_class.signature(one_cop, excluded_file))
    end

    it 'changes for this file when AllCops excludes it' do
      excluded = config_from('AllCops' => { 'Exclude' => ['excluded.rb'] })
      included = config_from('AllCops' => { 'Exclude' => [] })

      expect(described_class.signature(excluded, excluded_file))
        .not_to eq(described_class.signature(included, excluded_file))
    end

    it 'changes for every file when a Regexp exclusion changes' do
      with_regexp = config_from('Layout/LineLength' => { 'Exclude' => [/foo/] })
      without = config_from('Layout/LineLength' => { 'Exclude' => [] })

      expect(described_class.signature(with_regexp, other_file))
        .not_to eq(described_class.signature(without, other_file))
    end

    it 'keeps a glob in the base signature next to a literal on the same cop', :aggregate_failures do
      mixed = config_with(exclude: ['excluded.rb', 'spec/**/*'])
      glob_only = config_with(exclude: ['spec/**/*'])
      other_glob = config_with(exclude: ['excluded.rb', 'ee/**/*'])

      expect(described_class.signature(mixed, other_file))
        .to eq(described_class.signature(glob_only, other_file))
      expect(described_class.signature(mixed, other_file))
        .not_to eq(described_class.signature(other_glob, other_file))
    end

    it 'changes for every file when a relative exclusion is not resolved to an absolute path' do
      with_relative = config_from('Layout/LineLength' => { 'Exclude' => ['relative.rb'] })
      without = config_from('Layout/LineLength' => { 'Exclude' => [] })
      allow(with_relative).to receive(:to_h).and_return({ 'Layout/LineLength' => { 'Exclude' => ['relative.rb'] } })

      expect(described_class.signature(with_relative, other_file))
        .not_to eq(described_class.signature(without, other_file))
    end

    it 'changes for every file when a glob exclusion changes' do
      before_removal = described_class.signature(config_with(exclude: ['spec/**/*']), other_file)
      after_removal = described_class.signature(config_with(exclude: []), other_file)

      expect(after_removal).not_to eq(before_removal)
    end
  end

  describe 'RuboCop::ResultCache#file_checksum' do
    def checksum_for(config, file)
      config_store = instance_double(RuboCop::ConfigStore, for_file: config)

      RuboCop::ResultCache.allocate.send(:file_checksum, file, config_store)
    end

    it 'stays the same when a different file is un-excluded' do
      before_removal = checksum_for(config_with(exclude: %w[excluded.rb other.rb]), excluded_file)
      after_removal = checksum_for(config_with(exclude: ['excluded.rb']), excluded_file)

      expect(after_removal).to eq(before_removal)
    end

    it 'changes when this file is un-excluded, so the file is inspected again' do
      before_removal = checksum_for(config_with(exclude: ['excluded.rb']), excluded_file)
      after_removal = checksum_for(config_with(exclude: []), excluded_file)

      expect(after_removal).not_to eq(before_removal)
    end

    it 'marks the checksum unavailable for a missing file or a directory so it is never cached', :aggregate_failures do
      config = config_with(exclude: [])

      [File.join(project_dir, 'missing.rb'), project_dir].each do |path|
        cache = RuboCop::ResultCache.allocate

        expect(cache.send(:file_checksum, path, instance_double(RuboCop::ConfigStore, for_file: config))).to eq('_')
        expect(cache.instance_variable_get(:@checksum_unavailable)).to be(true)
      end
    end
  end
end

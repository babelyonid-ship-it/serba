# frozen_string_literal: true

require 'fast_spec_helper'
require 'open3'
require 'tmpdir'

# Requiring does not patch anything: that only happens in .install!, which runs in a subprocess below.
require_relative '../../../../../tooling/lib/tooling/file_reads/hooks'

RSpec.describe Tooling::FileReads::Hooks, feature_category: :tooling do
  describe '.install! with the Bootsnap YAML compile cache' do
    let(:root) { File.realpath(Dir.mktmpdir) }
    let(:cache_dir) { Dir.mktmpdir }
    let(:hooks_path) { File.expand_path('../../../../../tooling/lib/tooling/file_reads/hooks.rb', __dir__) }

    let(:script) do
      <<~RUBY
        require 'bootsnap'
        Bootsnap.setup(
          cache_dir: #{cache_dir.inspect}, development_mode: false, load_path_cache: false,
          compile_cache_iseq: false, compile_cache_yaml: true
        )
        require #{hooks_path.inspect}
        recorder = Tooling::FileReads::Hooks.install!(root: #{root.inspect})
        recorder.scope = 'spec/foo_spec.rb'
        2.times { YAML.load_file('config/queues.yml') }
        print recorder.to_tsv
      RUBY
    end

    before do
      FileUtils.mkdir_p(File.join(root, 'config'))
      File.write(File.join(root, 'config', 'queues.yml'), "---\n- a\n")
    end

    after do
      FileUtils.rm_rf([root, cache_dir])
    end

    it 'records YAML.load_file on both a cache miss and a cache hit' do
      stdout, stderr, status = Open3.capture3(RbConfig.ruby, '-e', script, chdir: root)

      expect(status).to be_success, stderr
      expect(stdout.lines.map(&:chomp)).to eq(["config/queues.yml\tspec/foo_spec.rb\tread\t"])
    end
  end

  describe '.install!' do
    # The hooks patch IO, File and Dir for the whole process, so they run in a throwaway ruby process.
    let(:root) { File.realpath(Dir.mktmpdir) }
    let(:hooks_path) { File.expand_path('../../../../../tooling/lib/tooling/file_reads/hooks.rb', __dir__) }

    let(:script) do
      <<~RUBY
        require #{hooks_path.inspect}
        require 'yaml'
        recorder = Tooling::FileReads::Hooks.install!(root: #{root.inspect})
        recorder.scope = 'spec/foo_spec.rb'
        File.read('config/a.yml')
        File.open('config/b.txt') { |f| f.read }
        IO.readlines('config/c.txt')
        YAML.load_file('config/d.yml')
        Dir.glob('config/*.yml')
        Dir.glob('*.yaml', base: 'config')
        Dir['*.md', base: 'config']
        Dir['config/*.txt']
        File.open('config/f.txt', File::RDONLY) { |f| f.read }
        File.open('config/g.txt', File::WRONLY | File::CREAT) { |f| f.write('x') }
        File.open('config/h.txt', File::RDWR) { |f| f.read }
        File.read('config/e.rb')
        File.write('config/out.json', '{}')
        File.open('config/out.txt', 'w') { |f| f.write('x') }
        print recorder.to_tsv
      RUBY
    end

    before do
      FileUtils.mkdir_p(File.join(root, 'config'))
      %w[a.yml b.txt c.txt d.yml e.rb f.txt h.txt].each { |name| File.write(File.join(root, 'config', name), "---\n") }
    end

    after do
      FileUtils.rm_rf(root)
    end

    it 'records reads and globs of non-Ruby files in the repository' do
      stdout, stderr, status = Open3.capture3(RbConfig.ruby, '-e', script, chdir: root)

      expect(status).to be_success, stderr
      expect(stdout.lines.map(&:chomp)).to contain_exactly(
        "config/a.yml\tspec/foo_spec.rb\tread\t",
        "config/b.txt\tspec/foo_spec.rb\tread\t",
        "config/c.txt\tspec/foo_spec.rb\tread\t",
        "config/d.yml\tspec/foo_spec.rb\tread\t",
        "config/f.txt\tspec/foo_spec.rb\tread\t",
        "config/h.txt\tspec/foo_spec.rb\tread\t",
        "config/*.yml\tspec/foo_spec.rb\tglob\t",
        "config/*.yaml\tspec/foo_spec.rb\tglob\t",
        "config/*.md\tspec/foo_spec.rb\tglob\t",
        "config/*.txt\tspec/foo_spec.rb\tglob\t"
      )
    end
  end
end

# frozen_string_literal: true

require 'fast_spec_helper'
require 'tmpdir'

require_relative '../../../../../tooling/lib/tooling/file_reads/recorder'

RSpec.describe Tooling::FileReads::Recorder, feature_category: :tooling do
  let(:root) { File.realpath(Dir.mktmpdir) }

  subject(:recorder) { described_class.new(root: root) }

  after do
    FileUtils.rm_rf(root)
  end

  describe '#record' do
    it 'records a file under the repository root with the current scope' do
      recorder.scope = 'spec/foo_spec.rb'
      recorder.record('read', File.join(root, 'config/settings.yml'))

      expect(recorder.rows.keys).to eq([['config/settings.yml', 'spec/foo_spec.rb', 'read', '']])
    end

    it 'records under the boot scope by default' do
      recorder.record('read', File.join(root, 'config/settings.yml'))

      expect(recorder.rows.keys).to eq([['config/settings.yml', 'boot', 'read', '']])
    end

    it 'resolves relative paths against the working directory' do
      Dir.chdir(root) { recorder.record('read', 'config/settings.yml') }

      expect(recorder.rows.keys.map(&:first)).to eq(['config/settings.yml'])
    end

    it 'resolves glob patterns against base' do
      recorder.record('glob', 'permissions/*.yml', base: File.join(root, 'config'))

      expect(recorder.rows.keys).to eq([['config/permissions/*.yml', 'boot', 'glob', '']])
    end

    it 'accepts objects that respond to to_path' do
      recorder.record('read', Pathname.new(File.join(root, 'config/settings.yml')))

      expect(recorder.rows.keys.map(&:first)).to eq(['config/settings.yml'])
    end

    it 'records each file, scope and kind once' do
      2.times { recorder.record('read', File.join(root, 'config/settings.yml')) }

      expect(recorder.rows.size).to eq(1)
    end

    describe 'reader file' do
      def stub_callers(*paths)
        locations = paths.map { |path| instance_double(Thread::Backtrace::Location, absolute_path: path) }
        allow(recorder).to receive(:caller_locations).and_return(locations)
      end

      it 'records the first repo frame outside the hooks and vendored code' do
        stub_callers(
          "#{root}/tooling/lib/tooling/file_reads/hooks.rb", '/gems/yaml.rb', "#{root}/vendor/ruby/x.rb",
          "#{root}/lib/loader.rb", "#{root}/app/other.rb"
        )
        recorder.record('read', File.join(root, 'config/a.yml'))

        expect(recorder.rows.keys).to eq([['config/a.yml', 'boot', 'read', 'lib/loader.rb']])
      end

      it 'prefers a non-support frame over a support frame' do
        stub_callers("#{root}/spec/support/helper.rb", "#{root}/ee/lib/real.rb")
        recorder.record('read', File.join(root, 'config/a.yml'))

        expect(recorder.rows.each_key.first.last).to eq('ee/lib/real.rb')
      end

      it 'falls back to the support frame when there is no other repo frame' do
        stub_callers('/gems/yaml.rb', "#{root}/spec/support/helper.rb")
        recorder.record('read', File.join(root, 'config/a.yml'))

        expect(recorder.rows.each_key.first.last).to eq('spec/support/helper.rb')
      end

      it 'leaves the reader empty when no frame is inside the repo' do
        stub_callers('/gems/yaml.rb', nil)
        recorder.record('read', File.join(root, 'config/a.yml'))

        expect(recorder.rows.each_key.first.last).to eq('')
      end

      it 'keeps one row per reader' do
        stub_callers("#{root}/lib/a.rb")
        recorder.record('read', File.join(root, 'config/a.yml'))
        stub_callers("#{root}/lib/b.rb")
        recorder.record('read', File.join(root, 'config/a.yml'))

        expect(recorder.rows.keys.map(&:last)).to contain_exactly('lib/a.rb', 'lib/b.rb')
      end

      it 'does not look at the call stack for skipped files' do
        expect(recorder).not_to receive(:caller_locations)
        recorder.record('read', File.join(root, 'tmp/a.json'))
      end
    end

    it 'ignores files outside the root' do
      recorder.record('read', '/etc/hosts')

      expect(recorder.rows).to be_empty
    end

    it 'does not treat a sibling directory with the same prefix as inside the root' do
      recorder.record('read', "#{root}-other/config.yml")

      expect(recorder.rows).to be_empty
    end

    it 'ignores Ruby files' do
      recorder.record('read', File.join(root, 'app/models/user.rb'))

      expect(recorder.rows).to be_empty
    end

    it 'ignores non-path arguments such as file descriptors' do
      recorder.record('read', 3)

      expect(recorder.rows).to be_empty
    end

    %w[
      tmp/a.json log/test.log node_modules/a/b.json vendor/a.yml .git/config file_reads/a.tsv rspec/a.json
      knapsack/report-master.json
    ].each do |path|
      it "ignores #{path}" do
        recorder.record('read', File.join(root, path))

        expect(recorder.rows).to be_empty
      end
    end

    it 'drops the row instead of raising when resolving the path fails' do
      recorder
      allow(File).to receive(:expand_path).and_raise(ArgumentError)

      expect { recorder.record('read', 'config/settings.yml') }.not_to raise_error
      expect(recorder.rows).to be_empty
    end

    it 'does not record reads made while it is already recording' do
      Thread.current.thread_variable_set(:tooling_file_reads_active, true)
      recorder.record('read', File.join(root, 'config/settings.yml'))
      Thread.current.thread_variable_set(:tooling_file_reads_active, false)

      expect(recorder.rows).to be_empty
    end
  end

  describe '#to_tsv and .parse_tsv' do
    it 'round-trips the rows' do
      recorder.scope = 'spec/foo_spec.rb'
      recorder.record('read', File.join(root, 'config/a.yml'))
      recorder.record('glob', File.join(root, 'config/*.yml'))

      expect(recorder.to_tsv).to eq(
        "config/a.yml\tspec/foo_spec.rb\tread\t\nconfig/*.yml\tspec/foo_spec.rb\tglob\t\n"
      )
      expect(described_class.parse_tsv(recorder.to_tsv)).to eq(recorder.rows)
    end
  end

  describe '#reset! and #merge!' do
    it 'clears the rows and merges others in' do
      recorder.record('read', File.join(root, 'config/a.yml'))
      recorder.reset!

      expect(recorder.rows).to be_empty

      other_rows = { ['config/b.yml', 'boot', 'read', ''] => true }
      recorder.merge!(other_rows)

      expect(recorder.rows.keys).to eq([['config/b.yml', 'boot', 'read', '']])
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DependencyManagement::SecurityUpdate::BatchDescription, feature_category: :dependency_management do
  using RSpec::Parameterized::TableSyntax

  describe DependencyManagement::SecurityUpdate::BatchDescription::Row do
    describe '#updated?' do
      where(:to, :failure_reason, :updated) do
        '1.6.1' | nil      | true
        nil     | nil      | false
        ''      | nil      | false
        '1.6.1' | 'failed' | false
      end

      with_them do
        it { expect(described_class.new(to: to, failure_reason: failure_reason).updated?).to be(updated) }
      end
    end

    describe '#reproposal?' do
      def closed(version: '1.16.3', closed_at: Time.utc(2026, 10, 20), reference: '!12')
        DependencyManagement::SecurityUpdate::BatchDescription::ClosedEarlier.new(version: version,
          merge_request_reference: reference, closed_at: closed_at)
      end

      it 'is true for an earlier proposal with a version, a closing date and a reference' do
        expect(described_class.new(closed_earlier: closed).reproposal?).to be(true)
      end

      it 'is false without an earlier proposal, its version, its closing date or its reference',
        :aggregate_failures do
        expect(described_class.new.reproposal?).to be(false)
        expect(described_class.new(closed_earlier: closed(version: nil)).reproposal?).to be(false)
        expect(described_class.new(closed_earlier: closed(closed_at: nil)).reproposal?).to be(false)
        expect(described_class.new(closed_earlier: closed(reference: '')).reproposal?).to be(false)
      end
    end

    describe '#closed_version_explained?' do
      def closed(version: '1.16.3', closed_at: Time.utc(2026, 10, 20), reference: '!12')
        DependencyManagement::SecurityUpdate::BatchDescription::ClosedEarlier.new(version: version,
          merge_request_reference: reference, closed_at: closed_at)
      end

      it 'is true for a closed version with a version, a closing date and a reference' do
        expect(described_class.new(closed_version: closed).closed_version_explained?).to be(true)
      end

      it 'is false without a closed version, its version, its closing date or its reference', :aggregate_failures do
        expect(described_class.new.closed_version_explained?).to be(false)
        expect(described_class.new(closed_version: closed(version: nil)).closed_version_explained?).to be(false)
        expect(described_class.new(closed_version: closed(closed_at: nil)).closed_version_explained?).to be(false)
        expect(described_class.new(closed_version: closed(reference: '')).closed_version_explained?).to be(false)
      end
    end

    describe '#update_type' do
      where(:from, :to, :type) do
        '1.6.0'    | '1.16.3'     | 'minor'
        '1.6.0'    | '1.6.1'      | 'patch'
        '1.6.0'    | '2.0.0'      | 'major'
        '7.1.3.2'  | '7.1.3.3'    | 'patch'
        '4.2.0.1'  | '4.3.0.0'    | 'minor'
        '2.13.2.1' | '2.14.0-rc1' | nil
        '1.6.0'    | nil          | nil
        'a1b2c3d'  | 'e4f5a6b'    | nil
      end

      with_them do
        it { expect(described_class.new(from: from, to: to).update_type).to eq(type) }
      end
    end
  end

  describe '.render' do
    let(:vulnerability) do
      described_class::Vulnerability.new(severity: 'critical', url: 'https://gitlab.example.com/v/551')
    end

    let(:closed) do
      described_class::ClosedEarlier.new(version: '1.16.3', merge_request_reference: '!12',
        closed_at: Time.utc(2026, 10, 20))
    end

    let(:rows) do
      [
        described_class::Row.new(package: 'smallvec', from: '1.6.0', to: '1.6.1', vulnerabilities: [vulnerability],
          closed_earlier: closed),
        described_class::Row.new(package: 'yaml|rust', from: '0.4.0', to: nil, vulnerabilities: [vulnerability],
          failure_reason: 'RuntimeError: Dependency not vulnerable!'),
        described_class::Row.new(package: 'regex', from: '', to: '', vulnerabilities: nil),
        described_class::Row.new(package: 'semver', from: '0.9.0', to: nil, vulnerabilities: [vulnerability],
          failure_reason: 'Dependabot::DependencyFileNotResolvable: semver >= 1 is incompatible with smallvec',
          failure_stage: 'file_update', kept_dependency: 'smallvec')
      ]
    end

    let(:files) { [DependencyManagement::SecurityUpdate::OutputParser::UpdatedFile.new(path: 'Cargo.lock')] }

    subject(:markdown) { described_class.render(lockfile_path: 'Cargo.lock', rows: rows, updated_files: files) }

    it 'renders one table row per dependency with the plain-language reason', :aggregate_failures do
      expect(markdown).to include('| Package | From | To | Type | Vulns | Status |')
      expect(markdown).to include(
        '| `smallvec` | `1.6.0` | `1.6.1` | patch | [critical](https://gitlab.example.com/v/551) | Updated |'
      )
      expect(markdown).to include(
        '| `yaml\\|rust` | `0.4.0` | - | - | [critical](https://gitlab.example.com/v/551) | ' \
          'Failed: The installed version is no longer affected by the advisory. |'
      )
    end

    it 'names the updated dependency a failed row conflicted with' do
      expect(markdown).to include(
        '| `semver` | `0.9.0` | - | - | [critical](https://gitlab.example.com/v/551) | ' \
          'Failed: Could not be updated together with `smallvec`. |'
      )
    end

    it 'never shows the raw reason', :aggregate_failures do
      expect(markdown).not_to include('Dependency not vulnerable!')
      expect(markdown).not_to include('is incompatible with')
    end

    it 'shows a row with blank versions and no failure as not updated, with no vulnerabilities' do
      expect(markdown).to include('| `regex` | - | - | - |  | Not updated |')
    end

    it 'lists the changed files' do
      expect(markdown).to include("- `Cargo.lock`\n")
    end

    it 'names the lockfile and the earlier closed proposal', :aggregate_failures do
      expect(markdown).to include('vulnerabilities in `Cargo.lock`, in one commit.')
      expect(markdown).to include('`smallvec`: An earlier proposal at `1.16.3` was closed on 2026-10-20 in !12.')
    end

    context 'with a dependency updated to a version a maintainer closed' do
      let(:rows) do
        [described_class::Row.new(package: 'rake', from: '12.3.2', to: '13.0.1', vulnerabilities: [],
          closed_version: described_class::ClosedEarlier.new(version: '13.0.1', merge_request_reference: '!7',
            closed_at: Time.utc(2026, 11, 2)))]
      end

      it 'marks the row and says when and where the version was closed', :aggregate_failures do
        expect(markdown).to include('| `rake` | `12.3.2` | `13.0.1` | major |  | Updated to a version closed earlier |')
        expect(markdown).to include('`rake`: A maintainer closed a proposal at `13.0.1` on 2026-11-02 in !7. ' \
          'The updater proposed the same version again, so this commit still updates it.')
      end

      it 'still marks the row when the closing merge request is unknown', :aggregate_failures do
        rows.first.closed_version.merge_request_reference = nil

        expect(markdown).to include('| Updated to a version closed earlier |')
        expect(markdown).not_to include('A maintainer closed a proposal')
      end
    end

    it 'leaves out an earlier proposal with no version or closing date' do
      closed = described_class::ClosedEarlier.new(version: nil, merge_request_reference: '!3', closed_at: nil)
      rows = [described_class::Row.new(package: 'regex', from: '1.0.0', to: '1.0.1', closed_earlier: closed)]

      expect(described_class.render(lockfile_path: 'Cargo.lock', rows: rows, updated_files: files))
        .not_to include('An earlier proposal')
    end

    context 'with a batch the updater retried after a resolution failure' do
      let(:resolver_reason) do
        'Dependabot::DependencyFileNotResolvable: confb >= 1.1.0 is incompatible with confa >= 1.1.0 and confc >= 1.1.0'
      end

      let(:yank_reason) do
        'Dependabot::SharedHelpers::HelperSubprocessFailed: error: failed to select a version for the requirement ' \
          '`confshared = ">=1.5, <2.0"` version 1.5.0 is yanked, required by package `confa v1.1.0`'
      end

      def row(package, to: nil, **failure)
        described_class::Row.new(package: package, from: '1.0.0', to: to, vulnerabilities: [vulnerability], **failure)
      end

      it 'names only the kept dependency even when the reason names another updated one' do
        rows = [row('confa', to: '1.1.0'), row('confc', to: '1.1.0'),
          row('confb', failure_reason: resolver_reason, failure_stage: 'file_update', kept_dependency: 'confa')]

        expect(described_class.render(lockfile_path: 'Gemfile.lock', rows: rows, updated_files: files)).to include(
          '| `confb` | `1.0.0` | - | - | [critical](https://gitlab.example.com/v/551) | ' \
            'Failed: Could not be updated together with `confa`. |'
        )
      end

      it 'gives the resolver text to a dependency dropped on its own', :aggregate_failures do
        rows = [row('confa', failure_reason: yank_reason, failure_stage: 'file_update'), row('confc', to: '1.1.0')]
        markdown = described_class.render(lockfile_path: 'Cargo.lock', rows: rows, updated_files: files)

        expect(markdown).to include(
          '| `confc` | `1.0.0` | `1.1.0` | minor | [critical](https://gitlab.example.com/v/551) | Updated |'
        )
        expect(markdown).to include(
          '| `confa` | `1.0.0` | - | - | [critical](https://gitlab.example.com/v/551) | ' \
            'Failed: The package manager could not resolve the dependencies with this update. |'
        )
      end

      it 'gives every row the resolver text when the retry also fails' do
        rows = %w[confa confb confd].map do |name|
          row(name, failure_reason: resolver_reason, failure_stage: 'file_update')
        end
        markdown = described_class.render(lockfile_path: 'Gemfile.lock', rows: rows, updated_files: files)

        expect(markdown.scan('Failed: The package manager could not resolve the dependencies with this update.').size)
          .to eq(3)
      end

      it "gives the reason's sentence when the kept name matches no updated row", :aggregate_failures do
        rows = [row('rack', to: '6.0.1'),
          row('confb', failure_reason: resolver_reason, failure_stage: 'file_update', kept_dependency: 'PyYAML')]
        markdown = described_class.render(lockfile_path: 'Gemfile.lock', rows: rows, updated_files: files)
        confb_row = markdown.each_line(chomp: true).find { |line| line.start_with?('| `confb` |') }

        expect(confb_row).to end_with(
          '| Failed: The package manager could not resolve the dependencies with this update. |'
        )
        expect(markdown).not_to include('PyYAML')
      end

      it "gives the reason's sentence when the kept name matches a row that was not updated" do
        rows = [row('confa', failure_reason: resolver_reason, failure_stage: 'file_update'),
          row('confb', failure_reason: resolver_reason, failure_stage: 'file_update', kept_dependency: 'confa')]
        confb_row = described_class.render(lockfile_path: 'Gemfile.lock', rows: rows, updated_files: files)
          .each_line(chomp: true).find { |line| line.start_with?('| `confb` |') }

        expect(confb_row).to end_with(
          '| Failed: The package manager could not resolve the dependencies with this update. |'
        )
      end

      context 'with the spelling of the kept dependency' do
        where(:packages, :kept_dependency, :cell) do
          %w[pyyaml]        | 'PyYAML' | '`pyyaml`'
          %w[pyyaml]        | 'pyyaml' | '`pyyaml`'
          %w[PyYAML pyyaml] | 'pyyaml' | '`pyyaml`'
          %w[PyYAML pyyaml] | 'PYYAML' | '`PyYAML`'
        end

        with_them do
          it "prints the spelling of the row it matches and leaves the caller's row as is", :aggregate_failures do
            confb = row('confb', failure_reason: resolver_reason, failure_stage: 'file_update',
              kept_dependency: kept_dependency)
            rows = packages.map { |name| row(name, to: '6.0.1') } << confb
            markdown = described_class.render(lockfile_path: 'Gemfile.lock', rows: rows, updated_files: files)

            expect(markdown).to include("| Failed: Could not be updated together with #{cell}. |")
            expect(confb.kept_dependency).to eq(kept_dependency)
          end
        end
      end

      context 'with a hostile kept dependency name that matches an updated row' do
        let(:confb_row) do
          failed = { failure_reason: resolver_reason, failure_stage: 'file_update', kept_dependency: kept_dependency }
          rows = [row(kept_dependency, to: '1.1.0'), row('confb', **failed)]

          described_class.render(lockfile_path: 'Gemfile.lock', rows: rows, updated_files: files)
            .each_line(chomp: true).find { |line| line.start_with?('| `confb` |') }
        end

        where(:kept_dependency, :cell) do
          '[x](https://evil.example)'        | '`[x](https://evil.example)`'
          '![x](https://evil.example/x.png)' | '`![x](https://evil.example/x.png)`'
          '<img src=x onerror=alert(1)>'     | '`&lt;img src=x onerror=alert(1)&gt;`'
          '@root'                            | '`@root`'
          '#1 ~"type::bug" %19.7'            | '`#1 ~&quot;type::bug&quot; %19.7`'
          "x\n\n## Injected"                 | '`x ## Injected`'
          'a|b`c'                            | '``a\\|b`c``'
          'a\\|b'                            | '`a\\|b`'
          'a\\\\|b'                          | '`a\\|b`'
          'a\\\\\\|b'                        | '`a\\|b`'
        end

        with_them do
          it 'prints the name as code in the Status cell of a six-cell row', :aggregate_failures do
            expect(confb_row).to end_with("| Failed: Could not be updated together with #{cell}. |")
            # A pipe ends a cell unless an odd number of backslashes precede it.
            expect(confb_row.split(/(?<!\\)(?:\\\\)*\|/)[1..].size).to eq(6)
          end
        end
      end

      context 'with a hostile kept dependency name that matches no row' do
        where(kept_dependency: ['[x](https://evil.example)', '@root', '<img src=x onerror=alert(1)>', "conf\u0000a"])

        with_them do
          it "gives the reason's sentence in a six-cell row and leaves the name out", :aggregate_failures do
            failed = { failure_reason: resolver_reason, failure_stage: 'file_update', kept_dependency: kept_dependency }
            rows = [row('confa', to: '1.1.0'), row('confb', **failed)]
            markdown = described_class.render(lockfile_path: 'Gemfile.lock', rows: rows, updated_files: files)
            confb_row = markdown.each_line(chomp: true).find { |line| line.start_with?('| `confb` |') }

            expect(confb_row).to end_with(
              '| Failed: The package manager could not resolve the dependencies with this update. |'
            )
            expect(confb_row.split(/(?<!\\)(?:\\\\)*\|/)[1..].size).to eq(6)
            expect(markdown).not_to include(kept_dependency)
          end
        end
      end
    end
  end
end

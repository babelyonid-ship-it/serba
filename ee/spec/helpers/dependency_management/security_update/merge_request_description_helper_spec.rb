# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DependencyManagement::SecurityUpdate::MergeRequestDescriptionHelper, feature_category: :dependency_management do
  using RSpec::Parameterized::TableSyntax

  describe '#code_span' do
    it 'wraps plain text in a single-backtick code span' do
      expect(helper.code_span('My title 1')).to eq('`My title 1`')
    end

    it 'widens the fence so embedded backticks cannot break out' do
      expect(helper.code_span('a`b``c')).to eq('```a`b``c```')
    end

    it 'pads with a space when the value starts or ends with a backtick' do
      expect(helper.code_span('`x`')).to eq('`` `x` ``')
    end

    it 'collapses whitespace so a newline cannot break out of the span' do
      expect(helper.code_span("x\n\n## Injected Heading")).to eq('`x ## Injected Heading`')
    end

    it 'caps over-long backtick runs so the fence stays well below the renderer limit' do
      out = helper.code_span("x#{'`' * 100}y")

      expect(out.scan(/`+/).map(&:length).max).to be <= described_class::MAX_BACKTICK_RUN + 1
    end
  end

  describe '#table_cell' do
    where(:text, :cell) do
      'a|b'     | '`a\\|b`'
      'a\\|b'   | '`a\\|b`'
      'a\\\\|b' | '`a\\|b`'
    end

    with_them do
      it { expect(helper.table_cell(text)).to eq(cell) }
    end
  end

  describe '#vulnerability_links' do
    it 'links each vulnerability by its severity' do
      vulnerability = DependencyManagement::SecurityUpdate::BatchDescription::Vulnerability
      vulnerabilities = [
        vulnerability.new(severity: 'critical', url: '/v/1'),
        vulnerability.new(severity: 'high', url: '/v/2')
      ]

      expect(helper.vulnerability_links(vulnerabilities)).to eq('[critical](/v/1), [high](/v/2)')
    end

    it 'is empty without vulnerabilities' do
      expect(helper.vulnerability_links(nil)).to eq('')
    end

    it 'links a single vulnerability passed without an array' do
      vulnerability = DependencyManagement::SecurityUpdate::BatchDescription::Vulnerability.new(severity: 'high',
        url: '/v/2')

      expect(helper.vulnerability_links(vulnerability)).to eq('[high](/v/2)')
    end
  end

  describe '#failure_text' do
    let(:texts) do
      {
        kept: 'Could not be updated together with `confa`.',
        escaped: 'Could not be updated together with ``a\\|b`c``.',
        resolver: 'The package manager could not resolve the dependencies with this update.',
        registry: 'A private package registry did not respond in time.',
        stale: 'The installed version is no longer affected by the advisory.',
        generic: 'The update could not be completed. The workload job log has the details.'
      }
    end

    where(:reason, :stage, :kept, :text) do
      'Dependabot::DependencyFileNotResolvable: x is incompatible with y' | 'file_update'  | 'confa' | :kept
      'Dependabot::PrivateSourceTimedOut: registry.example.com'           | 'file_update'  | 'confa' | :kept
      'Dependabot::DependencyFileNotResolvable: x is incompatible with y' | 'file_update'  | 'a|b`c' | :escaped
      'Dependabot::DependencyFileNotResolvable: x is incompatible with y' | 'file_update'  | nil     | :resolver
      'Dependabot::DependencyFileNotResolvable: x is incompatible with y' | 'file_update'  | ''      | :resolver
      'Dependabot::PrivateSourceTimedOut: registry.example.com'           | 'update_check' | 'confa' | :registry
      'Dependabot::PrivateSourceTimedOut: registry.example.com'           | 'update_check' | nil     | :registry
      'RuntimeError: Dependency not vulnerable!'                          | 'file_update'  | nil     | :stale
      'Dependabot::SharedHelpers::HelperSubprocessFailed: exit 101'       | 'file_update'  | nil     | :generic
    end

    with_them do
      it { expect(helper.failure_text(reason, stage: stage, kept_dependency: kept)).to eq(texts.fetch(text)) }
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::DependencyFirewallPolicies::PackageVersionRule, feature_category: :dependency_firewall do
  let(:denied_rule) do
    {
      type: "package_version",
      denied: [{ name: 'lodash', version: '4.17.20' }]
    }
  end

  let(:lodash_denied) do
    { action: :denied, reason: :evaluation, details: { denied_by: { name: 'lodash', version: '4.17.20' } } }
  end

  let(:license_rule) do
    {
      type: "license",
      denied: [{ name: 'MIT' }],
      allowed: [],
      exceptions: []
    }
  end

  describe '#evaluate' do
    let(:rule) { denied_rule }
    let(:first_entry_denied) { { action: :denied, reason: :evaluation, details: { denied_by: rule[:denied].first } } }

    subject { described_class.new(rule).evaluate(package) }

    context 'when rule is not a package_version rule' do
      let(:rule) { license_rule }
      let(:package) { { name: 'lodash', purl_type: 'npm', version: '4.17.20' } }

      it { is_expected.to be_nil }
    end

    context 'when the package name and version match the denied entry' do
      let(:package) { { name: 'lodash', purl_type: 'npm', version: '4.17.20' } }

      it { is_expected.to eq(lodash_denied) }
    end

    context 'when the package name matches but the version does not' do
      let(:package) { { name: 'lodash', purl_type: 'npm', version: '4.17.21' } }

      it { is_expected.to eq({ action: :allowed, reason: :evaluation }) }
    end

    context 'when the package name does not match' do
      let(:package) { { name: 'express', purl_type: 'npm', version: '4.17.20' } }

      it { is_expected.to eq({ action: :allowed, reason: :evaluation }) }
    end

    context 'when the package has no version' do
      let(:package) { { name: 'lodash', purl_type: 'npm', version: nil } }

      it { is_expected.to eq({ action: :allowed, reason: :evaluation }) }
    end

    context 'when the package purl_type differs from the rule entry' do
      let(:package) { { name: 'lodash', purl_type: 'pypi', version: '4.17.20' } }

      it { is_expected.to eq(lodash_denied) }
    end

    context 'when the rule has several denied entries' do
      let(:rule) do
        {
          type: "package_version",
          denied: [{ name: 'express', version: '4.0.0' }, { name: 'lodash', version: '4.17.20' }]
        }
      end

      let(:package) { { name: 'lodash', purl_type: 'npm', version: '4.17.20' } }

      it { is_expected.to eq(lodash_denied) }
    end

    context 'when the matching denied entry has a reason and a reference link' do
      let(:rule) do
        {
          type: "package_version",
          denied: [
            { name: 'lodash', version: '4.17.20', reason: 'CVE-123', reference_link: 'https://example.com/CVE-123' }
          ]
        }
      end

      let(:package) { { name: 'lodash', purl_type: 'npm', version: '4.17.20' } }

      it 'returns the reason and the entry without its reference link' do
        is_expected.to eq({
          action: :denied,
          reason: :evaluation,
          details: { reason: 'CVE-123', denied_by: { name: 'lodash', version: '4.17.20', reason: 'CVE-123' } }
        })
      end
    end

    context 'when several denied entries each have their own reason' do
      let(:rule) do
        {
          type: "package_version",
          denied: [
            { name: 'lodash', version: '4.17.20', reason: 'CVE-123' },
            { name: 'redis', version: '4.35.09', reason: 'CVE-321' }
          ]
        }
      end

      let(:package) { { name: 'redis', purl_type: 'npm', version: '4.35.09' } }

      it 'returns the reason and the matching entry' do
        is_expected.to eq({
          action: :denied,
          reason: :evaluation,
          details: { reason: 'CVE-321', denied_by: { name: 'redis', version: '4.35.09', reason: 'CVE-321' } }
        })
      end
    end

    context 'when the version differs from the entry that has a reason' do
      let(:rule) do
        {
          type: "package_version",
          denied: [{ name: 'lodash', version: '4.17.20', reason: 'CVE-123' }]
        }
      end

      let(:package) { { name: 'lodash', purl_type: 'npm', version: '4.17.21' } }

      it { is_expected.to eq({ action: :allowed, reason: :evaluation }) }
    end

    context 'when the rule has no denied entries' do
      let(:rule) { { type: "package_version" } }
      let(:package) { { name: 'lodash', purl_type: 'npm', version: '4.17.20' } }

      it { is_expected.to eq({ action: :allowed, reason: :evaluation }) }
    end

    context 'when the denied entry is a version range' do
      using RSpec::Parameterized::TableSyntax

      let(:rule) { { type: "package_version", denied: [{ name: 'lib', version: range }] } }
      let(:package) { { name: 'lib', purl_type: purl_type, version: version } }

      where(:purl_type, :range, :version, :action) do
        'npm'      | '>=1.0.0 <1.4.2'      | '1.2.3'           | :denied
        'npm'      | '>=1.0.0 <1.4.2'      | '1.4.2'           | :allowed
        'npm'      | '>=1.0.0 <1.4.2'      | '0.9.0'           | :allowed
        'npm'      | '>= 1.0.0  <1.4.2'    | '1.0.0'           | :denied
        'npm'      | '>= 1.0.0  < 1.4.2'   | '1.4.2'           | :allowed
        'npm'      | ">=\t1.0.0 <  1.4.2"  | '1.4.2'           | :allowed
        'npm'      | '=1.2.3'              | '1.2.3'           | :denied
        'npm'      | '=1.2.3'              | '1.2.4'           | :allowed
        'npm'      | '>1.0.0'              | '1.0.0'           | :allowed
        'npm'      | '>1.0.0'              | '1.0.1'           | :denied
        'npm'      | '<=1.4.2'             | '1.4.2'           | :denied
        'npm'      | '<=1.4.2'             | '1.4.3'           | :allowed
        'npm'      | '>=1.0.0 <2.0.0'      | '1.5.0-beta.1'    | :denied
        'npm'      | '>=1.0.0 <2.0.0'      | '2.0.0-rc.1'      | :denied
        'npm'      | '>=1.0.0 <2.0.0'      | '1.0.0-rc.1'      | :allowed
        'npm'      | '>=1.0.0 <2.0.0'      | '1.5.0+build.5'   | :denied
        'pypi'     | '>=1.0 <2.18'         | '2.17.9'          | :denied
        'pypi'     | '>=1.0 <2.18'         | '2.18.0'          | :allowed
        'npm'      | '>=1.0.2, <=1.0.5'    | '1.0.3'           | :denied
        'npm'      | '>=1.0.2,<=1.0.5'     | '1.0.6'           | :allowed
        'npm'      | '>=1.0.2 , <=1.0.5'   | '1.0.1'           | :allowed
        'pypi'     | '>=1.0, <2.18'        | '2.18.0'          | :allowed
        'maven'    | '>=1.0.0,<2.0.0'      | '2.0.0'           | :allowed
        'maven'    | '>=1.0.0 <1.4.2'      | '1.2.3'           | :denied
        'maven'    | '>=1.0.0 <1.4.2'      | '1.0.0-SNAPSHOT'  | :allowed
        'maven'    | '>=1.0.0 <2.0.0'      | '1.5.0.RELEASE'   | :denied
        'maven'    | '=1.0'                | '1.0.0'           | :denied
        'pypi'     | '=1.0'                | '1.0.0'           | :denied
        'nuget'    | '<2.0.0'              | '1.5.0'           | :denied
        'gem'      | '>1.0.0 <=1.4.2'      | '1.4.2'           | :denied
        'gem'      | '<v3.0.0'             | '2.0.0'           | :denied
        'gem'      | '<v3.0.0'             | '3.1.0'           | :allowed
        'golang'   | '>=v1.2.0 <v2.0.0'    | 'v1.5.0'          | :denied
        'golang'   | '>=v1.2.0 <v2.0.0'    | 'v2.1.0'          | :allowed
        'composer' | '<2.0.0'              | '1.0.0'           | :denied
        'composer' | '<2.0.0'              | '2.0.0'           | :allowed
      end

      with_them do
        it { is_expected.to include(action: action, reason: :evaluation) }
      end
    end

    context 'when the denied entry is a version wildcard' do
      using RSpec::Parameterized::TableSyntax

      let(:rule) { { type: "package_version", denied: [{ name: 'lib', version: wildcard }] } }
      let(:package) { { name: 'lib', purl_type: purl_type, version: version } }

      where(:purl_type, :wildcard, :version, :action) do
        'npm'     | '*'     | '4.17.20'                            | :denied
        'npm'     | '*'     | '1.x'                                | :denied
        'npm'     | '1.*'   | '1'                                  | :denied
        'npm'     | '1.*'   | '1.0.0'                              | :denied
        'npm'     | '1.*'   | '1.2.3'                              | :denied
        'npm'     | '1.*'   | '1.0.0-beta'                         | :denied
        'npm'     | '1.*'   | '10.0.0'                             | :allowed
        'npm'     | '1.*'   | '2.0.0'                              | :allowed
        'npm'     | '1.3.*' | '1.3'                                | :denied
        'npm'     | '1.3.*' | '1.3.5-rc1'                          | :denied
        'npm'     | '1.3.*' | '1.30.0'                             | :allowed
        'npm'     | '1.3.*' | '1.3-rc1'                            | :allowed
        'maven'   | '1.*'   | '1.5.0.RELEASE'                      | :denied
        'pypi'    | '1.3.*' | '1.3rc1'                             | :allowed
        'golang'  | '1.*'   | 'v1.2.3'                             | :denied
        'golang'  | '1.*'   | 'v10.0.0'                            | :allowed
        'golang'  | 'v1.*'  | 'v1.2.3'                             | :denied
        'golang'  | 'v1.*'  | '1.2.3'                              | :denied
        'golang'  | '1.*'   | 'v1.0.0+incompatible'                | :denied
        'golang'  | '0.*'   | 'v0.0.0-20210101000000-abcdef123456' | :denied
        'npm'     | '1.*'   | 'vendor-1.0.0'                       | :allowed
        'generic' | '1.*'   | '1.2.3'                              | :denied
      end

      with_them do
        it { is_expected.to include(action: action, reason: :evaluation) }
      end

      context 'when the package has no version' do
        let(:purl_type) { 'npm' }

        where(:wildcard, :version, :action) do
          '*'   | nil | :denied
          '*'   | ''  | :denied
          '1.*' | nil | :allowed
          '1.*' | ''  | :allowed
        end

        with_them do
          it { is_expected.to include(action: action, reason: :evaluation) }
        end
      end

      context 'when the package version is not concrete' do
        let(:purl_type) { 'npm' }
        let(:wildcard) { '2.*' }

        where(:version) { ['1.x', '1.*', '1.0.0 2.0.0', '1.0.0,2.0.0'] }

        with_them do
          it 'fails closed' do
            is_expected.to eq(first_entry_denied)
          end
        end
      end

      context 'when a stored wildcard entry is malformed' do
        let(:purl_type) { 'npm' }
        let(:version) { '9.9.9' }

        where(:wildcard) { ['1.*.3', '1.3*', '*.3', '1..*', '1.x.*', '**', '.*', 'v*', 'vendor.*', ' 1.*', '>=1.*'] }

        with_them do
          it 'fails closed' do
            is_expected.to eq(first_entry_denied)
          end
        end
      end
    end

    context 'when an exact Maven version is newer than the denied entry' do
      let(:rule) { { type: "package_version", denied: [{ name: 'lib', version: '1.2.3' }] } }
      let(:package) { { name: 'lib', purl_type: 'maven', version: '1.4.2' } }

      it 'does not treat the entry as a minimum version' do
        is_expected.to eq({ action: :allowed, reason: :evaluation })
      end
    end

    context 'when several entries name the same package' do
      using RSpec::Parameterized::TableSyntax

      let(:rule) { { type: "package_version", denied: entries } }
      let(:package) { { name: 'lib', purl_type: 'npm', version: version } }

      where(:entries, :version, :action) do
        [{ name: 'lib', version: '<1.0.0' }, { name: 'lib', version: '>=2.0.0' }] | '0.5.0' | :denied
        [{ name: 'lib', version: '<1.0.0' }, { name: 'lib', version: '>=2.0.0' }] | '1.5.0' | :allowed
        [{ name: 'lib', version: '<1.0.0' }, { name: 'lib', version: '>=2.0.0' }] | '2.1.0' | :denied
        [{ name: 'lib', version: '1.5.0' }, { name: 'lib', version: '>=2.0.0' }]  | '1.5.0' | :denied
        [{ name: 'lib', version: '1.5.0' }, { name: 'lib', version: '>=2.0.0' }]  | '1.6.0' | :allowed
        [{ name: 'lib', version: '1.5.0' }, { name: 'lib', version: '>=2.0.0' }]  | '2.0.0' | :denied
        [{ name: 'lib', version: '<1.0.0' }, { name: 'lib', version: '2.*' }]     | '2.5.0' | :denied
        [{ name: 'lib', version: '<1.0.0' }, { name: 'lib', version: '2.*' }]     | '3.0.0' | :allowed
      end

      with_them do
        it { is_expected.to include(action: action, reason: :evaluation) }
      end
    end

    context 'when a stored wildcard range is checked against a Maven package' do
      let(:rule) { { type: "package_version", denied: [{ name: 'lib', version: '=1.x' }] } }
      let(:package) { { name: 'lib', purl_type: 'maven', version: '1.5.0' } }

      it 'fails closed' do
        is_expected.to eq(first_entry_denied)
      end
    end

    context 'when a stored range can never match' do
      let(:rule) { { type: "package_version", denied: [{ name: 'lib', version: '>2.0.0 <1.0.0' }] } }
      let(:package) { { name: 'lib', purl_type: 'npm', version: '1.5.0' } }

      it { is_expected.to eq({ action: :allowed, reason: :evaluation }) }
    end

    context 'when a range entry names a different package' do
      let(:rule) { { type: "package_version", denied: [{ name: 'lodash', version: '>=1.0.0' }] } }
      let(:package) { { name: 'express', purl_type: 'npm', version: '4.17.20' } }

      it { is_expected.to eq({ action: :allowed, reason: :evaluation }) }
    end

    context 'when a range entry has a reason' do
      let(:rule) do
        { type: "package_version", denied: [{ name: 'lodash', version: '<4.17.21', reason: 'CVE-123' }] }
      end

      let(:package) { { name: 'lodash', purl_type: 'npm', version: '4.17.20' } }

      it 'names the range entry' do
        is_expected.to eq({
          action: :denied,
          reason: :evaluation,
          details: { reason: 'CVE-123', denied_by: { name: 'lodash', version: '<4.17.21', reason: 'CVE-123' } }
        })
      end
    end

    context 'when the package version cannot be compared with a range entry' do
      let(:rule) { { type: "package_version", denied: [{ name: 'lib', version: '<3.0.0' }] } }

      context 'when the version is invalid for the package type' do
        let(:package) { { name: 'lib', purl_type: 'npm', version: '2.0.0.RELEASE' } }

        it 'fails closed' do
          is_expected.to eq(first_entry_denied)
        end
      end

      context 'when the package type has no version ordering' do
        let(:package) { { name: 'lib', purl_type: 'generic', version: '1.0.0' } }

        it 'fails closed' do
          is_expected.to eq(first_entry_denied)
        end
      end

      context 'when the version is a wildcard' do
        using RSpec::Parameterized::TableSyntax

        let(:rule) { { type: "package_version", denied: [{ name: 'lib', version: range }] } }
        let(:package) { { name: 'lib', purl_type: purl_type, version: version } }

        where(:purl_type, :range, :version) do
          'npm'    | '>=4.0.0 <4.17.21' | '4.17.x'
          'npm'    | '>=4.0.0 <4.17.21' | '4.x'
          'npm'    | '>=4.0.0 <4.17.21' | '.x'
          'pypi'   | '<2.18'            | '2.x'
          'golang' | '>=v1.0.0'         | 'v1.x'
        end

        with_them do
          it 'fails closed' do
            is_expected.to eq(first_entry_denied)
          end
        end
      end

      context 'when the version contains a constraint' do
        let(:rule) { { type: "package_version", denied: [{ name: 'lib', version: '>=1.0.0 <2.0.0' }] } }
        let(:package) { { name: 'lib', purl_type: 'npm', version: '1.5.0 >99.0.0' } }

        it 'fails closed' do
          is_expected.to eq(first_entry_denied)
        end
      end

      context 'when the package has no version' do
        using RSpec::Parameterized::TableSyntax

        let(:package) { { name: 'lib', purl_type: 'npm', version: version } }

        where(:version) { [nil, ''] }

        with_them do
          it { is_expected.to eq({ action: :allowed, reason: :evaluation }) }
        end
      end
    end

    context 'when a stored range entry is malformed' do
      using RSpec::Parameterized::TableSyntax

      let(:rule) { { type: "package_version", denied: [{ name: 'lib', version: range }] } }
      let(:package) { { name: 'lib', purl_type: 'npm', version: '1.6.0' } }

      where(:range) do
        ['<=', '==', '>=1.0.0 !=1.5.0', '>=1.0.0 && <1.5.0', '>=1.0.0 ||', '<1.0.0 || >=1.5.0',
          '=1.x', '>=1.X.0 <2.0.0', '=x', '>=1.0.0,', '>=1.0.0,,<1.5.0', '=1.x,<2.0.0']
      end

      with_them do
        it 'fails closed' do
          is_expected.to eq(first_entry_denied)
        end
      end
    end

    context 'with allowed entries' do
      let(:rule) do
        {
          type: 'package_version',
          denied: [{ name: 'lodash', version: '4.17.20' }],
          allowed: [{ name: 'lodash', version: '4.17.21' }]
        }
      end

      context 'when the version is denied' do
        let(:package) { { name: 'lodash', purl_type: 'npm', version: '4.17.20' } }

        it { is_expected.to eq(lodash_denied) }
      end

      context 'when the version is only allowed' do
        let(:package) { { name: 'lodash', purl_type: 'npm', version: '4.17.21' } }

        it { is_expected.to eq({ action: :allowed, reason: :evaluation }) }
      end
    end

    context 'when the denied entry has exceptions' do
      using RSpec::Parameterized::TableSyntax

      let(:rule) do
        { type: 'package_version', denied: [{ name: 'lodash', version: entry_version, exceptions: ['4.17.21'] }] }
      end

      let(:package) { { name: 'lodash', purl_type: 'npm', version: package_version } }

      where(:entry_version, :package_version, :action) do
        '4.*'             | '4.17.21'  | :allowed
        '4.*'             | '4.17.20'  | :denied
        '>=4.0.0 <5.0.0'  | '4.17.21'  | :allowed
        '>=4.0.0 <5.0.0'  | '4.17.20'  | :denied
        '4.17.21'         | '4.17.21'  | :allowed
        '4.*'             | 'v4.17.21' | :allowed
        '4.*'             | 'v4.17.20' | :denied
      end

      with_them do
        it { is_expected.to include(action: action, reason: :evaluation) }
      end
    end

    context 'when the exception has a leading v and the package version does not' do
      let(:rule) do
        { type: 'package_version', denied: [{ name: 'lodash', version: '4.*', exceptions: ['v4.17.21'] }] }
      end

      let(:package) { { name: 'lodash', purl_type: 'npm', version: '4.17.21' } }

      it { is_expected.to eq({ action: :allowed, reason: :evaluation }) }
    end

    context 'when the exception is written differently from the package version' do
      using RSpec::Parameterized::TableSyntax

      let(:rule) do
        { type: 'package_version', denied: [{ name: 'lib', version: entry_version, exceptions: [exception] }] }
      end

      let(:package) { { name: 'lib', purl_type: purl_type, version: package_version } }

      where(:purl_type, :entry_version, :exception, :package_version, :action) do
        'pypi'     | '>=4.0.0 <5.0.0' | '4.17.21'       | '4.17.21.0'     | :denied
        'pypi'     | '*'              | '1.0rc1'        | '1.0RC1'        | :denied
        'maven'    | '2.*'            | '2.9.1'         | '2.9.1.0'       | :denied
        'maven'    | '2.*'            | '2.9.1'         | '2.9.1-ga'      | :denied
        'npm'      | '2.*'            | '2.9.1'         | '2.9.1+build'   | :denied
        'npm'      | '*'              | '4.17.21'       | 'not-a-version' | :denied
        'generic'  | '1.*'            | '1.5'           | '1.5.0'         | :denied
        'generic'  | '1.*'            | '1.5'           | '1.5'           | :allowed
        'composer' | '4.*'            | '4.17.21'       | '4.x-dev'       | :denied
        'composer' | '*'              | '2.x-dev'       | '2.5.0'         | :denied
        'pypi'     | '*'              | '1.0.5'         | '1.0x'          | :denied
        'composer' | '*'              | '1.0.5'         | '1.0.*'         | :denied
        'npm'      | '*'              | 'not-a-version' | '4.17.21'       | :denied
        'pypi'     | '*'              | '4.17.21'       | '4.17.21.*'     | :denied
        'composer' | '*'              | '1.0.5'         | '1.0.5.*'       | :denied
        'npm'      | '*'              | '1.0.0-next.5'  | 'v1.0.0-next.5' | :allowed
      end

      with_them do
        it { is_expected.to include(action: action, reason: :evaluation) }
      end
    end

    context 'when an excepted version is denied by another entry' do
      let(:rule) do
        {
          type: 'package_version',
          denied: [
            { name: 'lodash', version: '4.*', exceptions: ['4.17.21'] },
            { name: 'lodash', version: '4.17.21', reason: 'Still bad' }
          ]
        }
      end

      let(:package) { { name: 'lodash', purl_type: 'npm', version: '4.17.21' } }

      it 'denies the version and names the entry that denied it' do
        is_expected.to eq(
          action: :denied,
          reason: :evaluation,
          details: { reason: 'Still bad', denied_by: { name: 'lodash', version: '4.17.21', reason: 'Still bad' } }
        )
      end
    end
  end

  describe '#allowed_entry' do
    let(:allowed) { [{ name: 'lodash', version: '4.17.21', reason: 'Approved' }] }
    let(:rule) { { type: 'package_version', allowed: allowed } }
    let(:package) { { name: 'lodash', purl_type: 'npm', version: '4.17.21' } }

    subject { described_class.new(rule).allowed_entry(package) }

    it { is_expected.to eq({ name: 'lodash', version: '4.17.21', reason: 'Approved' }) }

    context 'when the rule is not a package_version rule' do
      let(:rule) { license_rule }

      it { is_expected.to be_nil }
    end

    context 'when the version does not match' do
      let(:package) { { name: 'lodash', purl_type: 'npm', version: '4.17.20' } }

      it { is_expected.to be_nil }
    end

    context 'when the name does not match' do
      let(:package) { { name: 'lodash-es', purl_type: 'npm', version: '4.17.21' } }

      it { is_expected.to be_nil }
    end

    context 'when the rule has only denied entries' do
      let(:rule) { { type: 'package_version', denied: [{ name: 'lodash', version: '4.17.21' }] } }

      it { is_expected.to be_nil }
    end

    context 'when the package has no version' do
      let(:allowed) { [{ name: 'lodash', version: '>=4.17.0 <5.0.0' }] }
      let(:package) { { name: 'lodash', purl_type: 'npm', version: nil } }

      it { is_expected.to be_nil }
    end

    context 'when the allowed entry is a range containing the version' do
      let(:allowed) { [{ name: 'lodash', version: '>=4.17.0 <5.0.0' }] }

      it { is_expected.to eq({ name: 'lodash', version: '>=4.17.0 <5.0.0' }) }
    end

    context 'when the version cannot be compared with an allowed range' do
      using RSpec::Parameterized::TableSyntax

      where(:entry_version, :package_version) do
        '>=4.17.0 <5.0.0' | '4.x'
        '>=1.x'           | '4.17.21'
        '>=4.17.0 ||'     | '4.17.21'
      end

      with_them do
        let(:allowed) { [{ name: 'lodash', version: entry_version }] }
        let(:package) { { name: 'lodash', purl_type: 'npm', version: package_version } }

        it 'fails closed and matches nothing' do
          is_expected.to be_nil
        end
      end
    end

    context 'when the allowed entry is a wildcard' do
      using RSpec::Parameterized::TableSyntax

      where(:entry_version, :package_version, :matches) do
        '*'      | '4.17.21'  | true
        '4.*'    | '4.17.21'  | true
        '4.17.*' | 'v4.17.21' | true
        '4.*'    | '5.0.0'    | false
        '4.*'    | '4.x'      | false
        '4.*.21' | '4.17.21'  | false
      end

      with_them do
        let(:allowed) { [{ name: 'lodash', version: entry_version }] }
        let(:package) { { name: 'lodash', purl_type: 'npm', version: package_version } }

        it { is_expected.to(matches ? eq({ name: 'lodash', version: entry_version }) : be_nil) }
      end
    end

    context 'when the allowed entry has exceptions' do
      using RSpec::Parameterized::TableSyntax

      let(:entry) { { name: 'lodash', version: entry_version, exceptions: ['4.17.20'] } }
      let(:allowed) { [entry] }
      let(:package) { { name: 'lodash', purl_type: 'npm', version: package_version } }

      where(:entry_version, :package_version, :matches) do
        '4.*'            | '4.17.21' | true
        '4.*'            | '4.17.20' | false
        '>=4.0.0 <5.0.0' | '4.17.21'  | true
        '>=4.0.0 <5.0.0' | '4.17.20'  | false
        '4.*'            | 'v4.17.20' | false
      end

      with_them do
        it { is_expected.to(matches ? eq(entry) : be_nil) }
      end
    end

    context 'when the exception is written differently from the package version' do
      using RSpec::Parameterized::TableSyntax

      let(:entry) { { name: 'lib', version: entry_version, exceptions: [exception] } }
      let(:allowed) { [entry] }
      let(:package) { { name: 'lib', purl_type: purl_type, version: package_version } }

      where(:purl_type, :entry_version, :exception, :package_version, :matches) do
        'pypi'     | '>=4.0.0 <5.0.0' | '4.17.20'       | '4.17.20.0'     | false
        'pypi'     | '*'              | '1.0rc1'        | '1.0RC1'        | false
        'npm'      | '*'              | '4.17.20'       | 'not-a-version' | false
        'npm'      | '*'              | '4.17.20'       | '4.17.21'       | true
        'generic'  | '1.*'            | '1.5'           | '1.2'           | true
        'composer' | '*'              | '4.17.20'       | '4.x-dev'       | true
        'npm'      | '*'              | 'not-a-version' | '4.17.21'       | true
        'npm'      | '*'              | '1.0.0-next.5'  | '2.0.0'         | true
        'npm'      | '*'              | '1.0.0'         | '2.0.0-next.1'  | true
        'pypi'     | '*'              | '4.17.20'       | '4.17.20.*'     | true
        'npm'      | '*'              | '1.x-dev'       | '2.0.0'         | true
        'composer' | '*'              | '1.x-dev'       | '1.5.0'         | true
        'npm'      | '*'              | '1.0.0'         | '2.0.0-x86'     | true
        'composer' | '*'              | '1.x-dev'       | '1.x-dev'       | false
      end

      with_them do
        it { is_expected.to(matches ? eq(entry) : be_nil) }
      end
    end

    context 'when the allowed entry has no exceptions and the version has an x segment' do
      let(:allowed) { [{ name: 'lib', version: '*' }] }
      let(:package) { { name: 'lib', purl_type: 'composer', version: '4.x-dev' } }

      it { is_expected.to eq({ name: 'lib', version: '*' }) }
    end

    context 'when an unreadable exception comes before one that matches' do
      let(:allowed) { [{ name: 'lib', version: '*', exceptions: ['not-a-version', '4.17.20.0'] }] }
      let(:package) { { name: 'lib', purl_type: 'pypi', version: '4.17.20' } }

      it { is_expected.to be_nil }
    end

    context 'when an excepted version is allowed by another entry' do
      let(:allowed) do
        [
          { name: 'lodash', version: '4.*', exceptions: ['4.17.20'] },
          { name: 'lodash', version: '4.17.20', reason: 'Patched' }
        ]
      end

      let(:package) { { name: 'lodash', purl_type: 'npm', version: '4.17.20' } }

      it { is_expected.to eq({ name: 'lodash', version: '4.17.20', reason: 'Patched' }) }
    end
  end

  describe '.range?' do
    using RSpec::Parameterized::TableSyntax

    where(:version, :range) do
      '4.17.20'        | false
      'v1.2.3'         | false
      '^1.2.0'         | false
      '1.0.0 || 2.0.0' | false
      '>=1.0.0'        | true
      ' <2.0.0'        | true
      '=1.2.3'         | true
    end

    with_them do
      it { expect(described_class.range?(version)).to be(range) }
    end
  end

  describe '.wildcard?' do
    using RSpec::Parameterized::TableSyntax

    where(:version, :wildcard) do
      '4.17.20' | false
      '1.x'     | false
      '*'       | true
      '1.*'     | true
      '1.*.3'   | true
    end

    with_them do
      it { expect(described_class.wildcard?(version)).to be(wildcard) }
    end
  end

  describe '.valid_wildcard?' do
    using RSpec::Parameterized::TableSyntax

    where(:version, :valid) do
      '*'          | true
      '1.*'        | true
      '1.3.*'      | true
      'v1.*'       | true
      '1.0.0-rc.*' | true
      '1.*.3'      | false
      '1.3*'       | false
      '*.3'        | false
      '1..*'       | false
      '1.x.*'      | false
      '**'         | false
      '.*'         | false
      'v*'         | false
      'vendor.*'   | false
      ' 1.*'       | false
      '1.* '       | false
      '1,2.*'      | false
      '>=1.*'      | false
    end

    with_them do
      it { expect(described_class.valid_wildcard?(version)).to be(valid) }
    end
  end
end

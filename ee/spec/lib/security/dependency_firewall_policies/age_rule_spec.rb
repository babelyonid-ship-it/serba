# frozen_string_literal: true

require 'fast_spec_helper'
require_relative '../../../../app/services/security/dependency_firewall/fetch_package_release_date_service'

RSpec.describe Security::DependencyFirewallPolicies::AgeRule, time_travel_to: Time.utc(2026, 12, 8, 14, 2),
  feature_category: :dependency_firewall do
  using RSpec::Parameterized::TableSyntax

  let(:limits) { [{ newer_than: 3 }, { newer_than: 7, purl_type: 'maven' }, { newer_than: 1, purl_type: 'pypi' }] }
  let(:age_unknown) { 'allow' }
  let(:fallbacks) { { age_unknown: age_unknown } }
  let(:rule_hash) { { type: 'age', denied: limits, exceptions: [{ purl: 'pkg:npm/excepted@1.0.0' }] } }
  let(:metadata) { { release_date: release_date, fallbacks: fallbacks } }

  let(:package) { { name: 'lodash', purl_type: 'npm', version: '4.17.21' } }
  let(:release_date) { release_date_result(:found, 1.day.ago) }

  subject(:evaluation) { described_class.new(rule_hash).evaluate(package, metadata: metadata) }

  def release_date_result(status, published_at = nil)
    Security::DependencyFirewall::FetchPackageReleaseDateService::Result.new(status: status, published_at: published_at)
  end

  describe '#evaluate' do
    context 'when the rule is not an age rule' do
      let(:rule_hash) { { type: 'license', denied: [{ name: 'MIT' }] } }

      it { is_expected.to be_nil }
    end

    context 'when the package has no version' do
      let(:package) { { name: 'lodash', purl_type: 'npm', version: nil } }

      it { is_expected.to be_nil }
    end

    context 'when the package version is excepted' do
      let(:package) { { name: 'excepted', purl_type: 'npm', version: '1.0.0' } }

      it { is_expected.to eq({ action: :allowed, reason: :exception }) }
    end

    context 'with a known release date' do
      where(:purl_type, :age, :action) do
        'npm'   | 3.days              | :allowed
        'npm'   | (3.days - 1.second) | :denied
        'npm'   | 5.days              | :allowed
        'maven' | 5.days              | :denied
        'maven' | 7.days              | :allowed
        'pypi'  | 2.days              | :allowed
      end

      with_them do
        let(:package) { { name: 'lodash', purl_type: purl_type, version: '1.0.0' } }
        let(:release_date) { release_date_result(:found, age.ago) }

        it { is_expected.to include(action: action, reason: :evaluation) }
      end

      context 'when the version is too new' do
        let(:release_date) { release_date_result(:found, Time.utc(2026, 12, 6, 9, 30)) }

        it 'says when it was published and when it is allowed' do
          is_expected.to eq(action: :denied, reason: :evaluation, details: {
            reason: 'published 2026-12-06 09:30 UTC, allowed from 2026-12-09 09:30 UTC (minimum age 3 days)',
            age: { published_at: '2026-12-06T09:30:00Z', allowed_from: '2026-12-09T09:30:00Z', min_age_days: 3,
                   release_date_status: 'found' }
          })
        end
      end

      context 'when the limit is one day' do
        let(:limits) { [{ newer_than: 1 }] }
        let(:release_date) { release_date_result(:found, Time.utc(2026, 12, 8, 9, 30)) }

        it { is_expected.to include(details: include(reason: end_with('(minimum age 1 day)'))) }
      end
    end

    context 'when no limit covers the package type' do
      let(:limits) { [{ newer_than: 7, purl_type: 'maven' }] }
      let(:age_unknown) { 'block' }
      let(:release_date) { release_date_result(:unknown) }

      it { is_expected.to eq({ action: :allowed, reason: :evaluation }) }
    end

    context 'without a known release date' do
      context 'when age_unknown allows' do
        let(:release_date) { release_date_result(:unknown) }

        it { is_expected.to eq(action: :allowed, reason: :age_unknown) }
      end

      context 'without fallbacks in metadata' do
        let(:metadata) { { release_date: release_date_result(:unknown) } }

        it { is_expected.to eq(action: :allowed, reason: :evaluation) }
      end

      context 'when the package is unknown too' do
        let(:release_date) { release_date_result(:unknown) }
        let(:fallbacks) { { package_unknown: 'allow', age_unknown: 'block' } }

        it 'follows package_unknown' do
          is_expected.to eq(action: :allowed, reason: :package_unknown)
        end

        context 'when package_unknown blocks and age_unknown allows' do
          let(:fallbacks) { { package_unknown: 'block', age_unknown: 'allow' } }

          it 'follows package_unknown without the age details' do
            is_expected.to eq(action: :denied, reason: :package_unknown)
          end
        end
      end

      context 'when the rule itself still has age_unknown' do
        let(:rule_hash) { { type: 'age', denied: limits, age_unknown: 'block' } }
        let(:release_date) { release_date_result(:unknown) }

        it 'ignores it' do
          is_expected.to eq(action: :allowed, reason: :age_unknown)
        end
      end

      where(:status, :age_unknown, :action, :unknown_reason, :age_status) do
        :unknown      | 'warn'  | :warned  | 'release date unknown'            | 'unknown'
        :unknown      | 'block' | :denied  | 'release date unknown'            | 'unknown'
        :sync_pending | 'warn'  | :warned  | 'release dates are still syncing' | 'sync_pending'
        :sync_pending | 'block' | :denied  | 'release dates are still syncing' | 'sync_pending'
        :found        | 'block' | :denied  | 'release date unknown'            | 'unknown'
      end

      with_them do
        let(:release_date) { release_date_result(status) }
        let(:details) do
          {
            reason: "#{unknown_reason} (minimum age 3 days)",
            age: { min_age_days: 3, release_date_status: age_status }
          }
        end

        it { is_expected.to eq(action: action, reason: :age_unknown, details: details) }
      end

      context 'when the release date was not looked up' do
        let(:release_date) { nil }
        let(:age_unknown) { 'block' }

        it 'follows age_unknown' do
          is_expected.to eq(action: :denied, reason: :age_unknown, details: {
            reason: 'release date unknown (minimum age 3 days)',
            age: { min_age_days: 3, release_date_status: 'unknown' }
          })
        end
      end
    end
  end

  describe '#min_age_for' do
    subject(:min_age) { described_class.new(rule_hash).min_age_for(purl_type) }

    where(:purl_type, :expected) do
      'maven' | 7.days
      'pypi'  | 1.day
      'npm'   | 3.days
    end

    with_them do
      it { is_expected.to eq(expected) }
    end

    context 'without a default limit' do
      let(:limits) { [{ newer_than: 7, purl_type: 'maven' }] }
      let(:purl_type) { 'npm' }

      it { is_expected.to be_nil }
    end
  end
end

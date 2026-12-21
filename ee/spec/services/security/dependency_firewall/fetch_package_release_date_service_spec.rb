# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::DependencyFirewall::FetchPackageReleaseDateService, feature_category: :dependency_firewall do
  using RSpec::Parameterized::TableSyntax

  describe '#execute' do
    let_it_be(:published_at) { Time.zone.parse('2026-12-01 12:00:00 UTC') }

    let(:purl_type) { 'npm' }
    let(:name) { 'lodash' }
    let(:version) { '4.17.21' }

    subject(:result) { described_class.new(name: name, purl_type: purl_type, version: version).execute }

    before_all do
      create(:pm_published_version, purl_type: :npm, name: 'lodash', version: '4.17.21', published_at: published_at)
      create(:pm_published_version, purl_type: :npm, name: 'react', version: '18.3.1', published_at: nil)
      create(:pm_published_version, purl_type: :pypi, name: 'requests', version: '2.32.3', published_at: published_at)
      # A finished package versions sync, so a version PMDB doesn't have is :unknown, not :sync_pending
      %i[npm pypi].each do |type|
        create(:pm_checkpoint, purl_type: type, data_type: :package_versions, version_format: :v3)
      end
    end

    context 'when PMDB has the version and its publish date' do
      it 'returns the publish date' do
        expect(result).to have_attributes(status: :found, published_at: published_at, lookup_failed: false)
      end

      context 'with a PyPI name' do
        let(:purl_type) { 'pypi' }
        let(:version) { '2.32.3' }

        where(name: %w[requests Requests])

        with_them do
          it 'returns the publish date' do
            expect(result).to have_attributes(status: :found, published_at: published_at)
          end
        end
      end

      it 'looks up only this version' do
        expect(PackageMetadata::API).to receive(:package_versions)
          .with([PackageMetadata::API::PackageVersionKey.new(purl_type: 'npm', name: 'lodash', version: '4.17.21')])
          .and_call_original

        result
      end
    end

    where(:case_name, :purl_type, :name, :version, :status) do
      'PMDB does not have the version'      | 'npm'   | 'lodash'      | '0.0.1'  | :unknown
      'PMDB has the version without a date' | 'npm'   | 'react'       | '18.3.1' | :unknown
      'the purl type is still syncing'      | 'maven' | 'junit/junit' | '4.13'   | :sync_pending
    end

    with_them do
      it "returns no publish date when #{params[:case_name]}", :aggregate_failures do
        expect(result).to have_attributes(status: status, published_at: nil, lookup_failed: false)
        expect(result.too_new?(3.days)).to be(true)
      end
    end

    context 'when PMDB cannot answer' do
      let(:error) { PackageMetadata::API::Error.new('Package versions lookup failed: ActiveRecord::QueryAborted') }

      before do
        allow(PackageMetadata::API).to receive(:package_versions).and_raise(error)
      end

      it 'returns an unknown release date marked as a failed lookup, so the age rule follows age_unknown' do
        expect(result).to eq(described_class::Result.new(status: :unknown, published_at: nil, lookup_failed: true))
      end

      it 'tracks the error' do
        expect(Gitlab::ErrorTracking).to receive(:track_exception).with(error, hash_including(purl_type: 'npm'))

        result
      end
    end

    context 'when the lookup fails with a defect' do
      before do
        allow(PackageMetadata::API).to receive(:package_versions).and_raise(ArgumentError, 'Unknown purl types: foo')
      end

      it 'raises the error, so a bug is not treated as an unknown date' do
        expect { result }.to raise_error(ArgumentError)
      end
    end
  end

  describe 'Result' do
    def result_for(status, age)
      described_class::Result.new(status: status, published_at: age&.ago)
    end

    describe '#known?' do
      where(:status, :age, :known) do
        :found        | 1.day | true
        :found        | nil   | false
        :unknown      | 1.day | false
        :unknown      | nil   | false
        :sync_pending | 1.day | false
      end

      with_them do
        it { expect(result_for(status, age).known?).to be(known) }
      end
    end

    describe '#too_new?', :freeze_time do
      where(:status, :age, :min_age, :too_new) do
        :found        | 1.day               | 3.days   | true
        :found        | (3.days - 1.second) | 3.days   | true
        :found        | 3.days              | 3.days   | false
        :found        | 4.days              | 3.days   | false
        :found        | 1.day               | 12.hours | false
        :found        | nil                 | 3.days   | true
        :unknown      | 4.days              | 3.days   | true
        :unknown      | nil                 | 3.days   | true
        :sync_pending | 4.days              | 3.days   | true
      end

      with_them do
        it { expect(result_for(status, age).too_new?(min_age)).to be(too_new) }
      end
    end
  end
end

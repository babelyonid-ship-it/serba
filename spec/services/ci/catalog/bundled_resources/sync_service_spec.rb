# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ci::Catalog::BundledResources::SyncService, feature_category: :pipeline_composition do
  let(:client) { instance_double(Gitlab::Ci::Catalog::Bundle::SyncClient) }
  let(:content) { '{"format_version":1}' }
  let(:spec) { { 'inputs' => { 'stage' => { 'default' => 'test' } } } }
  let(:listed) { [listed_entry('components/sast', '1.0.0', 'sast')] }
  let(:metadata) do
    { 'name' => 'SAST', 'description' => 'Static analysis', 'released_at' => '2026-11-18T12:00:00Z',
      'readme' => '# SAST' }
  end

  subject(:execute) { described_class.new(client: client).execute }

  before do
    stub_config_cell(enabled: true)
    allow(client).to receive_messages(list_components: listed, fetch_version: metadata)
    allow(client).to receive(:fetch_component) { { 'spec' => spec, 'content' => content } }
  end

  def listed_entry(full_path, semver, name, file_sha256: Digest::SHA256.hexdigest(content))
    { 'server_fqdn' => 'gitlab.com', 'full_path' => full_path, 'semver' => semver, 'name' => name,
      'file_sha256' => file_sha256 }
  end

  def stored_digest(value = content)
    Base64.strict_encode64(Digest::SHA256.digest(value))
  end

  def create_local_component(full_path, semver, name, file_sha256: stored_digest)
    resource = Ci::Catalog::BundledResource.find_by(server_fqdn: 'gitlab.com', full_path: full_path) ||
      create(:ci_catalog_bundled_resource, full_path: full_path)
    version = Ci::Catalog::BundledResource.find_bundled_version(
      server_fqdn: 'gitlab.com', full_path: full_path, semver: semver
    ) || create(:ci_catalog_bundled_resource_version, bundled_resource: resource, semver: semver)

    create(:ci_catalog_bundled_resource_component, version: version, name: name, file_sha256: file_sha256)
  end

  context 'when cells are not enabled' do
    before do
      stub_config_cell(enabled: false)
    end

    it 'succeeds without calling the API' do
      expect(client).not_to receive(:list_components)

      expect(execute).to be_success
      expect(execute.payload).to be_empty
    end
  end

  context 'when the list cannot be fetched' do
    before do
      allow(client).to receive(:list_components).and_raise(Gitlab::Ci::Catalog::Bundle::SyncClient::RequestError)
    end

    it 'returns an error' do
      expect(execute.reason).to eq(:list_failed)
    end
  end

  context 'when a listed version is missing locally' do
    it 'stores the resource, version and components', :aggregate_failures do
      expect(execute).to be_success
      expect(execute.payload).to include(versions_synced: 1)

      resource = Ci::Catalog::BundledResource.find_by!(server_fqdn: 'gitlab.com', full_path: 'components/sast')
      version = resource.versions.sole
      component = version.components.sole

      expect(resource).to have_attributes(name: 'SAST', description: 'Static analysis',
        latest_released_at: Time.zone.parse('2026-11-18T12:00:00Z'))
      expect(version.semver.to_s).to eq('1.0.0')
      expect(version.readme).to eq('# SAST')
      expect(component).to have_attributes(name: 'sast', spec: spec, file_sha256: stored_digest.delete('='))
      expect(component.file.read).to eq(content)
    end

    context 'when the semver is prefixed' do
      let(:listed) { [listed_entry('components/sast', 'v2.0.0', 'sast')] }

      it 'matches the stored version on the next run' do
        described_class.new(client: client).execute

        expect(client).not_to receive(:fetch_component)
        expect(client).not_to receive(:fetch_version)

        expect(execute.payload).to include(versions_synced: 0)
      end
    end

    context 'when a fetched component does not match its listed digest' do
      let(:listed) do
        [listed_entry('components/sast', '1.0.0', 'sast'),
          listed_entry('components/sast', '1.0.0', 'other', file_sha256: Digest::SHA256.hexdigest('different'))]
      end

      it 'stores none of the version', :aggregate_failures do
        expect { execute }.not_to change { Ci::Catalog::BundledResources::Version.count }

        expect(execute.payload).to include(versions_failed: 1, versions_synced: 0)
      end
    end

    context 'when storing a version raises' do
      let(:listed) { %w[sast lint].map { |name| listed_entry("components/#{name}", '1.0.0', name) } }
      let(:error) { StandardError.new('storage failed') }

      before do
        allow(Ci::Catalog::BundledResources::StoreSyncedVersionService).to receive(:new).and_call_original
        allow(Ci::Catalog::BundledResources::StoreSyncedVersionService).to receive(:new)
          .with(have_attributes(full_path: 'components/sast'), any_args).and_raise(error)
        allow(Gitlab::ErrorTracking).to receive(:track_exception)
      end

      it 'tracks the error and syncs the remaining versions', :aggregate_failures do
        expect(execute.payload).to include(versions_failed: 1, versions_synced: 1)
        expect(Gitlab::ErrorTracking).to have_received(:track_exception)
          .with(error, server_fqdn: 'gitlab.com', full_path: 'components/sast', semver: '1.0.0')
      end
    end

    context 'when storing a version fails validation' do
      let(:listed) { [listed_entry('components/sast', '1.0.0', 'sast')] }

      before do
        allow(Ci::Catalog::BundledResources::StoreSyncedVersionService).to receive(:new)
          .and_raise(ActiveRecord::RecordInvalid)
        allow(Gitlab::ErrorTracking).to receive(:track_exception)
      end

      it 'counts the failure without tracking it as an error', :aggregate_failures do
        expect(execute.payload).to include(versions_failed: 1, versions_synced: 0)
        expect(Gitlab::ErrorTracking).not_to have_received(:track_exception)
      end
    end

    context 'when the fetches are rate limited' do
      let(:listed) { %w[sast lint kept also-kept].map { |name| listed_entry("components/#{name}", '1.0.0', name) } }

      before do
        %w[kept also-kept].each { |name| create_local_component("components/#{name}", '1.0.0', name) }
      end

      it 'defers the remaining versions' do
        expect(client).to receive(:fetch_version).once
          .and_raise(Gitlab::Ci::Catalog::Bundle::SyncClient::RateLimitedError)

        expect(execute.payload).to include(versions_deferred: 2, versions_synced: 0)
      end
    end
  end

  context 'when a listed version matches the local one' do
    before do
      create_local_component('components/sast', '1.0.0', 'sast')
    end

    it 'fetches nothing' do
      expect(client).not_to receive(:fetch_component)
      expect(client).not_to receive(:fetch_version)

      expect(execute.payload).to include(versions_synced: 0)
    end
  end

  context 'when a listed digest differs from the local one' do
    let!(:component) { create_local_component('components/sast', '1.0.0', 'sast', file_sha256: stored_digest('old')) }

    it 'fetches only that component', :aggregate_failures do
      expect(client).not_to receive(:fetch_version)
      expect(client).to receive(:fetch_component).once.and_return('spec' => spec, 'content' => content)

      expect(execute.payload).to include(versions_synced: 1)
      expect(component.reload.file_sha256).to eq(stored_digest.delete('='))
    end
  end

  context 'when a local component is no longer listed in its version' do
    before do
      create_local_component('components/sast', '1.0.0', 'sast')
      create_local_component('components/sast', '1.0.0', 'dropped')
    end

    it 'keeps the component and syncs nothing', :aggregate_failures do
      expect(client).not_to receive(:fetch_component)

      expect(execute.payload).to include(versions_synced: 0)
      expect(Ci::Catalog::BundledResources::Component.pluck(:name)).to contain_exactly('sast', 'dropped')
    end
  end

  context 'when a local version is no longer listed' do
    let!(:unlisted) { create_local_component('components/old', '1.0.0', 'old') }

    it 'keeps it' do
      execute

      expect(Ci::Catalog::BundledResources::Component.exists?(unlisted.id)).to be(true)
    end
  end
end

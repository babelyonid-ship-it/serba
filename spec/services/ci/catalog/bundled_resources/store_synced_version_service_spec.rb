# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ci::Catalog::BundledResources::StoreSyncedVersionService, feature_category: :pipeline_composition do
  let(:content) { '{"format_version":1}' }
  let(:spec) { { 'inputs' => { 'stage' => { 'default' => 'test' } } } }
  let(:components) { [{ name: 'sast', spec: spec, content: content }] }
  let(:version) { nil }
  let(:metadata) do
    { 'name' => 'SAST', 'description' => 'Static analysis', 'released_at' => '2026-11-18T12:00:00Z',
      'readme' => '# SAST' }
  end

  subject(:execute) do
    described_class.new(
      Gitlab::Ci::Catalog::Bundle::VersionKey.new('gitlab.com', 'components/sast', '1.0.0'),
      components: components, version: version, metadata: metadata
    ).execute
  end

  def stored_digest(value)
    Base64.strict_encode64(Digest::SHA256.digest(value)).delete('=')
  end

  context 'when the cell does not have the version' do
    it 'stores the resource, version and components', :aggregate_failures do
      bundled_version = execute.payload[:version]
      component = bundled_version.components.sole

      expect(bundled_version.bundled_resource).to have_attributes(
        server_fqdn: 'gitlab.com', full_path: 'components/sast', name: 'SAST', description: 'Static analysis',
        latest_released_at: Time.zone.parse('2026-11-18T12:00:00Z')
      )
      expect(bundled_version.semver.to_s).to eq('1.0.0')
      expect(bundled_version.readme).to eq('# SAST')
      expect(component).to have_attributes(name: 'sast', spec: spec, file_sha256: stored_digest(content))
      expect(component.file.read).to eq(content)
    end
  end

  context 'when the cell has the version' do
    let(:metadata) { nil }
    let(:version) do
      create(:ci_catalog_bundled_resource_version,
        bundled_resource: create(:ci_catalog_bundled_resource, server_fqdn: 'gitlab.com', full_path: 'components/sast'),
        semver: '1.0.0')
    end

    let!(:changed) { create(:ci_catalog_bundled_resource_component, version: version, name: 'sast') }
    let!(:kept) { create(:ci_catalog_bundled_resource_component, version: version, name: 'kept') }

    it 'writes the fetched components and keeps the others', :aggregate_failures do
      expect(execute.payload[:version]).to eq(version)
      expect(version.components.reload).to contain_exactly(changed, kept)
      expect(changed.reload.file_sha256).to eq(stored_digest(content))
      expect(changed.file.read).to eq(content)
    end

    context 'when a later component is invalid' do
      let(:components) do
        [{ name: 'sast', spec: spec, content: content }, { name: 'not a valid name', spec: spec, content: content }]
      end

      it 'leaves the stored files untouched' do
        changed.update!(file: CarrierWaveStringFile.new_file(file_content: 'old', filename: 'sast'))

        expect { execute }.to raise_error(ActiveRecord::RecordInvalid)
          .and not_change { changed.reload.file.read }
      end
    end
  end

  context 'when a component is invalid' do
    let(:components) { [{ name: 'not a valid name', spec: spec, content: content }] }

    it 'raises and writes no rows' do
      expect { execute }.to raise_error(ActiveRecord::RecordInvalid)
        .and not_change { Ci::Catalog::BundledResources::Version.count }
    end
  end

  context 'when writing the components fails' do
    before do
      allow(Ci::Catalog::BundledResources::Component).to receive(:upsert_all).and_raise(ActiveRecord::StatementInvalid)
    end

    it 'rolls back the resource and version' do
      expect { execute }.to raise_error(ActiveRecord::StatementInvalid)
        .and not_change { Ci::Catalog::BundledResource.count }
        .and not_change { Ci::Catalog::BundledResources::Version.count }
    end
  end
end

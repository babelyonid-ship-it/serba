# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ci::Catalog::BundledResources::Version, feature_category: :pipeline_composition do
  describe 'associations' do
    it { is_expected.to belong_to(:bundled_resource).class_name('Ci::Catalog::BundledResource').required }
    it { is_expected.to have_many(:components).class_name('Ci::Catalog::BundledResources::Component') }
  end

  describe 'validations' do
    subject { build(:ci_catalog_bundled_resource_version) }

    it { is_expected.to validate_length_of(:semver_prerelease).is_at_most(255) }
  end

  it 'derives semver columns from the semver setter' do
    version = build(:ci_catalog_bundled_resource_version, semver: '2.3.4')

    expect(version.semver_major).to eq(2)
    expect(version.semver_minor).to eq(3)
    expect(version.semver_patch).to eq(4)
  end

  describe 'natural-key uniqueness' do
    it 'rejects a duplicate stable version (null prerelease) for the same resource' do
      resource = create(:ci_catalog_bundled_resource)
      create(:ci_catalog_bundled_resource_version, bundled_resource: resource, semver: '1.0.0')

      expect do
        create(:ci_catalog_bundled_resource_version, bundled_resource: resource, semver: '1.0.0')
      end.to raise_error(ActiveRecord::RecordNotUnique)
    end
  end

  describe 'external readme storage' do
    let_it_be_with_reload(:version) { create(:ci_catalog_bundled_resource_version) }

    it 'persists the readme to object storage and reads it back' do
      version.update!(readme: '**bold text**')

      expect(described_class.find(version.id).readme).to eq('**bold text**')
    end

    it 'reads back a version that has no readme', :aggregate_failures do
      fresh = described_class.find(create(:ci_catalog_bundled_resource_version).id)

      expect(fresh.readme).to be_nil
      expect(fresh.readme_html).to be_nil
    end

    it 'clears a stored readme when it is set to nil', :aggregate_failures do
      version.update!(readme: '# Widgets')
      described_class.find(version.id).update!(readme: nil)

      cleared = described_class.find(version.id)
      expect(cleared.readme).to be_nil
      expect(cleared.readme_html).to be_nil
    end

    it 'caches the rendered readme_html in object storage' do
      version.update!(readme: '**bold**')

      reloaded = described_class.find(version.id)
      expect(reloaded.readme_html).to include('<strong')
      expect(reloaded.readme_html).to include('bold</strong>')
    end

    it 'removes the stored readme when the version is destroyed' do
      version.update!(readme: 'to be deleted')
      stored_path = version.readme_file.path

      expect(File.exist?(stored_path)).to be true

      version.destroy!

      expect(File.exist?(stored_path)).to be false
    end
  end

  describe '.latest' do
    let_it_be(:resource) { create(:ci_catalog_bundled_resource) }

    let_it_be(:v1_0_0) { create(:ci_catalog_bundled_resource_version, bundled_resource: resource, semver: '1.0.0') }
    let_it_be(:v1_1_0) { create(:ci_catalog_bundled_resource_version, bundled_resource: resource, semver: '1.1.0') }
    let_it_be(:v1_1_5) { create(:ci_catalog_bundled_resource_version, bundled_resource: resource, semver: '1.1.5') }
    let_it_be(:v2_0_0) { create(:ci_catalog_bundled_resource_version, bundled_resource: resource, semver: '2.0.0') }

    let_it_be(:prerelease) do
      create(:ci_catalog_bundled_resource_version, bundled_resource: resource, semver: '3.0.0-rc1')
    end

    it 'returns the newest stable version when called without arguments' do
      expect(resource.versions.latest).to eq(v2_0_0)
    end

    it 'returns the newest version within a major' do
      expect(resource.versions.latest(1)).to eq(v1_1_5)
    end

    it 'returns the newest version within a major and minor' do
      expect(resource.versions.latest(1, 0)).to eq(v1_0_0)
    end

    it 'excludes prereleases' do
      expect(resource.versions.latest(3)).to be_nil
    end

    it 'raises when a minor is given without a major' do
      expect { resource.versions.latest(nil, 1) }.to raise_error(ArgumentError)
    end
  end

  describe '#find_component' do
    let_it_be(:version) { create(:ci_catalog_bundled_resource_version) }
    let_it_be(:component) { create(:ci_catalog_bundled_resource_component, version: version, name: 'build') }

    it 'returns the component with the given name' do
      expect(version.find_component('build')).to eq(component)
    end

    it 'returns nil when no component has the name' do
      expect(version.find_component('missing')).to be_nil
    end
  end

  describe '#name' do
    it 'returns the semantic version with its prefix' do
      expect(build(:ci_catalog_bundled_resource_version, semver: 'v1.2.0-rc1').name).to eq('v1.2.0-rc1')
    end
  end

  describe 'version lookups' do
    let_it_be(:resource) { create(:ci_catalog_bundled_resource) }
    let_it_be(:other_resource) { create(:ci_catalog_bundled_resource) }

    let_it_be(:v1_0_0) { create(:ci_catalog_bundled_resource_version, bundled_resource: resource, semver: '1.0.0') }
    let_it_be(:v1_2_0) { create(:ci_catalog_bundled_resource_version, bundled_resource: resource, semver: 'v1.2.0') }
    let_it_be(:v2_0_0) { create(:ci_catalog_bundled_resource_version, bundled_resource: resource, semver: '2.0.0') }

    let_it_be(:rc) do
      create(:ci_catalog_bundled_resource_version, bundled_resource: resource, semver: '2.0.0-rc1')
    end

    let_it_be(:other_v1_2_0) do
      create(:ci_catalog_bundled_resource_version, bundled_resource: other_resource, semver: '1.2.0')
    end

    describe '.order_by_semantic_version_and_id_desc' do
      it 'orders by semantic version, newest first' do
        expect(resource.versions.order_by_semantic_version_and_id_desc).to eq([v2_0_0, rc, v1_2_0, v1_0_0])
      end

      it 'orders versions with the same semantic version by id' do
        expect(described_class.by_name('1.2.0').order_by_semantic_version_and_id_desc).to eq([other_v1_2_0, v1_2_0])
      end
    end

    describe '.by_name' do
      it 'finds the version with the same semantic version' do
        expect(resource.versions.by_name('1.2.0')).to contain_exactly(v1_2_0)
      end

      it 'ignores a `v` prefix' do
        expect(resource.versions.by_name('v1.0.0')).to contain_exactly(v1_0_0)
      end

      it 'matches the prerelease' do
        expect(resource.versions.by_name('2.0.0-rc1')).to contain_exactly(rc)
      end

      it 'returns nothing when the name is not a semantic version' do
        expect(resource.versions.by_name('latest')).to be_empty
      end
    end

    describe '.search_by_version' do
      it 'returns the versions whose name contains the term' do
        expect(resource.versions.search_by_version('2.0.0')).to contain_exactly(v2_0_0, rc)
      end

      it 'treats SQL wildcards in the term literally' do
        expect(resource.versions.search_by_version('1_0')).to be_empty
      end
    end

    describe '.latest_for_bundled_resources' do
      it 'returns the newest versions of each resource, up to the limit' do
        versions = described_class.latest_for_bundled_resources([resource, other_resource], limit: 2)

        expect(versions.group_by(&:catalog_bundled_resource_id)).to eq(
          resource.id => [v2_0_0, rc],
          other_resource.id => [other_v1_2_0]
        )
      end
    end
  end

  describe '.preload_bundled_resource_and_components' do
    it 'preloads the bundled resource and components' do
      create(:ci_catalog_bundled_resource_component)

      version = described_class.preload_bundled_resource_and_components.sole

      expect(version.association(:bundled_resource)).to be_loaded
      expect(version.association(:components)).to be_loaded
    end
  end
end

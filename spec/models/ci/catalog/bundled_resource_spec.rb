# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ci::Catalog::BundledResource, feature_category: :pipeline_composition do
  describe 'associations' do
    it { is_expected.to have_many(:versions).class_name('Ci::Catalog::BundledResources::Version') }
    it { is_expected.to have_many(:components).class_name('Ci::Catalog::BundledResources::Component') }
  end

  describe 'validations' do
    subject { build(:ci_catalog_bundled_resource) }

    it { is_expected.to validate_presence_of(:server_fqdn) }
    it { is_expected.to validate_presence_of(:full_path) }
    it { is_expected.to validate_presence_of(:name) }
    it { is_expected.to validate_length_of(:server_fqdn).is_at_most(255) }
    it { is_expected.to validate_length_of(:name).is_at_most(255) }
    it { is_expected.to validate_length_of(:full_path).is_at_most(1024) }
    it { is_expected.to validate_length_of(:description).is_at_most(1024) }
    it { is_expected.to validate_uniqueness_of(:full_path).scoped_to(:server_fqdn).case_insensitive }
  end

  describe 'natural key normalization' do
    it 'downcases server_fqdn and full_path' do
      resource = create(:ci_catalog_bundled_resource,
        server_fqdn: 'GitLab.com', full_path: 'GitLab-Org/Components/Foo')

      expect(resource.server_fqdn).to eq('gitlab.com')
      expect(resource.full_path).to eq('gitlab-org/components/foo')
    end

    it 'rejects a resource differing only by case in server_fqdn or full_path' do
      create(:ci_catalog_bundled_resource, server_fqdn: 'gitlab.com', full_path: 'gitlab-org/components/foo')

      expect do
        create(:ci_catalog_bundled_resource, server_fqdn: 'GitLab.com', full_path: 'GitLab-Org/Components/Foo')
      end.to raise_error(ActiveRecord::RecordInvalid, /Full path has already been taken/)
    end

    it 'downcases the natural key on a write that skips validations' do
      described_class.insert_all([{
        server_fqdn: 'GitLab.com',
        full_path: 'GitLab-Org/Components/Foo',
        name: 'foo',
        created_at: Time.current,
        updated_at: Time.current
      }])

      expect(described_class.last).to have_attributes(
        server_fqdn: 'gitlab.com',
        full_path: 'gitlab-org/components/foo'
      )
    end

    it 'rejects a mixed-case natural key inserted by raw SQL' do
      expect do
        described_class.connection.execute(<<~SQL)
          INSERT INTO catalog_bundled_resources (server_fqdn, full_path, name, created_at, updated_at)
          VALUES ('GitLab.com', 'GitLab-Org/Components/Foo', 'foo', NOW(), NOW())
        SQL
      end.to raise_error(ActiveRecord::StatementInvalid, /check_catalog_bundled_resources/)
    end
  end

  describe '.find_bundled_resource' do
    let_it_be(:resource) do
      create(:ci_catalog_bundled_resource, server_fqdn: 'gitlab.com', full_path: 'gitlab-org/components/baz')
    end

    it 'finds the resource by its natural key' do
      expect(described_class.find_bundled_resource(server_fqdn: 'gitlab.com', full_path: 'gitlab-org/components/baz'))
        .to eq(resource)
    end

    it 'ignores case in server_fqdn and full_path' do
      expect(described_class.find_bundled_resource(server_fqdn: 'GitLab.com', full_path: 'GitLab-Org/Components/Baz'))
        .to eq(resource)
    end

    it 'returns nil when no resource matches the natural key' do
      expect(described_class.find_bundled_resource(server_fqdn: 'example.com', full_path: 'gitlab-org/components/baz'))
        .to be_nil
    end
  end

  describe '.find_bundled_component' do
    let_it_be(:resource) do
      create(:ci_catalog_bundled_resource, server_fqdn: 'gitlab.com', full_path: 'gitlab-org/components/bar')
    end

    let_it_be(:bundled_version) do
      create(:ci_catalog_bundled_resource_version, bundled_resource: resource, semver: '2.0.0')
    end

    let_it_be(:component) do
      create(:ci_catalog_bundled_resource_component, version: bundled_version, name: 'build')
    end

    def find(name)
      described_class.find_bundled_component(
        server_fqdn: 'gitlab.com', full_path: 'gitlab-org/components/bar', semver: '2.0.0', name: name
      )
    end

    it 'finds the component within the matching version' do
      expect(find('build')).to eq(component)
    end

    it 'returns nil when the version has no component with that name' do
      expect(find('missing')).to be_nil
    end
  end

  describe '.find_bundled_version' do
    let_it_be(:resource) do
      create(:ci_catalog_bundled_resource, server_fqdn: 'gitlab.com', full_path: 'gitlab-org/components/foo')
    end

    let_it_be(:version) do
      create(:ci_catalog_bundled_resource_version, bundled_resource: resource, semver: '1.2.3')
    end

    def find(server_fqdn:, full_path:, semver:)
      described_class.find_bundled_version(server_fqdn: server_fqdn, full_path: full_path, semver: semver)
    end

    it 'finds the version by its natural key' do
      expect(find(server_fqdn: 'gitlab.com', full_path: 'gitlab-org/components/foo', semver: '1.2.3'))
        .to eq(version)
    end

    it 'ignores case in server_fqdn and full_path' do
      expect(find(server_fqdn: 'GitLab.com', full_path: 'GitLab-Org/Components/Foo', semver: '1.2.3'))
        .to eq(version)
    end

    it 'accepts a prefixed semver' do
      expect(find(server_fqdn: 'gitlab.com', full_path: 'gitlab-org/components/foo', semver: 'v1.2.3'))
        .to eq(version)
    end

    it 'returns nil when the semver cannot be parsed' do
      expect(find(server_fqdn: 'gitlab.com', full_path: 'gitlab-org/components/foo', semver: 'not-a-version'))
        .to be_nil
    end

    it 'returns nil when no resource matches the natural key' do
      expect(find(server_fqdn: 'gitlab.com', full_path: 'gitlab-org/components/missing', semver: '1.2.3'))
        .to be_nil
    end
  end

  describe 'search and ordering' do
    let_it_be(:sast) do
      create(:ci_catalog_bundled_resource, name: 'SAST', description: 'Static analysis',
        latest_released_at: '2026-02-01T00:00:00Z')
    end

    let_it_be(:dast) do
      create(:ci_catalog_bundled_resource, name: 'DAST', description: 'Dynamic analysis of a running app',
        latest_released_at: '2026-01-01T00:00:00Z')
    end

    let_it_be(:dast_duplicate_name) do
      create(:ci_catalog_bundled_resource, name: 'DAST', latest_released_at: '2026-01-01T00:00:00Z')
    end

    let_it_be(:unreleased) { create(:ci_catalog_bundled_resource, name: 'Unreleased', latest_released_at: nil) }

    describe '.search' do
      it 'matches on the name' do
        expect(described_class.search('sast')).to contain_exactly(sast)
      end

      it 'matches on the description' do
        expect(described_class.search('running')).to contain_exactly(dast)
      end

      it 'matches a prefix of a word' do
        expect(described_class.search('dyna')).to contain_exactly(dast)
      end

      it 'returns nothing when no resource matches' do
        expect(described_class.search('fuzzing')).to be_empty
      end
    end

    describe '.order_by_name_asc' do
      it 'orders by name, then by id' do
        expect(described_class.order_by_name_asc).to eq([dast, dast_duplicate_name, sast, unreleased])
      end
    end

    describe '.order_by_name_desc' do
      it 'orders by name descending, then by id descending' do
        expect(described_class.order_by_name_desc).to eq([unreleased, sast, dast_duplicate_name, dast])
      end
    end

    describe '.order_by_latest_released_at_asc' do
      it 'orders by latest release date with unreleased resources last, then by id' do
        expect(described_class.order_by_latest_released_at_asc)
          .to eq([dast, dast_duplicate_name, sast, unreleased])
      end
    end

    describe '.order_by_latest_released_at_desc' do
      it 'orders by latest release date descending with unreleased resources last, then by id descending' do
        expect(described_class.order_by_latest_released_at_desc)
          .to eq([sast, dast_duplicate_name, dast, unreleased])
      end
    end
  end

  describe '#refresh_latest_released_at!' do
    let(:resource) { create(:ci_catalog_bundled_resource, latest_released_at: 1.year.ago) }

    it 'sets it to the release time of the latest version' do
      create(:ci_catalog_bundled_resource_version, bundled_resource: resource, semver: '1.0.0', released_at: 2.days.ago)
      latest = create(:ci_catalog_bundled_resource_version, bundled_resource: resource, semver: '2.0.0',
        released_at: 3.days.ago)

      expect { resource.refresh_latest_released_at! }
        .to change { resource.reload.latest_released_at }.to(be_within(1.second).of(latest.released_at))
    end

    it 'clears it when the resource has no versions' do
      expect { resource.refresh_latest_released_at! }.to change { resource.reload.latest_released_at }.to(nil)
    end
  end
end

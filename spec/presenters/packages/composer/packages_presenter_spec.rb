# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ::Packages::Composer::PackagesPresenter, feature_category: :package_registry do
  using RSpec::Parameterized::TableSyntax

  let_it_be(:package_name) { 'sample-project' }
  let_it_be(:json) { { 'name' => package_name } }
  let_it_be(:target_sha) { OpenSSL::Digest.hexdigest('SHA1', 'sample-project') }
  let(:group) { build_stubbed(:group) }
  let(:project) { build_stubbed(:project, :public, group: group) }
  let(:package1) do
    build_stubbed(
      :composer_package,
      project: project,
      name: package_name,
      version: '1.0.0',
      target_sha: target_sha,
      composer_json: json
    )
  end

  let(:package2) do
    build_stubbed(
      :composer_package,
      project: project,
      name: package_name,
      version: '2.0.0',
      target_sha: target_sha,
      composer_json: json
    )
  end

  let(:packages) { [package1, package2] }
  let(:is_v2) { false }
  let(:presenter) { described_class.new(group, packages, is_v2) }

  describe '#package_versions' do
    subject(:package_versions) { presenter.package_versions }

    def expected_json(package)
      {
        'dist' => {
          'reference' => target_sha,
          'shasum' => '',
          'type' => 'zip',
          'url' => "http://localhost/api/v4/projects/#{project.id}/packages/composer/archives/#{package.name}.zip?sha=#{target_sha}"
        },
        'source' => {
          'reference' => target_sha,
          'type' => 'git',
          'url' => "http://localhost/#{group.path}/#{project.path}.git"
        },
        'name' => package.name,
        'uid' => package.id,
        'version' => package.version
      }
    end

    it 'returns the packages json' do
      result = package_versions['packages'][package_name]

      expect(result['1.0.0']).to eq(expected_json(packages[0]))
      expect(result['2.0.0']).to eq(expected_json(packages[1]))
    end
  end

  describe '#provider' do
    subject(:provider_json) { presenter.provider }

    let(:expected_json) do
      {
        'providers' => {
          package_name => {
            'sha256' => /^\h+$/
          }
        }
      }
    end

    it 'returns the provider json' do
      expect(provider_json).to match(expected_json)
    end
  end

  describe '#root' do
    subject(:root_json) { presenter.root }

    let(:expected_json) do
      {
        'packages' => [],
        'provider-includes' => { 'p/%hash%.json' => { 'sha256' => /^\h+$/ } },
        'providers-url' => "prefix/api/v4/group/#{group.id}/-/packages/composer/%package%$%hash%.json",
        'metadata-url' => "prefix/api/v4/group/#{group.id}/-/packages/composer/p2/%package%.json"
      }
    end

    before do
      stub_config_setting(relative_url_root: 'prefix')
    end

    it 'returns the provider json' do
      expect(root_json).to match(expected_json)
    end

    context 'with a client version 2' do
      let(:is_v2) { true }
      let(:expected_json) do
        {
          'packages' => [],
          'metadata-url' => "prefix/api/v4/group/#{group.id}/-/packages/composer/p2/%package%.json"
        }
      end

      it 'returns the provider json' do
        expect(root_json).to match(expected_json)
      end
    end
  end
end

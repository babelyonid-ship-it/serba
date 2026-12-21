# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::Ai::Catalog::SoftwareFactoryVersionType, feature_category: :dap_triggers do
  include GraphqlHelpers

  it 'has the correct name' do
    expect(described_class.graphql_name).to eq('AiCatalogSoftwareFactoryVersion')
  end

  it 'implements the correct interface' do
    expect(described_class.interfaces).to include(Types::Ai::Catalog::VersionInterface)
  end

  it { expect(described_class).to have_graphql_field(:definition) }

  it { expect(described_class).to have_graphql_field(:configuration) }

  it { expect(described_class).to require_graphql_authorizations(:read_ai_catalog_item) }

  describe 'granular token boundaries' do
    let(:directives) { described_class.directives.select { |d| d.is_a?(::Directives::Authz::GranularScope) } }

    it 'accepts a project as boundary', :aggregate_failures do
      expect(directives.map { |d| d.arguments[:boundary_type] }).to contain_exactly('project')
      expect(directives.map { |d| d.arguments[:permissions] }).to all(eq(%w[read_ai_catalog_item]))
    end
  end

  describe '#configuration' do
    let(:version) { build_stubbed(:ai_catalog_software_factory_version) }

    subject(:configuration) { resolve_field(:configuration, version) }

    before do
      allow(described_class).to receive(:authorized?).and_return(true)
    end

    it 'returns the configuration of a checked definition', :aggregate_failures do
      expect(configuration).to be_a(Gitlab::Ai::DapFactory::ProjectConfiguration)
      expect(configuration.definition_version).to eq(1)
    end

    context 'when no parser can load the version' do
      let(:version) { build_stubbed(:ai_catalog_software_factory_version, schema_version: 2) }

      it { is_expected.to be_nil }
    end
  end
end

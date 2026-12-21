# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::Ci::Catalog::BundledResources::ComponentType, feature_category: :pipeline_composition do
  let(:component_type) { described_class.authorized_new(component, context) }
  let(:context) { GraphQL::Query::Context.new(query: GraphQL::Query.new(GitlabSchema), values: {}) }
  let(:component) { build(:ci_catalog_bundled_resource_component, spec: spec) }

  let(:spec) do
    {
      'inputs' => { 'stage' => { 'default' => 'test', 'options' => %w[build test] }, 'job_name' => {} },
      'inputs_order' => %w[job_name stage],
      'description' => 'Runs SAST'
    }
  end

  specify { expect(described_class.graphql_name).to eq('CiCatalogBundledComponent') }

  it 'exposes the expected fields' do
    expect(described_class).to have_graphql_fields(:id, :name, :include_path, :description, :inputs)
  end

  describe '#description' do
    it 'returns the description from the component spec' do
      expect(component_type.description).to eq('Runs SAST')
    end

    context 'when the spec has no description' do
      let(:spec) { {} }

      it 'returns nil' do
        expect(component_type.description).to be_nil
      end
    end
  end

  describe '#inputs' do
    it 'returns the inputs in the recorded order with their fields' do
      expect(component_type.inputs).to eq(
        [
          {
            name: 'job_name',
            required?: true,
            default: nil,
            options: nil,
            description: nil,
            regex: nil,
            type: 'string',
            rules: nil
          },
          {
            name: 'stage',
            required?: false,
            default: 'test',
            options: %w[build test],
            description: nil,
            regex: nil,
            type: 'string',
            rules: nil
          }
        ]
      )
    end
  end
end

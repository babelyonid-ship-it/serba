# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::Ai::Catalog::SoftwareFactoryConfigurationType, feature_category: :dap_triggers do
  include GraphqlHelpers

  it 'has the correct name' do
    expect(described_class.graphql_name).to eq('AiCatalogSoftwareFactoryConfiguration')
  end

  it 'has the expected fields' do
    expected_fields = %w[definitionVersion planApprovedStatus stages reviewer maxFixRuns]

    expect(described_class).to have_graphql_fields(*expected_fields)
  end

  it 'skips granular token authorization because the parent authorizes', :aggregate_failures do
    directive = described_class.directives.find { |d| d.is_a?(::Directives::Authz::GranularScope) }

    expect(directive.arguments[:skip_reason]).to eq('parent_authorizes')
    expect(directive.arguments[:parent_authorizes]).to eq(%w[read_ai_catalog_item])
  end

  it 'resolves the review settings', :aggregate_failures do
    configuration = Gitlab::Ai::DapFactory::ProjectConfiguration.new(
      schema: 2, name: 'My factory', stages: [], plan_approved_status: nil,
      review: Gitlab::Ai::DapFactory::ProjectConfiguration::Review.new(reviewer: 'alice', max_fix_runs: 3)
    )

    expect(resolve_field(:reviewer, configuration)).to eq('alice')
    expect(resolve_field(:max_fix_runs, configuration)).to eq(3)
  end
end

# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['GitlabIntelligenceConfig'], feature_category: :custom_dashboards_foundation do
  specify { expect(described_class.graphql_name).to eq('GitlabIntelligenceConfig') }

  it 'requires read_gitlab_intelligence on the instance from a granular token', :aggregate_failures do
    directive = described_class.directives.find { |d| d.is_a?(::Directives::Authz::GranularScope) }

    expect(directive.arguments[:permissions]).to eq(%w[read_gitlab_intelligence])
    expect(directive.arguments[:boundary_type]).to eq('instance')
  end

  it 'has specific fields' do
    expect(described_class).to have_graphql_fields(:data_source_clickhouse)
  end
end

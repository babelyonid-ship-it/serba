# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['CiRunnerCloudProvisioningStep'], feature_category: :fleet_visibility do
  specify do
    expect(described_class.description).to eq('Step used to provision the runner to Google Cloud.')
  end

  it 'includes all expected fields' do
    expected_fields = %w[title instructions language_identifier]

    expect(described_class).to include_graphql_fields(*expected_fields)
  end

  it 'declares the permission its resolver checks for the user' do
    directive = described_class.directives.find { |d| d.is_a?(::Directives::Authz::GranularScope) }

    expect(directive.arguments[:skip_reason]).to eq('parent_authorizes')
    expect(directive.arguments[:parent_authorizes]).to eq(%w[provision_cloud_runner])
  end
end

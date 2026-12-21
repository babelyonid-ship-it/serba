# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['DependencyProxyBlob'], feature_category: :virtual_registry do
  it 'includes dependency proxy blob fields' do
    expected_fields = %w[
      file_name size created_at updated_at
    ]

    expect(described_class).to include_graphql_fields(*expected_fields)
  end
end

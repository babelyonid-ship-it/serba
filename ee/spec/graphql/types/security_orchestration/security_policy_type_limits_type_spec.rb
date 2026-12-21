# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['SecurityPolicyTypeLimits'], feature_category: :security_policy_management do
  specify { expect(described_class.graphql_name).to eq('SecurityPolicyTypeLimits') }

  it 'has the expected fields' do
    expect(described_class).to have_graphql_fields(:max_allowed, :max_active_reached).only
  end

  specify { expect(described_class.fields['maxAllowed']).to have_non_null_graphql_type(GraphQL::Types::Int) }
  specify { expect(described_class.fields['maxActiveReached']).to have_non_null_graphql_type(GraphQL::Types::Boolean) }
end

# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['ScanExecutionPolicyLimits'], feature_category: :security_policy_management do
  using RSpec::Parameterized::TableSyntax

  specify { expect(described_class.graphql_name).to eq('ScanExecutionPolicyLimits') }

  it 'has the expected fields' do
    expect(described_class).to have_graphql_fields(:max_allowed, :max_active_reached, :max_actions, :max_schedules)
      .only
  end

  where(:field_name, :type) do
    :maxAllowed       | GraphQL::Types::Int
    :maxActiveReached | GraphQL::Types::Boolean
    :maxActions       | GraphQL::Types::Int
    :maxSchedules     | GraphQL::Types::Int
  end

  with_them do
    specify { expect(described_class.fields[field_name.to_s]).to have_non_null_graphql_type(type) }
  end
end

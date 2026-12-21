# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['CiGroupVariableConnection'], feature_category: :pipeline_composition do
  include GraphqlHelpers

  it 'has the expected fields' do
    expected_fields = %i[limit page_info edges nodes]

    expect(described_class).to have_graphql_fields(*expected_fields)
  end

  describe '#limit' do
    let_it_be(:group) { create(:group) }

    let(:connection) { instance_double(GraphQL::Pagination::Connection, parent: group) }

    before do
      stub_feature_flags(ci_variable_count_limit_override: false)
      group.actual_limits.update!(group_ci_variables: 10, ci_group_variables_count: 5)
    end

    it 'returns the limit enforced for the group' do
      expect(resolve_field(:limit, connection)).to eq(5)
    end
  end
end

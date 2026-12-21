# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['CiProjectVariableConnection'], feature_category: :pipeline_composition do
  include GraphqlHelpers

  it 'has the expected fields' do
    expected_fields = %i[limit page_info edges nodes]

    expect(described_class).to have_graphql_fields(*expected_fields)
  end

  describe '#limit' do
    let_it_be(:project) { create(:project) }

    let(:connection) { instance_double(GraphQL::Pagination::Connection, parent: project) }

    before do
      stub_feature_flags(ci_variable_count_limit_override: false)
      project.actual_limits.update!(project_ci_variables: 10, ci_project_variables_count: 5)
    end

    it 'returns the limit enforced for the project' do
      expect(resolve_field(:limit, connection)).to eq(5)
    end
  end
end

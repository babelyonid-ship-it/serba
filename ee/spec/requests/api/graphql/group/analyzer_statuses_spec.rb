# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.group(fullPath).analyzerStatuses', feature_category: :security_asset_inventories do
  include GraphqlHelpers

  let_it_be(:group) { create(:group) }
  let_it_be(:user) { create(:user, developer_of: group) }
  let_it_be(:analyzer_status) { create(:analyzer_namespace_status, group: group, analyzer_type: :sast, success: 2) }

  let(:query) do
    graphql_query_for(:group, { full_path: group.full_path },
      query_graphql_field(:analyzer_statuses, {}, 'analyzerType success'))
  end

  let(:boundary_object) { group }
  let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

  before do
    stub_licensed_features(security_inventory: true)
  end

  it_behaves_like 'authorizing granular token permissions for GraphQL', %i[read_group read_security_dashboard]

  it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
    %i[read_group read_security_dashboard] do
    let(:skipped_data_path) { %i[group analyzer_statuses success] }
  end

  it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_group do
    let(:parent_data_path) { %i[group] }
    let(:field_data_path) { %i[group analyzer_statuses] }
  end
end

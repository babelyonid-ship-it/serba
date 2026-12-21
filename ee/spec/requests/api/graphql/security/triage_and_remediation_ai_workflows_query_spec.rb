# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Triage and remediation queries with an ai_workflows token', feature_category: :security_asset_inventories do
  include GraphqlHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group, developers: [user]) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:oauth_access_token) { create(:oauth_access_token, user: user, scopes: [:ai_workflows]) }

  let_it_be(:filter) do
    create(:security_inventory_filters, project: project, triage_capabilities: { sast_false_positive: [true, true] })
  end

  let(:trigger_types) { Security::TriageCoverage::CapabilityBitmask.trigger_types.map { |type| type.to_s.upcase } }

  let(:query) do
    <<~GRAPHQL
      query TriageAndRemediation($groupPath: ID!, $projectPath: ID!) {
        group(fullPath: $groupPath) {
          id
          triageAndRemediationCoverageCounters {
            enabledCount autoCount flowMissingCount needsAttentionCount notEnabledCount
          }
          triageAndRemediationFlowStatuses { triggerType flowStatus flowName }
        }
        project(fullPath: $projectPath) {
          id
          triageAndRemediationCoverage { capabilities { triggerType enabled runMode flowStatus } }
        }
      }
    GRAPHQL
  end

  before do
    stub_licensed_features(security_scan_profiles: true, ai_features: true, ai_workflows: true)
  end

  it 'returns the group counters, flow statuses, and project coverage', :aggregate_failures do
    post_graphql(
      query,
      variables: { groupPath: group.full_path, projectPath: project.full_path },
      token: { oauth_access_token: }
    )

    expect(graphql_errors).to be_nil
    expect(graphql_data_at(:group, :triage_and_remediation_coverage_counters).values).to all(be_an(Integer))
    expect(graphql_data_at(:group, :triage_and_remediation_flow_statuses).pluck('triggerType'))
      .to match_array(trigger_types)
    expect(graphql_data_at(:project, :triage_and_remediation_coverage, :capabilities)).to include(
      a_hash_including('triggerType' => 'SAST_FALSE_POSITIVE', 'enabled' => true, 'runMode' => 'AUTO')
    )
    expect(graphql_data_at(:project, :triage_and_remediation_coverage, :capabilities).pluck('triggerType'))
      .to match_array(trigger_types)
  end
end

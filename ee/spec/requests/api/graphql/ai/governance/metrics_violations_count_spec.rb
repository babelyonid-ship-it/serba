# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Querying the aiGovernanceMetrics violationsCount', :click_house,
  feature_category: :compliance_management do
  include GraphqlHelpers

  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:member_role) { create(:member_role, :guest, :read_agent_artifacts, namespace: group) }
  let_it_be(:user) { create(:user) }
  let_it_be(:membership) { create(:group_member, :guest, member_role: member_role, user: user, group: group) }

  let(:parent_type) { :group }
  let(:container) { group }
  let(:query) do
    graphql_query_for(parent_type, { full_path: container.full_path },
      query_graphql_field(:ai_governance_metrics, { timeframe: :LAST_7_DAYS }, 'violationsCount'))
  end

  let(:violations_count) { graphql_data_at(parent_type, :ai_governance_metrics, :violations_count) }

  before do
    stub_feature_flags(ai_governance_session_gate: false)
    stub_licensed_features(
      custom_roles: true,
      group_level_compliance_dashboard: true,
      project_level_compliance_dashboard: true
    )
    allow(::Gitlab::ClickHouse).to receive(:enabled_for_analytics?).and_return(true)

    clickhouse_fixture(:ai_audit_events, [
      event_row(created_at: '2026-07-01 10:00:00'),
      event_row(created_at: '2026-07-02 09:00:00'),
      event_row(created_at: '2026-07-02 09:30:00', event_name: 'ai_tool_invoked'),
      # previous window
      event_row(created_at: '2026-06-20 10:00:00')
    ])
  end

  around do |example|
    travel_to(Time.utc(2026, 7, 3, 15, 30)) { example.run }
  end

  def event_row(created_at:, event_name: ::AuditEvents::AiAuditEvent::COMPLIANCE_VIOLATION_EVENT_NAME)
    {
      id: SecureRandom.uuid,
      event_name: event_name,
      created_at: created_at,
      author_id: user.id,
      workflow_id: 1,
      traversal_path: project.project_namespace.traversal_path(with_organization: true)
    }
  end

  it 'counts the violations in the timeframe', :aggregate_failures do
    post_graphql(query, current_user: user)

    expect(graphql_errors).to be_nil
    expect(violations_count).to eq(2)
  end

  it 'attributes the count query to the top-level group in the ClickHouse log comment' do
    comments = []
    allow(ClickHouse::Client).to receive(:select).and_wrap_original do |original, query, *args, **kwargs|
      sql = query.respond_to?(:to_sql) ? query.to_sql : query.to_s
      comments << Gitlab::Json::SafeParser.parse(ClickHouse::HttpClient.log_comment) if sql.include?('violations_count')
      original.call(query, *args, **kwargs)
    end

    post_graphql(query, current_user: user)

    expect(comments).to contain_exactly(include('root_namespace_id' => group.id))
  end

  context 'for a project' do
    let(:parent_type) { :project }
    let(:container) { project }

    it 'counts the violations in the project', :aggregate_failures do
      post_graphql(query, current_user: user)

      expect(graphql_errors).to be_nil
      expect(violations_count).to eq(2)
    end
  end

  context 'when violationsCount is not selected' do
    let(:query) do
      graphql_query_for(parent_type, { full_path: container.full_path },
        query_graphql_field(:ai_governance_metrics, { timeframe: :LAST_7_DAYS }, 'sessions { count }'))
    end

    it 'does not count the violations' do
      expect(::Ai::Governance::MetricsService).to receive(:new)
        .with(anything, hash_including(violations: false)).and_call_original

      post_graphql(query, current_user: user)
    end
  end

  context 'when the ai_governance_violations feature flag is disabled' do
    before do
      stub_feature_flags(ai_governance_violations: false)
    end

    it 'returns null and does not count the violations', :aggregate_failures do
      expect(::Ai::Governance::MetricsService).to receive(:new)
        .with(anything, hash_including(violations: false)).and_call_original

      post_graphql(query, current_user: user)

      expect(graphql_errors).to be_nil
      expect(violations_count).to be_nil
    end
  end
end

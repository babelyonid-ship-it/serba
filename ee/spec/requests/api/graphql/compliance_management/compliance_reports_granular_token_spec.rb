# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Compliance reports with a granular personal access token', feature_category: :compliance_management do
  include GraphqlHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group, owners: user) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:framework) { create(:compliance_framework, namespace: group) }
  let_it_be(:requirement) { create(:compliance_requirement, namespace: group, framework: framework) }
  let_it_be(:control) { create(:compliance_requirements_control, compliance_requirement: requirement) }
  let_it_be(:audit_event) { create(:audit_events_project_audit_event, project_id: project.id) }

  let_it_be(:adherence) do
    create(:compliance_standards_adherence, :gitlab, project: project,
      check_name: :prevent_approval_by_merge_request_author)
  end

  let_it_be(:requirement_status) do
    create(:project_requirement_compliance_status, compliance_requirement: requirement, project: project)
  end

  let_it_be(:control_status) do
    create(:project_control_compliance_status, project: project, compliance_requirement: requirement,
      compliance_requirements_control: control)
  end

  let_it_be(:violation) do
    create(:project_compliance_violation, namespace: group, project: project, compliance_control: control,
      audit_event_id: audit_event.id, audit_event_table_name: :project_audit_events)
  end

  let(:boundary_object) { group }
  let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

  before do
    stub_licensed_features(
      group_level_compliance_adherence_report: true,
      group_level_compliance_violations_report: true,
      project_level_compliance_adherence_report: true,
      project_level_compliance_violations_report: true
    )
  end

  # 'authorizing granular token permissions' also passes when a list comes back empty, so each list
  # checks that a token holding both permissions gets the record.
  shared_examples 'returning the record to a token that holds the permission' do |permissions|
    let(:pat) do
      assignables = permissions.map do |permission|
        ::Authz::PermissionGroups::Assignable.preferred_for_permission(permission).name
      end

      create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(boundary_object), permissions: assignables)
    end

    it 'returns the record', :aggregate_failures do
      request

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(*field_data_path, :nodes, :id)).to contain_exactly(record.to_global_id.to_s)
    end
  end

  describe 'Project.complianceStandardsAdherence' do
    let(:query) { project_query(:compliance_standards_adherence) }
    let(:parent_data_path) { %i[project] }
    let(:field_data_path) { %i[project complianceStandardsAdherence] }
    let(:record) { adherence }

    it_behaves_like 'authorizing granular token permissions for GraphQL',
      %i[read_project read_compliance_adherence_report]

    it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_project

    it_behaves_like 'returning the record to a token that holds the permission',
      %i[read_project read_compliance_adherence_report]

    context 'when the token covers only the project' do
      let(:boundary_object) { project }

      it_behaves_like 'authorizing granular token permissions for GraphQL',
        %i[read_project read_compliance_adherence_report]

      it_behaves_like 'returning the record to a token that holds the permission',
        %i[read_project read_compliance_adherence_report]
    end
  end

  describe 'Project.complianceControlStatus' do
    let(:query) { project_query(:compliance_control_status) }
    let(:parent_data_path) { %i[project] }
    let(:field_data_path) { %i[project complianceControlStatus] }
    let(:record) { control_status }

    it_behaves_like 'authorizing granular token permissions for GraphQL',
      %i[read_project read_compliance_adherence_report]

    it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_project

    it_behaves_like 'returning the record to a token that holds the permission',
      %i[read_project read_compliance_adherence_report]
  end

  describe 'Project.complianceRequirementStatuses' do
    let(:query) { project_query(:compliance_requirement_statuses) }
    let(:parent_data_path) { %i[project] }
    let(:field_data_path) { %i[project complianceRequirementStatuses] }
    let(:record) { requirement_status }

    it_behaves_like 'authorizing granular token permissions for GraphQL',
      %i[read_project read_compliance_adherence_report]

    it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_project

    it_behaves_like 'returning the record to a token that holds the permission',
      %i[read_project read_compliance_adherence_report]
  end

  describe 'Group.projectComplianceStandardsAdherence' do
    let(:query) { group_query(:project_compliance_standards_adherence) }
    let(:parent_data_path) { %i[group] }
    let(:field_data_path) { %i[group projectComplianceStandardsAdherence] }
    let(:record) { adherence }

    it_behaves_like 'authorizing granular token permissions for GraphQL',
      %i[read_group read_compliance_adherence_report]

    it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_group

    it_behaves_like 'returning the record to a token that holds the permission',
      %i[read_group read_compliance_adherence_report]
  end

  describe 'Group.projectComplianceRequirementsStatus' do
    let(:query) { group_query(:project_compliance_requirements_status) }
    let(:parent_data_path) { %i[group] }
    let(:field_data_path) { %i[group projectComplianceRequirementsStatus] }
    let(:record) { requirement_status }

    it_behaves_like 'authorizing granular token permissions for GraphQL',
      %i[read_group read_compliance_adherence_report]

    it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_group

    it_behaves_like 'returning the record to a token that holds the permission',
      %i[read_group read_compliance_adherence_report]
  end

  describe 'Group.projectComplianceViolations' do
    let(:query) { group_query(:project_compliance_violations) }
    let(:parent_data_path) { %i[group] }
    let(:field_data_path) { %i[group projectComplianceViolations] }
    let(:record) { violation }

    it_behaves_like 'authorizing granular token permissions for GraphQL',
      %i[read_group read_compliance_violations_report]

    it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_group

    it_behaves_like 'returning the record to a token that holds the permission',
      %i[read_group read_compliance_violations_report]
  end

  describe 'Query.projectComplianceViolation' do
    let(:query) do
      graphql_query_for(:project_compliance_violation, { id: violation.to_global_id.to_s }, 'id auditEvent { id }')
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL', :read_compliance_violations_report

    context 'when the token covers only the project' do
      let(:boundary_object) { project }

      it_behaves_like 'authorizing granular token permissions for GraphQL', :read_compliance_violations_report
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
      :read_compliance_violations_report do
      let(:skipped_data_path) { %i[projectComplianceViolation auditEvent id] }
    end
  end

  def project_query(field)
    graphql_query_for(:project, { full_path: project.full_path }, query_nodes(field, :id))
  end

  def group_query(field)
    graphql_query_for(:group, { full_path: group.full_path }, query_nodes(field, :id))
  end
end

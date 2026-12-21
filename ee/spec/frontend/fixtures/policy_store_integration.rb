# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Policy store Integration (GraphQL fixtures)', type: :request,
  feature_category: :security_policy_management do
  include GraphqlHelpers
  include JavaScriptFixturesHelpers
  include_context 'with the policy store experiment active'

  base_output_path = 'graphql/policy_store/integration/'

  # POLICIES_PER_PAGE, EVALUATIONS_COUNT_LIMIT and EVALUATIONS_PAGE_SIZE in the frontend.
  policies_per_page = 20
  evaluations_count_limit = 1000
  evaluations_page_size = 20

  let_it_be(:organization) { create(:organization) }
  let_it_be(:owner) { create(:user, :organization_owner, organizations: [organization]) }
  let_it_be(:group) { create(:group, organization: organization, owners: owner) }
  let_it_be(:project) { create(:project, group: group, organization: organization) }
  let_it_be(:subgroup) { create(:group, parent: group, organization: organization) }

  let_it_be(:organization_policy_name) { 'Require approval for deployments' }
  let_it_be(:group_policy_name) { 'Audit new projects' }
  let_it_be(:subgroup_policy_name) { 'Audit new subgroup projects' }

  let(:organization_variables) { { id: organization.to_global_id.to_s } }
  let(:group_variables) { { fullPath: group.full_path } }
  let(:project_variables) { { fullPath: project.full_path } }
  let(:evaluations_variables) do
    { evaluatedAfter: 6.days.ago.beginning_of_day.iso8601, limit: evaluations_count_limit }
  end

  # Through the store rather than the factory, so each rule carries the rego the store compiles.
  # The services would refuse here: the experiment stubs only apply from `before` on.
  before_all do
    create_policy(organization_id: organization.id, name: organization_policy_name, mode: 'enforce',
      trigger_type: 'deployment_requested', actions: [{ 'type' => 'require_approval' }])
    # A group's policy needs a trigger whose context carries the project's group hierarchy.
    create_policy(organization_id: organization.id, namespace_id: group.id, name: group_policy_name,
      mode: 'audit', trigger_type: 'project.after_create', actions: [{ 'type' => 'log_audit_trail' }])
    # A sibling of the project: the group lists it, the project must not.
    create_policy(organization_id: organization.id, namespace_id: subgroup.id, name: subgroup_policy_name,
      mode: 'audit', trigger_type: 'project.after_create', actions: [{ 'type' => 'log_audit_trail' }])
  end

  before do
    opt_organization_into_policy_store!(organization)
    opt_root_group_into_policy_store!(group)
  end

  def create_policy(**attributes)
    # rubocop:disable Rails/SaveBang -- not ActiveRecord; the store has no create!
    ::Gitlab::PolicyStore.create({
      rules: [{ 'type' => 'custom', 'value' => 'package governance' }],
      **attributes
    })
    # rubocop:enable Rails/SaveBang
  end

  def record(document, variables, current_user: owner)
    query = get_graphql_query_as_string("policy_store/graphql/#{document}", ee: true)

    post_graphql(query, current_user: current_user, variables: variables)

    expect_graphql_errors_to_be_empty
  end

  def policy_names(container)
    graphql_data_at(container, :policyStore, :policies, :nodes).pluck('name')
  end

  def catalog_ids(container)
    graphql_data_at(container, :policyStore, :triggers).pluck('id')
  end

  def policy_id(name)
    ::Govern::Policy.find_by!(organization_id: organization.id, name: name).id.to_s
  end

  # A gate that is off answers `policyStore: null` with no error, so each example pins the data.
  describe GraphQL::Query do
    it "#{base_output_path}get_policy_store_policies.query.graphql.json" do
      record('get_policy_store_policies.query.graphql', organization_variables.merge(first: policies_per_page))

      expect(policy_names(:organization)).to eq([organization_policy_name, group_policy_name, subgroup_policy_name])
    end

    it "#{base_output_path}get_namespace_policy_store_policies.query.graphql.json" do
      record('get_namespace_policy_store_policies.query.graphql', group_variables.merge(first: policies_per_page))

      expect(policy_names(:namespace)).to eq([organization_policy_name, group_policy_name, subgroup_policy_name])
    end

    # The project list reads the same document; the handler picks this by `fullPath`.
    it "#{base_output_path}by_request/project_policies.query.graphql.json" do
      record('get_namespace_policy_store_policies.query.graphql', project_variables.merge(first: policies_per_page))

      expect(policy_names(:namespace)).to eq([organization_policy_name, group_policy_name])
    end

    it "#{base_output_path}get_policy_store_catalogs.query.graphql.json" do
      record('get_policy_store_catalogs.query.graphql', organization_variables)

      expect(catalog_ids(:organization)).to include('deployment_requested')
    end

    it "#{base_output_path}get_namespace_policy_store_catalogs.query.graphql.json" do
      record('get_namespace_policy_store_catalogs.query.graphql', group_variables)

      expect(catalog_ids(:namespace)).to include('deployment_requested')
    end

    it "#{base_output_path}get_policy_evaluations_count.query.graphql.json" do
      record('get_policy_evaluations_count.query.graphql', organization_variables.merge(evaluations_variables))

      # Null until policy-platform serves evaluations: https://gitlab.com/gitlab-org/primitives/policy-platform/-/issues/26
      expect(graphql_data_at(:organization, :policyStore)).to include('policyEvaluations' => nil)
    end

    it "#{base_output_path}get_namespace_policy_evaluations_count.query.graphql.json" do
      record('get_namespace_policy_evaluations_count.query.graphql', group_variables.merge(evaluations_variables))

      expect(graphql_data_at(:namespace, :policyStore)).to include('policyEvaluations' => nil)
    end

    # The detail and editor pages read one policy through the list document; the handler picks these by `ids`.
    it "#{base_output_path}by_request/group_policy.query.graphql.json" do
      record('get_namespace_policy_store_policies.query.graphql',
        group_variables.merge(ids: [policy_id(group_policy_name)]))

      expect(policy_names(:namespace)).to eq([group_policy_name])
    end

    it "#{base_output_path}by_request/group_inherited_policy.query.graphql.json" do
      record('get_namespace_policy_store_policies.query.graphql',
        group_variables.merge(ids: [policy_id(organization_policy_name)]))

      expect(policy_names(:namespace)).to eq([organization_policy_name])
    end

    it "#{base_output_path}by_request/organization_policy.query.graphql.json" do
      record('get_policy_store_policies.query.graphql',
        organization_variables.merge(ids: [policy_id(organization_policy_name)]))

      expect(policy_names(:organization)).to eq([organization_policy_name])
    end

    it "#{base_output_path}get_policy_evaluations.query.graphql.json" do
      record('get_policy_evaluations.query.graphql',
        organization_variables.merge(policyId: policy_id(organization_policy_name), first: evaluations_page_size))

      expect(graphql_data_at(:organization, :policyStore)).to include('policyEvaluations' => nil)
    end

    it "#{base_output_path}get_namespace_policy_evaluations.query.graphql.json" do
      record('get_namespace_policy_evaluations.query.graphql',
        group_variables.merge(policyId: policy_id(group_policy_name), first: evaluations_page_size))

      expect(graphql_data_at(:namespace, :policyStore)).to include('policyEvaluations' => nil)
    end

    # The editor's save; the handler picks these by container, so each describes the policy that page edits.
    it "#{base_output_path}by_request/group_policy_update.mutation.graphql.json" do
      record('govern_policy_update.mutation.graphql',
        { groupPath: group.full_path, policyId: policy_id(group_policy_name), name: "#{group_policy_name} (renamed)" })

      expect(graphql_data_at(:governPolicyUpdate)).to include('errors' => [])
      expect(graphql_data_at(:governPolicyUpdate, :policy, :name)).to eq("#{group_policy_name} (renamed)")
    end

    it "#{base_output_path}by_request/organization_policy_update.mutation.graphql.json" do
      record('govern_policy_update.mutation.graphql',
        { organizationId: organization.to_global_id.to_s, policyId: policy_id(organization_policy_name),
          name: "#{organization_policy_name} (renamed)" })

      expect(graphql_data_at(:governPolicyUpdate)).to include('errors' => [])
      expect(graphql_data_at(:governPolicyUpdate, :policy, :name)).to eq("#{organization_policy_name} (renamed)")
    end
  end

  describe 'as a user who cannot read the policies, answered with null rather than an error' do
    let_it_be(:group_reporter) { create(:user, reporter_of: group) }
    let_it_be(:organization_user) { create(:user, organizations: [organization]) }

    variants_path = "#{base_output_path}variants/"

    it "#{variants_path}get_policy_store_policies_denied.query.graphql.json" do
      record('get_policy_store_policies.query.graphql', organization_variables.merge(first: policies_per_page),
        current_user: organization_user)

      expect(graphql_data_at(:organization, :policyStore)).to include('policies' => nil)
    end

    # Serves the project list too: the same document and resolver deny a project the same way.
    it "#{variants_path}get_namespace_policy_store_policies_denied.query.graphql.json" do
      record('get_namespace_policy_store_policies.query.graphql', group_variables.merge(first: policies_per_page),
        current_user: group_reporter)

      expect(graphql_data_at(:namespace, :policyStore)).to include('policies' => nil)
    end

    it "#{variants_path}get_policy_evaluations_count_denied.query.graphql.json" do
      record('get_policy_evaluations_count.query.graphql', organization_variables.merge(evaluations_variables),
        current_user: organization_user)

      expect(graphql_data_at(:organization, :policyStore)).to include('policyEvaluations' => nil)
    end

    it "#{variants_path}get_namespace_policy_evaluations_count_denied.query.graphql.json" do
      record('get_namespace_policy_evaluations_count.query.graphql', group_variables.merge(evaluations_variables),
        current_user: group_reporter)

      expect(graphql_data_at(:namespace, :policyStore)).to include('policyEvaluations' => nil)
    end
  end

  describe 'the create permission of the group list' do
    let_it_be(:auditor) { create(:user, :auditor) }

    def create_govern_policy
      graphql_data_at(:namespace, :userPermissions, :createGovernPolicy)
    end

    # Restated: a second stub_licensed_features call drops the features stubbed before it.
    before do
      stub_licensed_features(security_orchestration_policies: true, auditor_user: true)
    end

    it "#{base_output_path}get_policy_store_namespace_permissions.query.graphql.json" do
      record('get_policy_store_namespace_permissions.query.graphql', group_variables)

      expect(create_govern_policy).to be(true)
    end

    # An auditor reads the store but cannot write it, so the list it pairs with stays readable.
    it "#{base_output_path}variants/get_policy_store_namespace_permissions_cannot_create.query.graphql.json" do
      record('get_policy_store_namespace_permissions.query.graphql', group_variables, current_user: auditor)

      expect(create_govern_policy).to be(false)
    end
  end
end

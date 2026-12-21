# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Security policies Integration (GraphQL fixtures)', type: :request,
  feature_category: :security_policy_management do
  include GraphqlHelpers
  include JavaScriptFixturesHelpers

  let_it_be(:owner) { create(:user) }
  let_it_be(:group) { create(:group, owners: owner) }

  let_it_be(:personal_project) { create(:project, :repository, owners: owner) }

  let_it_be(:ci_file_path) { '.gitlab-ci.yml' }

  # The single project getGroupProjectsCount asserts on, and the one the pipeline execution
  # editor picks its CI file from. Needs a repository: the query selects `repository { rootRef }`.
  let_it_be(:group_project) do
    create(:project, :repository, group: group).tap do |project|
      project.repository.create_file(
        owner,
        ci_file_path,
        'stages: [test]',
        message: 'Add a CI configuration',
        branch_name: project.default_branch_or_main
      )
    end
  end

  # Instance-level because RolesFinder ignores namespace scoping on self-managed, and
  # DEVELOPER because it is the lowest base access level `isRoleApprover` accepts.
  let_it_be(:custom_role) { create(:member_role, :instance, :developer, name: 'Custom approver') }

  # Three-way coupling: `test_setup.js` mounts the editor on this policy and the
  # update_policy fixture below stands in for saving it, so both need the same name.
  let_it_be(:edited_policy_name) { 'Run DAST in every pipeline' }

  # The disabled one is new coverage for the status column.
  let_it_be(:policy_yaml) do
    build(:orchestration_policy_yaml,
      scan_execution_policy: [
        build(:scan_execution_policy, name: edited_policy_name),
        build(:scan_execution_policy, name: 'Disabled DAST policy', enabled: false)
      ],
      approval_policy: [
        build(:approval_policy, name: 'critical vulnerability CS approvals')
      ])
  end

  # One commit gives every policy the same `updatedAt`, so GlTable's stable sort preserves
  # the app's own grouping order. `freeze: false` is for the create_merge_request example,
  # which writes to this project from inside the example rather than here.
  let_it_be(:policy_management_project, freeze: false) do
    create(:project, :repository, owners: owner).tap do |spp|
      spp.repository.create_file(
        owner,
        Security::OrchestrationPolicyConfiguration::POLICY_PATH,
        policy_yaml,
        message: 'Add security policies',
        branch_name: spp.default_branch_or_main
      )
    end
  end

  let_it_be(:project_policy_configuration) do
    create(:security_orchestration_policy_configuration,
      security_policy_management_project: policy_management_project,
      project: personal_project)
  end

  let_it_be(:group_policy_configuration) do
    create(:security_orchestration_policy_configuration, :namespace,
      security_policy_management_project: policy_management_project,
      namespace: group)
  end

  # Named for what the policy factory writes into its DAST action: the editor resolves the
  # action's profiles out of these lists, so a mismatch leaves its selectors empty.
  let_it_be(:dast_site_profile) do
    create(:dast_site_profile, name: 'Site Profile', project: personal_project)
  end

  let_it_be(:dast_scanner_profile) do
    create(:dast_scanner_profile, name: 'Scanner Profile', project: personal_project)
  end

  before do
    stub_licensed_features(security_orchestration_policies: true, security_on_demand_scans: true,
      custom_roles: true)
  end

  base_output_path = 'graphql/security_policies/integration/'
  queries_path = 'security_orchestration/graphql/queries/'
  mutations_path = 'security_orchestration/graphql/mutations/'
  dast_queries_path = 'security_configuration/dast_profiles/graphql/'

  # Pinned here so a fixture change fails in this job rather than in the jest one.
  def expected_policies
    [
      { 'name' => 'Run DAST in every pipeline', 'type' => 'scan_execution_policy', 'enabled' => true },
      { 'name' => 'Disabled DAST policy', 'type' => 'scan_execution_policy', 'enabled' => false },
      { 'name' => 'critical vulnerability CS approvals', 'type' => 'approval_policy', 'enabled' => true }
    ]
  end

  def rendered_policies
    graphql_data_at(:namespace, :securityPolicies, :nodes).map { |node| node.slice('name', 'type', 'enabled') }
  end

  # Pinned so a change to PolicyScopeAttributes fails here rather than in the jest job.
  def expected_attribute_scope_fields
    %w[includingBusinessImpactAttributes excludingBusinessImpactAttributes
      includingApplicationAttributes excludingApplicationAttributes
      includingBusinessUnitAttributes excludingBusinessUnitAttributes
      includingExposureAttributes excludingExposureAttributes]
  end

  def expect_attribute_scopes_to_be_present_and_empty
    scopes = graphql_data_at(:namespace, :securityPolicies, :nodes).map do |node|
      node['policyScope'].to_h.select { |field, _| field.end_with?('Attributes') }
    end

    expect(scopes.size).to eq(expected_policies.size)
    expect(scopes.map(&:keys)).to all(match_array(expected_attribute_scope_fields))
    # None of these policies scopes on an attribute, so every connection resolves empty.
    expect(scopes.flat_map(&:values)).to all(include('count' => 0))
  end

  describe GraphQL::Query do
    it "#{base_output_path}project_security_policies.query.graphql.json" do
      query = get_graphql_query_as_string("#{queries_path}project_security_policies.query.graphql", ee: true)

      post_graphql(query, current_user: owner, variables: {
        fullPath: personal_project.full_path,
        relationship: 'INHERITED',
        includeAttributeScopes: true
      })

      expect_graphql_errors_to_be_empty
      expect(rendered_policies).to eq(expected_policies)
      expect_attribute_scopes_to_be_present_and_empty
    end

    it "#{base_output_path}group_security_policies.query.graphql.json" do
      query = get_graphql_query_as_string("#{queries_path}security_policies.query.graphql", ee: true)

      post_graphql(query, current_user: owner, variables: {
        fullPath: group.full_path,
        relationship: 'INHERITED',
        includeAttributeScopes: true
      })

      expect_graphql_errors_to_be_empty
      expect(rendered_policies).to eq(expected_policies)
      expect_attribute_scopes_to_be_present_and_empty
    end

    # Named for the operation, not the query filename: loadFixturesMap keys on the former.
    it "#{base_output_path}get_group_projects_count.query.graphql.json" do
      query = get_graphql_query_as_string("#{queries_path}get_group_project_count.query.graphql", ee: true)

      post_graphql(query, current_user: owner, variables: { fullPath: group.full_path })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:group, :projects, :count)).to eq(1)
    end

    it "#{base_output_path}get_spp_linked_projects_groups.query.graphql.json" do
      query = get_graphql_query_as_string("#{queries_path}get_spp_linked_projects_groups.graphql", ee: true)

      post_graphql(query, current_user: owner, variables: { fullPath: personal_project.full_path })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :id)).to eq(personal_project.to_global_id.to_s)
      # The namespace being viewed is not itself a policy project, so both are empty.
      expect(graphql_data_at(:project, :securityPolicyProjectLinkedProjects, :nodes)).to be_empty
      expect(graphql_data_at(:project, :securityPolicyProjectLinkedGroups, :nodes)).to be_empty
    end

    # The edited policy's DAST action mounts the profile selectors, which query both lists.
    it "#{base_output_path}dast_site_profiles.query.graphql.json" do
      query = get_graphql_query_as_string("#{dast_queries_path}dast_site_profiles.query.graphql", ee: true)

      post_graphql(query, current_user: owner, variables: { fullPath: personal_project.full_path, first: 20 })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :siteProfiles, :nodes).pluck('profileName')).to eq([dast_site_profile.name])
    end

    it "#{base_output_path}dast_scanner_profiles.query.graphql.json" do
      query = get_graphql_query_as_string("#{dast_queries_path}dast_scanner_profiles.query.graphql", ee: true)

      post_graphql(query, current_user: owner, variables: { fullPath: personal_project.full_path, first: 20 })

      expect_graphql_errors_to_be_empty
      profile_names = graphql_data_at(:project, :scannerProfiles, :nodes).pluck('profileName')
      expect(profile_names).to eq([dast_scanner_profile.name])
    end

    # Both editors search members shortly after mount, so a spec that outlives the 250ms
    # debounce trips the missing-handler guard without this.
    it "#{base_output_path}search_project_members.query.graphql.json" do
      query = get_graphql_query_as_string('graphql_shared/queries/project_user_members_search.query.graphql')

      post_graphql(query, current_user: owner, variables: {
        fullPath: personal_project.full_path,
        search: ''
      })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :projectMembers, :nodes)).to be_present
    end

    # The same pickers search group members at group level, so those mounts need this.
    it "#{base_output_path}group_users_search.query.graphql.json" do
      query = get_graphql_query_as_string('graphql_shared/queries/group_users_search.query.graphql')

      post_graphql(query, current_user: owner, variables: {
        fullPath: group.full_path,
        search: ''
      })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:namespace, :users, :nodes)).to be_present
    end

    # The group approver picker lists every group the user can see, since the editor
    # dataset enables global group approvers. The approval rule-mode spec picks this group.
    it "#{base_output_path}get_namespace_groups.query.graphql.json" do
      query = get_graphql_query_as_string("#{queries_path}get_namespace_groups.query.graphql", ee: true)

      post_graphql(query, current_user: owner, variables: { search: '' })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:groups, :nodes).pluck('fullName')).to eq([group.full_name])
    end

    # The approver selector asks for custom roles on mount, same story as the member search.
    it "#{base_output_path}project_custom_roles.query.graphql.json" do
      query = get_graphql_query_as_string("#{queries_path}project_custom_roles.query.graphql", ee: true)

      post_graphql(query, current_user: owner, variables: { fullPath: personal_project.full_path })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :id)).to eq(personal_project.to_global_id.to_s)
      # Null, not an empty list: the field authorizes on read_member_role, which a
      # personal-namespace project cannot grant. This is what the editor really receives.
      expect(graphql_data_at(:project, :memberRoles)).to be_nil
    end

    # The group-level approver selector asks the group for its custom roles instead.
    it "#{base_output_path}group_custom_roles.query.graphql.json" do
      query = get_graphql_query_as_string("#{queries_path}group_custom_roles.query.graphql", ee: true)

      post_graphql(query, current_user: owner, variables: { fullPath: group.full_path })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:group, :id)).to eq(group.to_global_id.to_s)
      expect(graphql_data_at(:group, :memberRoles, :nodes)).to contain_exactly(
        a_hash_including('name' => custom_role.name)
      )
    end

    # The block-group-branch-modification setting queries the SPP, not the edited namespace.
    it "#{base_output_path}get_spp_linked_groups.query.graphql.json" do
      query = get_graphql_query_as_string("#{queries_path}get_spp_linked_groups.graphql", ee: true)

      post_graphql(query, current_user: owner, variables: {
        fullPath: policy_management_project.full_path,
        topLevelOnly: true
      })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :id)).to eq(policy_management_project.to_global_id.to_s)
      # The SPP enforces policies on `group`, the one exception the setting can offer.
      expect(graphql_data_at(:project, :securityPolicyProjectLinkedGroups, :nodes)).to contain_exactly(
        a_hash_including('fullPath' => group.full_path)
      )
    end

    # Editing a pipeline execution policy resolves its CI file's project, which is this one.
    it "#{base_output_path}get_project_id.query.graphql.json" do
      query = get_graphql_query_as_string("#{queries_path}get_project_id.query.graphql", ee: true)

      post_graphql(query, current_user: owner, variables: { fullPath: group_project.full_path })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :id)).to eq(group_project.to_global_id.to_s)
    end

    # Backs the dropdown the pipeline execution editor picks the CI file's project from.
    it "#{base_output_path}get_group_projects.query.graphql.json" do
      query = get_graphql_query_as_string("#{queries_path}get_group_projects.query.graphql", ee: true)

      post_graphql(query, current_user: owner, variables: { fullPath: group.full_path })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:group, :projects, :nodes).pluck('fullPath')).to eq([group_project.full_path])
    end

    # A non-empty `nodes` is what `doesFileExist` reads as "the file exists".
    it "#{base_output_path}get_file.query.graphql.json" do
      query = get_graphql_query_as_string("#{queries_path}get_file.query.graphql", ee: true)

      post_graphql(query, current_user: owner, variables: {
        fullPath: group_project.full_path,
        filePath: ci_file_path,
        ref: nil
      })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :repository, :blobs, :nodes).size).to eq(1)
    end

    # Both settings default to 0 (no limit); the variants in `security_policy_limits.js` build on these.
    it "#{base_output_path}security_policy_limits.query.graphql.json" do
      stub_application_setting(scan_execution_policies_action_limit: 10, scan_execution_policies_schedule_limit: 5)
      query = get_graphql_query_as_string("#{queries_path}security_policy_limits.query.graphql", ee: true)

      post_graphql(query, current_user: owner, variables: { fullPath: personal_project.full_path })

      expect_graphql_errors_to_be_empty
      type_limits = { 'maxAllowed' => 5, 'maxActiveReached' => false, '__typename' => 'SecurityPolicyTypeLimits' }

      expect(graphql_data_at(:namespace, :securityPolicyLimits)).to eq(
        'scanExecution' => type_limits.merge(
          'maxActions' => 10, 'maxSchedules' => 5, '__typename' => 'ScanExecutionPolicyLimits'
        ),
        'approval' => type_limits,
        'pipelineExecution' => type_limits,
        'vulnerabilityManagement' => type_limits,
        '__typename' => 'SecurityPolicyLimits'
      )
    end

    context 'with policies scoped by every scope kind' do
      # Top-level, because PolicyScopeFetcher resolves scoped records only inside the
      # queried container's root ancestor, and its own, so the base fixtures stay unchanged.
      let_it_be(:scoped_group) { create(:group, name: 'Scoped group', owners: owner) }
      let_it_be(:scoped_subgroup_a) { create(:group, name: 'Scoped subgroup A', parent: scoped_group) }
      let_it_be(:scoped_subgroup_b) { create(:group, name: 'Scoped subgroup B', parent: scoped_group) }
      let_it_be(:scoped_framework_a) { create(:compliance_framework, name: 'GDPR', namespace: scoped_group) }
      let_it_be(:scoped_framework_b) { create(:compliance_framework, :sox, namespace: scoped_group) }

      # A project only lists the policies that apply to it, so the queried project A sits
      # in subgroup A, carries GDPR and is never excluded: every scoped policy reaches it.
      let_it_be(:scoped_project_a) do
        create(:project, name: 'Scoped project A', group: scoped_subgroup_a).tap do |project|
          create(:compliance_framework_project_setting, project: project,
            compliance_management_framework: scoped_framework_a)
        end
      end

      let_it_be(:scoped_project_b) { create(:project, name: 'Scoped project B', group: scoped_group) }

      let_it_be(:scoped_policies) do
        [
          scoped_policy('Scoped to compliance frameworks',
            { compliance_frameworks: [{ id: scoped_framework_a.id }, { id: scoped_framework_b.id }] }),
          scoped_policy('Scoped to specific projects',
            { projects: { including: [{ id: scoped_project_a.id }, { id: scoped_project_b.id }] } }),
          scoped_policy('Scoped to all projects except one',
            { projects: { excluding: [{ id: scoped_project_b.id }] } }),
          scoped_policy('Scoped to linked groups',
            { groups: { including: [{ id: scoped_subgroup_a.id }, { id: scoped_subgroup_b.id }] },
              projects: { excluding: [{ id: scoped_project_b.id }] } }),
          scoped_policy('Scoped to included and excluded projects',
            { projects: { including: [{ id: scoped_project_a.id }], excluding: [{ id: scoped_project_b.id }] } })
        ]
      end

      let_it_be(:scoped_policy_project) do
        create(:project, :repository, owners: owner).tap do |spp|
          spp.repository.create_file(
            owner,
            Security::OrchestrationPolicyConfiguration::POLICY_PATH,
            build(:orchestration_policy_yaml, scan_execution_policy: scoped_policies),
            message: 'Add scoped security policies',
            branch_name: spp.default_branch_or_main
          )
        end
      end

      let_it_be(:scoped_policy_configuration) do
        create(:security_orchestration_policy_configuration, :namespace,
          security_policy_management_project: scoped_policy_project,
          namespace: scoped_group)
      end

      # Secret detection, not the factory's DAST action, so no drawer looks up DAST profiles.
      def scoped_policy(name, policy_scope)
        build(:scan_execution_policy, name: name, policy_scope: policy_scope,
          actions: [{ scan: 'secret_detection' }])
      end

      # Sorted: connection order is not the YAML order (frameworks come back newest first).
      def names_of(connection)
        connection['nodes'].pluck('name').sort
      end

      # Pinned so a change to policy scope resolution fails here rather than in the jest job.
      def expected_policy_scopes
        {
          'Scoped to compliance frameworks' => { 'complianceFrameworks' => %w[GDPR SOX] },
          'Scoped to specific projects' => { 'includingProjects' => ['Scoped project A', 'Scoped project B'] },
          'Scoped to all projects except one' => { 'excludingProjects' => ['Scoped project B'] },
          'Scoped to linked groups' => {
            'includingGroups' => ['Scoped subgroup A', 'Scoped subgroup B'],
            'excludingProjects' => ['Scoped project B']
          },
          'Scoped to included and excluded projects' => {
            'includingProjects' => ['Scoped project A'],
            'excludingProjects' => ['Scoped project B']
          }
        }
      end

      def scope_connections
        %w[complianceFrameworks includingProjects excludingProjects includingGroups]
      end

      def rendered_policy_scopes
        graphql_data_at(:namespace, :securityPolicies, :nodes).to_h do |node|
          scope = node['policyScope'].slice(*scope_connections).transform_values { |value| names_of(value) }

          [node['name'], scope.reject { |_, names| names.empty? }]
        end
      end

      it "#{base_output_path}project_security_policies_policy_scopes.query.graphql.json" do
        query = get_graphql_query_as_string("#{queries_path}project_security_policies.query.graphql", ee: true)

        post_graphql(query, current_user: owner, variables: {
          fullPath: scoped_project_a.full_path,
          relationship: 'INHERITED',
          includeAttributeScopes: true
        })

        expect_graphql_errors_to_be_empty
        expect(rendered_policy_scopes).to eq(expected_policy_scopes)
      end

      it "#{base_output_path}group_security_policies_policy_scopes.query.graphql.json" do
        query = get_graphql_query_as_string("#{queries_path}security_policies.query.graphql", ee: true)

        post_graphql(query, current_user: owner, variables: {
          fullPath: scoped_group.full_path,
          relationship: 'INHERITED',
          includeAttributeScopes: true
        })

        expect_graphql_errors_to_be_empty
        expect(rendered_policy_scopes).to eq(expected_policy_scopes)
      end

      # The group list asks for this alongside the policies. Recorded for the same group, or
      # Apollo sees two Group records for one path and refetches the policies.
      it "#{base_output_path}get_group_projects_count_policy_scopes.query.graphql.json" do
        query = get_graphql_query_as_string("#{queries_path}get_group_project_count.query.graphql", ee: true)

        post_graphql(query, current_user: owner, variables: { fullPath: scoped_group.full_path })

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:group, :id)).to eq(scoped_group.to_global_id.to_s)
        expect(graphql_data_at(:group, :projects, :count)).to eq(2)
      end

      # The project list asks for this alongside the policies, so each is recorded for the
      # project its policies fixture is, or Apollo sees two Projects for one path and refetches.
      it "#{base_output_path}get_spp_linked_projects_groups_policy_scopes.query.graphql.json" do
        query = get_graphql_query_as_string("#{queries_path}get_spp_linked_projects_groups.graphql", ee: true)

        post_graphql(query, current_user: owner, variables: { fullPath: scoped_project_a.full_path })

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project, :id)).to eq(scoped_project_a.to_global_id.to_s)
        expect(graphql_data_at(:project, :securityPolicyProjectLinkedProjects, :nodes)).to be_empty
        expect(graphql_data_at(:project, :securityPolicyProjectLinkedGroups, :nodes)).to be_empty
      end

      context 'when the queried projects are security policy projects' do
        # Two linked items is the threshold at which a project renders the policy's scope.
        def link_to_new_project_and_group(spp)
          create(:security_orchestration_policy_configuration,
            security_policy_management_project: spp, project: create(:project, owners: owner))
          create(:security_orchestration_policy_configuration, :namespace,
            security_policy_management_project: spp, namespace: create(:group, owners: owner))
        end

        before_all do
          link_to_new_project_and_group(personal_project)
          link_to_new_project_and_group(scoped_project_a)
        end

        it "#{base_output_path}get_spp_linked_projects_groups_linked.query.graphql.json" do
          query = get_graphql_query_as_string("#{queries_path}get_spp_linked_projects_groups.graphql", ee: true)

          post_graphql(query, current_user: owner, variables: { fullPath: personal_project.full_path })

          expect_graphql_errors_to_be_empty
          expect(graphql_data_at(:project, :id)).to eq(personal_project.to_global_id.to_s)
          expect(graphql_data_at(:project, :securityPolicyProjectLinkedProjects, :nodes).size).to eq(1)
          expect(graphql_data_at(:project, :securityPolicyProjectLinkedGroups, :nodes).size).to eq(1)
        end

        it "#{base_output_path}get_spp_linked_projects_groups_policy_scopes_linked.query.graphql.json" do
          query = get_graphql_query_as_string("#{queries_path}get_spp_linked_projects_groups.graphql", ee: true)

          post_graphql(query, current_user: owner, variables: { fullPath: scoped_project_a.full_path })

          expect_graphql_errors_to_be_empty
          expect(graphql_data_at(:project, :id)).to eq(scoped_project_a.to_global_id.to_s)
          expect(graphql_data_at(:project, :securityPolicyProjectLinkedProjects, :nodes).size).to eq(1)
          expect(graphql_data_at(:project, :securityPolicyProjectLinkedGroups, :nodes).size).to eq(1)
        end
      end

      # The editor's scope dropdowns. Each lists real records under `scoped_group`, the
      # root ancestor the scoped policies resolve inside, so specs pick IDs from them.
      it "#{base_output_path}get_compliance_frameworks_for_dropdown.query.graphql.json" do
        query = get_graphql_query_as_string(
          'security_orchestration/components/policy_editor/scope/graphql/' \
            'get_compliance_frameworks_for_dropdown.query.graphql',
          ee: true
        )

        post_graphql(query, current_user: owner, variables: { fullPath: scoped_group.full_path, withCount: true })

        expect_graphql_errors_to_be_empty
        expect(names_of(graphql_data_at(:namespace, :complianceFrameworks))).to eq(%w[GDPR SOX])
      end

      # The group editor lists the projects of the groups linked to its security policy project.
      it "#{base_output_path}get_spp_linked_groups_projects.query.graphql.json" do
        query = get_graphql_query_as_string("#{queries_path}get_spp_linked_groups_projects.query.graphql", ee: true)

        post_graphql(query, current_user: owner, variables: { fullPath: scoped_policy_project.full_path })

        expect_graphql_errors_to_be_empty
        linked_groups = graphql_data_at(:project, :securityPolicyProjectLinkedGroups, :nodes)
        expect(linked_groups.pluck('name')).to eq([scoped_group.name])
        expect(names_of(linked_groups.first['projects'])).to match_array(['Scoped project A', 'Scoped project B'])
      end

      # The linked groups dropdown offers the linked group and its descendants.
      it "#{base_output_path}get_spp_linked_groups_policy_scopes.query.graphql.json" do
        query = get_graphql_query_as_string("#{queries_path}get_spp_linked_groups.graphql", ee: true)

        post_graphql(query, current_user: owner, variables: {
          fullPath: scoped_policy_project.full_path,
          includeParentDescendants: true,
          withCount: true
        })

        expect_graphql_errors_to_be_empty
        linked_groups = graphql_data_at(:project, :securityPolicyProjectLinkedGroups, :nodes)
        expect(linked_groups.pluck('name')).to eq([scoped_group.name])
        expect(names_of(linked_groups.first['descendantGroups']))
          .to match_array(['Scoped subgroup A', 'Scoped subgroup B'])
      end

      # Exceptions to linked groups list each picked group's own projects, so a spec that
      # picks `scoped_group` and subgroup A can except both scoped projects.
      it "#{base_output_path}get_spp_linked_p_groups_children_projects.query.graphql.json" do
        query = get_graphql_query_as_string(
          "#{queries_path}get_spp_linked_groups_children_projects.query.graphql", ee: true
        )

        post_graphql(query, current_user: owner, variables: {
          ids: [scoped_group, scoped_subgroup_a].map { |group| group.to_global_id.to_s }
        })

        expect_graphql_errors_to_be_empty
        projects = graphql_data_at(:groups, :nodes).flat_map { |node| node['projects']['nodes'] }
        expect(projects.to_h { |project| [project['name'], project.dig('group', 'id')] }).to eq(
          'Scoped project A' => scoped_subgroup_a.to_global_id.to_s,
          'Scoped project B' => scoped_group.to_global_id.to_s
        )
      end

      # A security policy project's editor lists the projects of the root namespace.
      it "#{base_output_path}get_group_projects_policy_scopes.query.graphql.json" do
        query = get_graphql_query_as_string("#{queries_path}get_group_projects.query.graphql", ee: true)

        post_graphql(query, current_user: owner, variables: { fullPath: scoped_group.full_path, withCount: true })

        expect_graphql_errors_to_be_empty
        expect(names_of(graphql_data_at(:group, :projects))).to match_array(['Scoped project A', 'Scoped project B'])
      end
    end

    # The first two names match the base policy project, so the approval details recording
    # also answers a drawer opened from the base list.
    context 'with one policy of each type' do
      let_it_be(:drawer_policy_yaml) do
        pipeline_content = { include: [{ project: group_project.full_path, file: ci_file_path }] }

        build(:orchestration_policy_yaml,
          scan_execution_policy: [build(:scan_execution_policy, name: 'Run DAST in every pipeline')],
          approval_policy: [
            build(:approval_policy, name: 'critical vulnerability CS approvals',
              actions: [{ type: 'require_approval', approvals_required: 1, user_approvers: [owner.username] }])
          ],
          pipeline_execution_policy: [
            build(:pipeline_execution_policy, name: 'Inject compliance pipeline', content: pipeline_content)
          ],
          pipeline_execution_schedule_policy: [
            build(:pipeline_execution_schedule_policy, name: 'Nightly compliance pipeline', content: pipeline_content)
          ],
          vulnerability_management_policy: [
            build(:vulnerability_management_policy, name: 'Resolve no longer detected vulnerabilities')
          ],
          dependency_firewall_policy: [build(:dependency_firewall_policy, name: 'block copyleft licenses')])
      end

      # One commit, so every policy shares an `updatedAt` and the app's type grouping orders the list.
      let_it_be(:drawer_policy_project) do
        create(:project, :repository, owners: owner).tap do |spp|
          spp.repository.create_file(
            owner,
            Security::OrchestrationPolicyConfiguration::POLICY_PATH,
            drawer_policy_yaml,
            message: 'Add one policy of each type',
            branch_name: spp.default_branch_or_main
          )
        end
      end

      # Repointed rather than linked to new namespaces: Apollo stores the list under the same
      # root `project`/`group` entry as getSppLinkedProjectsGroups and getGroupProjectsCount, so
      # a different namespace id swaps the list for another in the cache.
      before do
        Security::OrchestrationPolicyConfiguration
          .id_in([project_policy_configuration.id, group_policy_configuration.id])
          .update_all(security_policy_management_project_id: drawer_policy_project.id)
      end

      def expected_all_type_policies
        [
          { 'name' => 'Run DAST in every pipeline', 'type' => 'scan_execution_policy' },
          { 'name' => 'critical vulnerability CS approvals', 'type' => 'approval_policy' },
          { 'name' => 'Inject compliance pipeline', 'type' => 'pipeline_execution_policy' },
          { 'name' => 'Nightly compliance pipeline', 'type' => 'pipeline_execution_schedule_policy' },
          { 'name' => 'Resolve no longer detected vulnerabilities', 'type' => 'vulnerability_management_policy' },
          { 'name' => 'block copyleft licenses', 'type' => 'dependency_firewall_policy' }
        ]
      end

      def rendered_policy_names_and_types
        graphql_data_at(:namespace, :securityPolicies, :nodes).map { |node| node.slice('name', 'type') }
      end

      def post_policy_details_query(query, full_path, type)
        post_graphql(query, current_user: owner, variables: { fullPath: full_path, type: type, relationship: 'DIRECT' })

        expect_graphql_errors_to_be_empty
        graphql_data_at(:namespace, :securityPolicies, :nodes)
      end

      def expected_ci_file_blob_path
        Gitlab::Routing.url_helpers.project_blob_path(group_project,
          File.join(group_project.default_branch_or_main, ci_file_path))
      end

      {
        'project' => [:personal_project, 'project_security_policies', 'project_security_policy_details'],
        'group' => [:group, 'security_policies', 'security_policy_details']
      }.each do |kind, (namespace, list_document, details_document)|
        details_query_path = "#{queries_path}#{details_document}.query.graphql"

        it "#{base_output_path}#{kind}_security_policies_all_policy_types.query.graphql.json" do
          query = get_graphql_query_as_string("#{queries_path}#{list_document}.query.graphql", ee: true)

          post_graphql(query, current_user: owner, variables: {
            fullPath: public_send(namespace).full_path,
            relationship: 'INHERITED',
            includeAttributeScopes: true
          })

          expect_graphql_errors_to_be_empty
          expect(rendered_policy_names_and_types).to match_array(expected_all_type_policies)
        end

        it "#{base_output_path}#{kind}_security_policy_details.query.graphql.json" do
          query = get_graphql_query_as_string(details_query_path, ee: true)
          nodes = post_policy_details_query(query, public_send(namespace).full_path, 'APPROVAL_POLICY')

          expect(nodes.pluck('name')).to eq(['critical vulnerability CS approvals'])
          approvers = nodes.first.dig('policyAttributes', 'actionApprovers')
          expect(approvers.flat_map { |action| action['users'] }.pluck('name')).to eq([owner.name])
        end

        it "#{base_output_path}#{kind}_security_policy_details_pipeline_execution.query.graphql.json" do
          query = get_graphql_query_as_string(details_query_path, ee: true)
          nodes = post_policy_details_query(query, public_send(namespace).full_path, 'PIPELINE_EXECUTION_POLICY')

          expect(nodes.pluck('name')).to eq(['Inject compliance pipeline'])
          expect(nodes.first.dig('policyAttributes', 'policyBlobFilePath')).to eq(expected_ci_file_blob_path)
        end
      end
    end

    it "#{base_output_path}project_suggestions.query.graphql.json" do
      query = get_graphql_query_as_string("#{queries_path}get_project_spp_suggestions.query.graphql", ee: true)

      post_graphql(query, current_user: owner, variables: {
        fullPath: personal_project.full_path,
        search: policy_management_project.path,
        first: 20
      })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :securityPolicyProjectSuggestions, :nodes)).to include(
        a_hash_including('id' => policy_management_project.to_global_id.to_s)
      )
    end

    it "#{base_output_path}group_suggestions.query.graphql.json" do
      query = get_graphql_query_as_string("#{queries_path}get_group_spp_suggestions.query.graphql", ee: true)

      post_graphql(query, current_user: owner, variables: {
        fullPath: group.full_path,
        search: policy_management_project.path,
        first: 20
      })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:group, :securityPolicyProjectSuggestions, :nodes)).to include(
        a_hash_including('id' => policy_management_project.to_global_id.to_s)
      )
    end

    # Pushed by the specs rather than served, so they live outside the handler directory. Recorded
    # on the group, where the owner may create projects; the payload does not name the namespace.
    context 'with a recorded securityPolicyProjectCreated broadcast' do
      let(:broadcast) do
        mock_channel = Graphql::Subscriptions::ActionCable::MockActionCable.get_mock_channel
        subscription = get_graphql_query_as_string(
          "#{queries_path}security_policy_project_created.subscription.graphql", ee: true
        )

        GitlabSchema.execute(subscription,
          context: { current_user: owner, channel: mock_channel },
          variables: { 'fullPath' => group.full_path })

        trigger_broadcast

        mock_channel.mock_broadcasted_messages.first
      end

      # The helper writes a non-response object as is, so serialise the result here.
      let(:response) { broadcast[:result].to_json }
      let(:payload) { graphql_dig_at(broadcast[:result], :data, :securityPolicyProjectCreated) }

      before do
        stub_const('GitlabSchema', Graphql::Subscriptions::ActionCable::MockGitlabSchema)
        Graphql::Subscriptions::ActionCable::MockActionCable.clear_mocks
      end

      context 'when the policy project is created' do
        let(:trigger_broadcast) do
          GraphqlTriggers.security_policy_project_created(group, :success, policy_management_project, [])
        end

        it "#{base_output_path}subscriptions/security_policy_project_created.json" do
          expect(payload).to include('status' => 'SUCCESS', 'errors' => [])
          expect(payload['project']).to include(
            'fullPath' => policy_management_project.full_path,
            'branch' => { 'rootRef' => policy_management_project.default_branch_or_main, '__typename' => 'Repository' }
          )
        end
      end

      context 'when the group already has a policy project' do
        let(:trigger_broadcast) do
          Security::CreateSecurityPolicyProjectWorker.new.perform(group.full_path, owner.id)
        end

        it "#{base_output_path}subscriptions/security_policy_project_create_failed.json" do
          expect(payload).to include(
            'status' => 'ERROR',
            'project' => nil,
            'errors' => ['Security Policy project already exists.']
          )
        end
      end
    end

    # Its own group and policy project, so the shared list fixtures and `expected_policies`
    # stay unchanged. Written to a subdirectory, which loadFixturesMap does not serve.
    context 'with a dependency firewall policy' do
      let_it_be(:dfw_policy_name) { 'Deny malicious packages' }
      let_it_be(:dfw_group) { create(:group, owners: owner) }

      # The malicious rule needs no injected licence list, and an empty `bypass_settings`
      # keeps the editor from looking users up by id.
      let_it_be(:dfw_policy_project) do
        dfw_policy_yaml = build(:orchestration_policy_yaml,
          dependency_firewall_policy: [
            build(:dependency_firewall_policy,
              name: dfw_policy_name,
              rules: [{ type: 'malicious', denied: [{ is_malicious: true }] }],
              bypass_settings: {})
          ])

        create(:project, :repository, owners: owner).tap do |spp|
          spp.repository.create_file(
            owner,
            Security::OrchestrationPolicyConfiguration::POLICY_PATH,
            dfw_policy_yaml,
            message: 'Add a dependency firewall policy',
            branch_name: spp.default_branch_or_main
          )
        end
      end

      let_it_be(:dfw_policy_configuration) do
        create(:security_orchestration_policy_configuration, :namespace,
          security_policy_management_project: dfw_policy_project,
          namespace: dfw_group)
      end

      it "#{base_output_path}dependency_firewall/group_security_policies.query.graphql.json" do
        query = get_graphql_query_as_string("#{queries_path}security_policies.query.graphql", ee: true)

        post_graphql(query, current_user: owner, variables: {
          fullPath: dfw_group.full_path,
          relationship: 'INHERITED',
          includeAttributeScopes: true
        })

        expect_graphql_errors_to_be_empty
        expect(rendered_policies).to eq([
          { 'name' => dfw_policy_name, 'type' => 'dependency_firewall_policy', 'enabled' => true }
        ])
      end
    end

    # With securityPolicyEligibleProjectsDropdown on, the group editor's scope lists these
    # projects; with it off, it uses get_spp_linked_groups_projects, recorded above.
    context 'with the scope project dropdowns' do
      it "#{base_output_path}get_spp_eligible_projects.query.graphql.json" do
        query = get_graphql_query_as_string("#{queries_path}get_spp_eligible_projects.query.graphql", ee: true)

        post_graphql(query, current_user: owner, variables: {
          fullPath: policy_management_project.full_path,
          search: ''
        })

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project, :securityPolicyEligibleProjects, :nodes).pluck('fullPath'))
          .to eq([group_project.full_path])
      end
    end

    # Served by a resolver keyed on `fullPath`, so written to `by_request/`, which loadFixturesMap
    # does not serve. The owner may only modify: both containers already have a policy project.
    context 'with the security policy permissions' do
      # Not a member of the policy project, so it can neither create nor modify a policy.
      let_it_be(:read_only_user) { create(:user, developer_of: [group, personal_project]) }

      let(:query) do
        get_graphql_query_as_string("#{queries_path}security_policy_permissions.query.graphql", ee: true)
      end

      def expect_permissions(create:, modify:, update_policy_project:)
        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:namespace, :userPermissions).except('__typename')).to eq(
          'createSecurityPolicy' => create,
          'modifySecurityPolicy' => modify,
          'updateSecurityOrchestrationPolicyProject' => update_policy_project
        )
      end

      it "#{base_output_path}by_request/security_policy_permissions_project.query.graphql.json" do
        post_graphql(query, current_user: owner, variables: { fullPath: personal_project.full_path })

        expect_permissions(create: false, modify: true, update_policy_project: true)
      end

      it "#{base_output_path}by_request/security_policy_permissions_group.query.graphql.json" do
        post_graphql(query, current_user: owner, variables: { fullPath: group.full_path })

        expect_permissions(create: false, modify: true, update_policy_project: true)
      end

      it "#{base_output_path}by_request/security_policy_permissions_project_read_only.query.graphql.json" do
        post_graphql(query, current_user: read_only_user, variables: { fullPath: personal_project.full_path })

        expect_permissions(create: false, modify: false, update_policy_project: false)
      end

      it "#{base_output_path}by_request/security_policy_permissions_group_read_only.query.graphql.json" do
        post_graphql(query, current_user: read_only_user, variables: { fullPath: group.full_path })

        expect_permissions(create: false, modify: false, update_policy_project: false)
      end
    end
  end

  describe 'Mutations' do
    # Named for the operation, not the mutation filename: loadFixturesMap keys on the former.
    it "#{base_output_path}update_policy.mutation.graphql.json" do
      mutation = get_graphql_query_as_string("#{mutations_path}create_policy.mutation.graphql", ee: true)
      # A differing description, or the commit service rejects it as "No changes detected".
      policy = build(:scan_execution_policy,
        name: edited_policy_name,
        description: 'Edited through the policy editor')

      post_graphql(mutation, current_user: owner, variables: {
        fullPath: personal_project.full_path,
        mode: 'REPLACE',
        name: edited_policy_name,
        policyYaml: policy.merge(type: 'scan_execution_policy').deep_stringify_keys.to_yaml
      })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:scanExecutionPolicyCommit, :errors)).to be_empty
      expect(graphql_data_at(:scanExecutionPolicyCommit, :branch)).to be_present
    end

    # The second half of a save: the editor opens a merge request from the committed branch.
    it "#{base_output_path}create_merge_request.mutation.graphql.json" do
      mutation = get_graphql_query_as_string('graphql_shared/mutations/create_merge_request.mutation.graphql')
      target_branch = policy_management_project.default_branch_or_main
      source_branch = 'update-policy-fixture'

      policy_management_project.repository.create_file(
        owner,
        'policy-change.txt',
        'Policy change',
        message: 'Change the policy',
        branch_name: source_branch,
        start_branch_name: target_branch
      )

      post_graphql(mutation, current_user: owner, variables: {
        input: {
          projectPath: policy_management_project.full_path,
          sourceBranch: source_branch,
          targetBranch: target_branch,
          title: 'Update policy',
          description: '',
          removeSourceBranch: true
        }
      })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:mergeRequestCreate, :errors)).to be_empty
      expect(graphql_data_at(:mergeRequestCreate, :mergeRequest, :iid)).to be_present
    end

    # Each example writes to a project of its own, so the shared configurations stay as they are.
    it "#{base_output_path}link_security_policy_project.mutation.graphql.json" do
      mutation = get_graphql_query_as_string("#{mutations_path}link_security_policy_project.mutation.graphql", ee: true)
      project = create(:project, owners: owner)

      post_graphql(mutation, current_user: owner, variables: {
        input: {
          fullPath: project.full_path,
          securityPolicyProjectId: policy_management_project.to_global_id.to_s
        }
      })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:securityPolicyProjectAssign, :errors)).to be_empty
    end

    it "#{base_output_path}security_policy_project_unassign.mutation.graphql.json" do
      mutation = get_graphql_query_as_string("#{mutations_path}unlink_security_policy_project.mutation.graphql",
        ee: true)
      project = create(:project, owners: owner)
      create(:security_orchestration_policy_configuration,
        security_policy_management_project: policy_management_project,
        project: project)

      post_graphql(mutation, current_user: owner, variables: { input: { fullPath: project.full_path } })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:securityPolicyProjectUnassign, :errors)).to be_empty
    end

    # The mutation only enqueues the worker; the broadcasts above stand in for its result.
    it "#{base_output_path}create_policy_project_async.mutation.graphql.json" do
      mutation = get_graphql_query_as_string("#{mutations_path}create_policy_project_async.mutation.graphql", ee: true)
      project = create(:project, owners: owner)

      expect do
        post_graphql(mutation, current_user: owner, variables: { fullPath: project.full_path })
      end.to change { Security::CreateSecurityPolicyProjectWorker.jobs.size }.by(1)

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:securityPolicyProjectCreateAsync, :errors)).to be_empty
    end
  end
end

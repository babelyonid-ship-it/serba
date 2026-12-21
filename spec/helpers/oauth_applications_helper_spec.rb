# frozen_string_literal: true

require 'spec_helper'

RSpec.describe OauthApplicationsHelper, feature_category: :system_access do
  describe '#granular_scopes_for_display' do
    let(:zeta_scope) do
      build_stubbed(:granular_scope, access: :selected_memberships, namespace: build_stubbed(:group, path: 'zeta'))
    end

    let(:alpha_scope) do
      build_stubbed(:granular_scope, access: :selected_memberships, namespace: build_stubbed(:group, path: 'alpha'))
    end

    let(:user_scope) { build_stubbed(:granular_scope, access: :user, namespace: nil) }

    it 'orders scopes by access level and then by namespace path' do
      expect(helper.granular_scopes_for_display([zeta_scope, user_scope, alpha_scope]))
        .to eq([alpha_scope, zeta_scope, user_scope])
    end
  end

  describe '#granular_scopes_visible_to' do
    # rubocop:disable RSpec/FactoryBot/AvoidCreate -- visibility is a database query
    let_it_be(:user) { create(:user) }
    let_it_be(:public_group) { create(:group, :public) }
    let_it_be(:private_group) { create(:group, :private) }
    let_it_be(:member_group) { create(:group, :private, developers: user) }
    let_it_be(:member_project) { create(:project, :private, developers: user) }
    let_it_be(:private_project) { create(:project, :private) }
    # rubocop:enable RSpec/FactoryBot/AvoidCreate

    let(:user_scope) { build_stubbed(:granular_scope, access: :user, namespace: nil) }

    def membership_scope(namespace)
      build_stubbed(:granular_scope, access: :selected_memberships, namespace: namespace)
    end

    it 'keeps the scopes without a namespace and those on namespaces the user can view' do
      scopes = [public_group, private_group, member_group, member_project.project_namespace,
        private_project.project_namespace].map { |namespace| membership_scope(namespace) } + [user_scope]

      expect(helper.granular_scopes_visible_to(user, scopes).map(&:namespace))
        .to eq([public_group, member_group, member_project.project_namespace, nil])
    end

    it 'returns scopes without a namespace without querying', :aggregate_failures do
      scopes = [user_scope]

      expect { helper.granular_scopes_visible_to(user, scopes) }.not_to exceed_query_limit(0)
      expect(helper.granular_scopes_visible_to(user, scopes)).to eq(scopes)
    end
  end

  describe '#visible_granted_scopes' do
    # rubocop:disable RSpec/FactoryBot/AvoidCreate -- visibility is a database query
    let_it_be(:user) { create(:user) }
    let_it_be(:member_group) { create(:group, :private, developers: user) }
    let_it_be(:private_group) { create(:group, :private) }
    # rubocop:enable RSpec/FactoryBot/AvoidCreate

    def grant_with(scopes)
      build_stubbed(:oauth_consent_grant).tap do |grant|
        allow(grant).to receive(:granular_scopes).and_return(scopes)
      end
    end

    def membership_scope(namespace)
      build_stubbed(:granular_scope, access: :selected_memberships, namespace: namespace)
    end

    it 'splits the scopes of each grant into the ones the user can view and the hidden ones, by application, ' \
      'from one visibility check', :aggregate_failures do
      visible_scope = membership_scope(member_group)
      hidden_scope = membership_scope(private_group)
      other_hidden_scope = membership_scope(private_group)
      user_scope = build_stubbed(:granular_scope, access: :user, namespace: nil)
      grants = [
        grant_with([visible_scope, hidden_scope]),
        grant_with([user_scope, membership_scope(member_group)]),
        grant_with([other_hidden_scope])
      ]

      expect(helper).to receive(:granular_scopes_visible_to).once.and_call_original

      expect(helper.visible_granted_scopes(user, grants)).to eq(
        grants[0].application_id => { scopes: [visible_scope], hidden_scopes: [hidden_scope] },
        grants[1].application_id => { scopes: grants[1].granular_scopes, hidden_scopes: [] },
        grants[2].application_id => { scopes: [], hidden_scopes: [other_hidden_scope] }
      )
    end
  end

  describe '#granular_scope_access_text' do
    using RSpec::Parameterized::TableSyntax

    where(:access, :text) do
      :all_memberships      | 'All groups and projects I have access to, including future ones'
      :selected_memberships | 'Only specific groups or projects I have access to'
      :user                 | 'User permissions'
      :instance             | 'Global permissions'
    end

    with_them do
      it 'describes the access level' do
        scope = build_stubbed(:granular_scope, access: access, namespace: nil)

        expect(helper.granular_scope_access_text(scope)).to eq(text)
      end
    end

    context 'with an access level that has no label' do
      it 'raises' do
        scope = build_stubbed(:granular_scope, access: :personal_projects, namespace: nil)

        expect { helper.granular_scope_access_text(scope) }
          .to raise_error(ArgumentError, 'Unsupported granular scope access: personal_projects')
      end
    end
  end

  describe '#granular_scope_namespace_label' do
    let(:group) { build_stubbed(:group) }

    it 'labels a group' do
      expect(helper.granular_scope_namespace_label(group)).to eq('Group')
    end

    it 'labels a project namespace' do
      project_namespace = build_stubbed(:project_namespace, project: nil, parent: group, name: 'Widgets',
        path: 'widgets', visibility_level: Gitlab::VisibilityLevel::PRIVATE)

      expect(helper.granular_scope_namespace_label(project_namespace)).to eq('Project')
    end
  end

  describe '#granular_permissions_by_category' do
    it 'groups the permissions by category and resource, with their actions' do
      permissions = %w[
        update_merge_request read_member_role execute_mcp_tool read_merge_request read_commit
        read_ai_self_hosted_model read_ai_catalog_mcp_server renew_secret_oauth_application unknown_permission
      ]

      expect(helper.granular_permissions_by_category(permissions)).to eq([
        { name: 'Duo', resources: [
          { name: 'AI catalog MCP server', actions: ['Read'] },
          { name: 'AI Self-Hosted Model', actions: ['Read'] },
          { name: 'MCP tool', actions: ['Execute'] }
        ] },
        { name: 'Groups', resources: [{ name: 'Member Role', actions: ['Read'] }] },
        { name: 'Repository', resources: [
          { name: 'Commit', actions: ['Read'] },
          { name: 'Merge Request', actions: %w[Read Update] }
        ] },
        { name: 'System Access', resources: [{ name: 'OAuth Application', actions: ['Renew secret'] }] }
      ])
    end

    context 'with a deprecated permission' do
      let(:deprecated) do
        Authz::PermissionGroups::Assignable.new(
          { name: 'legacy_merge_request', description: 'Renamed', permissions: %w[read_merge_request],
            deprecated: true },
          Rails.root.join(Authz::PermissionGroups::Assignable::BASE_PATH, 'repository/merge_request/legacy.yml').to_s
        )
      end

      before do
        allow(Authz::PermissionGroups::Assignable).to receive(:get).and_call_original
        allow(Authz::PermissionGroups::Assignable).to receive(:get).with(deprecated.name).and_return(deprecated)
      end

      it 'keeps it' do
        expect(helper.granular_permissions_by_category([deprecated.name])).to eq([
          { name: 'Repository', resources: [{ name: 'Merge Request', actions: ['Legacy'] }] }
        ])
      end
    end

    it 'returns no categories without a known permission' do
      expect(helper.granular_permissions_by_category(['unknown_permission'])).to eq([])
    end
  end

  describe '#granular_permissions_without_definition' do
    it 'returns the names that have no definition' do
      permissions = %w[unknown_permission read_merge_request another_unknown_permission]

      expect(helper.granular_permissions_without_definition(permissions))
        .to eq(%w[another_unknown_permission unknown_permission])
    end
  end

  describe '#oauth_application_granular_scopes_picker_data' do
    let(:user) { build_stubbed(:user) }
    let(:group) { build_stubbed(:group, name: 'Acme', path: 'acme') }

    # rubocop:disable RSpec/FactoryBot/AvoidCreate -- the hierarchy boundary is a database query
    let_it_be(:owner) { create(:group) }
    let_it_be(:subgroup) { create(:group, parent: owner, name: 'Widgets') }
    let_it_be(:project) { create(:project, group: subgroup, name: 'Site') }
    let_it_be(:outside_group) { create(:group) }
    # rubocop:enable RSpec/FactoryBot/AvoidCreate

    before do
      allow(helper).to receive(:current_user).and_return(user)
    end

    it 'returns the picker data for a group owner' do
      expect(helper.oauth_application_granular_scopes_picker_data(group, nil)).to eq(
        allowed_access_levels: '["USER","SELECTED_MEMBERSHIPS"]',
        group_full_path: 'acme',
        group_name: 'Acme',
        initial_scopes: '[]'
      )
    end

    it 'returns the picker data for a user owner, with every access level and no group' do
      expect(helper.oauth_application_granular_scopes_picker_data(user, nil)).to eq(
        allowed_access_levels: '["ALL_MEMBERSHIPS","SELECTED_MEMBERSHIPS","USER","INSTANCE"]',
        initial_scopes: '[]'
      )
    end

    it 'returns nil without an owner' do
      expect(helper.oauth_application_granular_scopes_picker_data(nil, nil)).to be_nil
    end

    context 'with a user owner' do
      # rubocop:disable RSpec/FactoryBot/AvoidCreate -- the boundary rule reads memberships from the database
      let_it_be(:user) { create(:user, :with_namespace) }
      let_it_be(:member_group) { create(:group, :private, name: 'Members', guests: user) }
      let_it_be(:member_project) { create(:project, :private, group: member_group, name: 'Docs') }
      let_it_be(:private_group) { create(:group, :private) }
      let_it_be(:private_project) { create(:project, :private) }
      # rubocop:enable RSpec/FactoryBot/AvoidCreate

      let(:member_namespaces) do
        [
          { 'id' => member_group.to_global_id.to_s, '__typename' => 'Group', 'name' => 'Members',
            'fullPath' => member_group.full_path },
          { 'id' => member_project.to_global_id.to_s, '__typename' => 'Project', 'name' => 'Docs',
            'fullPath' => member_project.full_path }
        ]
      end

      def user_picker_scopes(scope_inputs, application = nil)
        picker_data = helper.oauth_application_granular_scopes_picker_data(user, scope_inputs, application)

        Gitlab::Json::SafeParser.parse(picker_data[:initial_scopes])
      end

      it 'resolves only the posted groups and projects the user can use as a boundary' do
        inputs = [
          { access: 'instance', permissions: ['read_admin_runner'] },
          { access: 'selected_memberships', permissions: ['read_avatar'],
            group_ids: [member_group, private_group].map { |group| group.id.to_s },
            project_ids: [member_project, private_project].map { |project| project.id.to_s } }
        ]

        expect(user_picker_scopes(inputs)).to eq([
          { 'access' => 'INSTANCE', 'permissions' => ['read_admin_runner'], 'namespaces' => [] },
          { 'access' => 'SELECTED_MEMBERSHIPS', 'permissions' => ['read_avatar'], 'namespaces' => member_namespaces }
        ])
      end

      it 'resolves no more posted groups and projects than an application can declare' do
        stub_const('Authz::OauthApplicationGranularScopes::DeclareService::MAX_RESOURCES', 1)
        inputs = [{ access: 'selected_memberships', permissions: ['read_avatar'],
                    group_ids: [member_group.id.to_s], project_ids: [member_project.id.to_s] }]

        expect(user_picker_scopes(inputs)).to eq([
          { 'access' => 'SELECTED_MEMBERSHIPS', 'permissions' => ['read_avatar'],
            'namespaces' => member_namespaces.first(1) }
        ])
      end

      context 'with a declared set' do
        # rubocop:disable RSpec/FactoryBot/AvoidCreate -- the declared set is read from the database
        let_it_be(:application) { create(:oauth_application, owner: user, scopes: 'api') }

        before_all do
          { Authz::Boundary.for(:all_memberships) => [:read_job], Authz::Boundary.for(member_group) => [:read_avatar],
            Authz::Boundary.for(member_project) => [:read_member_role],
            Authz::Boundary.for(private_group) => [:read_avatar] }
            .each do |boundary, permissions|
              create(:oauth_application_granular_scope, application: application,
                granular_scope: create(:granular_scope, boundary: boundary, permissions: permissions))
            end
        end
        # rubocop:enable RSpec/FactoryBot/AvoidCreate

        it 'keeps all memberships as an access level and leaves out a group the user cannot use' do
          expect(user_picker_scopes(nil, application)).to contain_exactly(
            { 'access' => 'ALL_MEMBERSHIPS', 'permissions' => ['read_job'], 'namespaces' => [] },
            {
              'access' => 'SELECTED_MEMBERSHIPS',
              'permissions' => contain_exactly('read_avatar', 'read_member_role'),
              'namespaces' => match_array(member_namespaces)
            }
          )
        end

        it 'keeps the declared set and flags it as one the picker cannot represent' do
          expect(helper.oauth_application_granular_scopes_picker_data(user, nil, application))
            .to include(keeps_declared_set: 'true', declared_set_unrepresentable: 'true')
        end
      end
    end

    def picker_scopes(scope_inputs, application = nil)
      picker_data = helper.oauth_application_granular_scopes_picker_data(owner, scope_inputs, application)

      Gitlab::Json::SafeParser.parse(picker_data[:initial_scopes])
    end

    context 'with posted inputs' do
      # rubocop:disable RSpec/FactoryBot/AvoidCreate -- the hierarchy boundary is a database query
      let_it_be(:outside_project) { create(:project) }
      let_it_be(:more_subgroups) { create_list(:group, 2, parent: owner) }
      let_it_be(:more_projects) { create_list(:project, 2, group: subgroup) }
      # rubocop:enable RSpec/FactoryBot/AvoidCreate

      def initial_scopes(inputs)
        picker_scopes(inputs)
      end

      def selected_memberships_inputs(groups, projects)
        [{ access: 'selected_memberships', permissions: ['read_avatar'], group_ids: groups.map { |g| g.id.to_s },
           project_ids: projects.map { |p| p.id.to_s } }]
      end

      it 'upcases the access, keeps the permissions and resolves the namespaces' do
        inputs = [
          { access: 'user', permissions: ['execute_mcp_tool'] },
          { access: 'selected_memberships', permissions: ['read_avatar'], group_ids: [subgroup.id.to_s],
            project_ids: [project.id.to_s] }
        ]

        expect(initial_scopes(inputs)).to eq([
          { 'access' => 'USER', 'permissions' => ['execute_mcp_tool'], 'namespaces' => [] },
          {
            'access' => 'SELECTED_MEMBERSHIPS',
            'permissions' => ['read_avatar'],
            'namespaces' => [
              { 'id' => subgroup.to_global_id.to_s, '__typename' => 'Group', 'name' => 'Widgets',
                'fullPath' => subgroup.full_path },
              { 'id' => project.to_global_id.to_s, '__typename' => 'Project', 'name' => 'Site',
                'fullPath' => project.full_path }
            ]
          }
        ])
      end

      it 'does not resolve namespaces outside the owning group' do
        inputs = [{ access: 'selected_memberships', permissions: ['read_avatar'],
                    group_ids: [outside_group.id.to_s], project_ids: [outside_project.id.to_s] }]

        expect(initial_scopes(inputs))
          .to eq([{ 'access' => 'SELECTED_MEMBERSHIPS', 'permissions' => ['read_avatar'], 'namespaces' => [] }])
      end

      it 'resolves the namespaces without a query per namespace' do
        # Loads the owner's route, which later calls reuse
        initial_scopes(selected_memberships_inputs([subgroup], [project]))

        control = ActiveRecord::QueryRecorder.new(skip_cached: false) do
          initial_scopes(selected_memberships_inputs([subgroup], [project]))
        end

        expect { initial_scopes(selected_memberships_inputs([subgroup, *more_subgroups], [project, *more_projects])) }
          .to issue_same_number_of_queries_as(control)
      end
    end

    context 'with a declared set' do
      # rubocop:disable RSpec/FactoryBot/AvoidCreate -- the declared set is read from the database
      let_it_be(:application) { create(:oauth_application, owner: owner, owner_type: 'Namespace', scopes: 'api') }

      before_all do
        { Authz::Boundary.for(:user) => [:execute_mcp_tool], Authz::Boundary.for(subgroup) => [:read_avatar],
          Authz::Boundary.for(project) => [:read_member_role],
          Authz::Boundary.for(outside_group) => [:read_achievement] }
          .each do |boundary, permissions|
            create(:oauth_application_granular_scope, application: application,
              granular_scope: create(:granular_scope, boundary: boundary, permissions: permissions))
          end
      end
      # rubocop:enable RSpec/FactoryBot/AvoidCreate

      it 'merges the group and project scopes into one entry inside the owning group' do
        scopes = picker_scopes(nil, application)
        selected_memberships = scopes.find { |scope| scope['access'] == 'SELECTED_MEMBERSHIPS' }

        expect(scopes.pluck('access')).to contain_exactly('USER', 'SELECTED_MEMBERSHIPS')
        expect(selected_memberships['permissions']).to contain_exactly('read_avatar', 'read_member_role')
        expect(selected_memberships['namespaces']).to contain_exactly(
          { 'id' => subgroup.to_global_id.to_s, '__typename' => 'Group', 'name' => 'Widgets',
            'fullPath' => subgroup.full_path },
          { 'id' => project.to_global_id.to_s, '__typename' => 'Project', 'name' => 'Site',
            'fullPath' => project.full_path }
        )
      end

      it 'leaves out the entry when every declared namespace is outside the owning group' do
        # rubocop:disable RSpec/FactoryBot/AvoidCreate -- the declared set is read from the database
        outside_only = create(:oauth_application, owner: owner, owner_type: 'Namespace', scopes: 'api')
        create(:oauth_application_granular_scope, application: outside_only,
          granular_scope: create(:granular_scope, boundary: Authz::Boundary.for(outside_group),
            permissions: [:read_achievement]))
        # rubocop:enable RSpec/FactoryBot/AvoidCreate

        expect(picker_scopes(nil, outside_only)).to eq([])
      end

      it 'shows the posted set instead, even when the form cleared it' do
        expect(picker_scopes([], application)).to eq([])
      end

      it 'flags a set with different permissions per group or project as one the picker cannot represent' do
        expect(helper.oauth_application_granular_scopes_picker_data(owner, nil, application))
          .to include(keeps_declared_set: 'true', declared_set_unrepresentable: 'true')
      end

      it 'does not keep the declared set for a posted set' do
        expect(helper.oauth_application_granular_scopes_picker_data(owner, [], application))
          .not_to include(:keeps_declared_set, :declared_set_unrepresentable)
      end

      context 'when every group and project has the same permissions' do
        # rubocop:disable RSpec/FactoryBot/AvoidCreate -- the declared set is read from the database
        let_it_be(:application) { create(:oauth_application, owner: owner, owner_type: 'Namespace', scopes: 'api') }

        before_all do
          { Authz::Boundary.for(:user) => [:execute_mcp_tool], Authz::Boundary.for(subgroup) => [:read_avatar],
            Authz::Boundary.for(project) => [:read_avatar] }
            .each do |boundary, permissions|
              create(:oauth_application_granular_scope, application: application,
                granular_scope: create(:granular_scope, boundary: boundary, permissions: permissions))
            end
        end
        # rubocop:enable RSpec/FactoryBot/AvoidCreate

        it 'keeps the declared set without a warning' do
          expect(helper.oauth_application_granular_scopes_picker_data(owner, nil, application))
            .to include(keeps_declared_set: 'true', declared_set_unrepresentable: 'false')
        end
      end
    end

    it 'does not keep a set for an application that declares none' do
      application = build_stubbed(:oauth_application, owner: group, owner_type: 'Namespace')
      allow(application).to receive_messages(granular?: false, granular_scopes: [])

      expect(helper.oauth_application_granular_scopes_picker_data(group, nil, application))
        .not_to include(:keeps_declared_set)
    end

    context 'when the feature flag is disabled' do
      before do
        stub_feature_flags(granular_oauth_tokens: false)
      end

      it 'returns nil' do
        expect(helper.oauth_application_granular_scopes_picker_data(group, nil)).to be_nil
      end
    end
  end

  describe '#instance_oauth_application_granular_scopes_picker_data' do
    let(:user) { build_stubbed(:user) }
    let(:application) { build(:oauth_application, :without_owner) }

    # rubocop:disable RSpec/FactoryBot/AvoidCreate -- the namespaces are resolved from the database
    let_it_be(:group) { create(:group, name: 'Acme') }
    let_it_be(:project) { create(:project, name: 'Site') }
    # rubocop:enable RSpec/FactoryBot/AvoidCreate

    before do
      allow(helper).to receive(:current_user).and_return(user)
    end

    def picker_scopes(scope_inputs, application)
      picker_data = helper.instance_oauth_application_granular_scopes_picker_data(scope_inputs, application)

      Gitlab::Json::SafeParser.parse(picker_data[:initial_scopes])
    end

    it 'returns the picker data with every level an instance application may declare' do
      expect(helper.instance_oauth_application_granular_scopes_picker_data(nil, application)).to eq(
        allowed_access_levels: '["USER","INSTANCE","ALL_MEMBERSHIPS","SELECTED_MEMBERSHIPS"]',
        instance_wide: 'true',
        initial_scopes: '[]'
      )
    end

    it 'resolves posted groups and projects from anywhere' do
      inputs = [
        { access: 'selected_memberships', permissions: ['read_avatar'], group_ids: [group.id.to_s],
          project_ids: [project.id.to_s] }
      ]

      expect(picker_scopes(inputs, application)).to eq([
        {
          'access' => 'SELECTED_MEMBERSHIPS',
          'permissions' => ['read_avatar'],
          'namespaces' => [
            { 'id' => group.to_global_id.to_s, '__typename' => 'Group', 'name' => 'Acme',
              'fullPath' => group.full_path },
            { 'id' => project.to_global_id.to_s, '__typename' => 'Project', 'name' => 'Site',
              'fullPath' => project.full_path }
          ]
        }
      ])
    end

    context 'with a declared set' do
      # rubocop:disable RSpec/FactoryBot/AvoidCreate -- the declared set is read from the database
      def application_declaring(permissions_by_boundary)
        create(:oauth_application, :without_owner, scopes: 'api').tap do |declaring|
          permissions_by_boundary.each do |boundary, permissions|
            create(:oauth_application_granular_scope, application: declaring,
              granular_scope: create(:granular_scope, boundary: Authz::Boundary.for(boundary),
                permissions: permissions))
          end
        end
      end
      # rubocop:enable RSpec/FactoryBot/AvoidCreate

      it 'fills a form that was not submitted with the declared set and keeps it' do
        declaring = application_declaring(instance: [:create_member_role])

        expect(picker_scopes(nil, declaring)).to eq([
          { 'access' => 'INSTANCE', 'permissions' => ['create_member_role'], 'namespaces' => [] }
        ])
        expect(helper.instance_oauth_application_granular_scopes_picker_data(nil, declaring))
          .to include(keeps_declared_set: 'true', declared_set_unrepresentable: 'false')
      end

      it 'flags a set with both all and selected memberships as one the picker cannot represent' do
        declaring = application_declaring(
          Authz::GranularScope::Access::ALL_MEMBERSHIPS => [:read_avatar], group => [:read_avatar]
        )

        expect(helper.instance_oauth_application_granular_scopes_picker_data(nil, declaring))
          .to include(declared_set_unrepresentable: 'true')
      end

      it 'does not keep the declared set for a posted set' do
        declaring = application_declaring(instance: [:create_member_role])

        expect(helper.instance_oauth_application_granular_scopes_picker_data([], declaring))
          .not_to include(:keeps_declared_set, :declared_set_unrepresentable)
      end
    end

    it 'returns nil for a dynamically registered application' do
      expect(helper.instance_oauth_application_granular_scopes_picker_data(nil, build(:oauth_application, :dynamic)))
        .to be_nil
    end

    it 'returns nil for an application registered from a Client ID Metadata Document' do
      cimd_application = build(:oauth_application, :without_owner, cimd_url: 'https://example.com/client.json')

      expect(helper.instance_oauth_application_granular_scopes_picker_data(nil, cimd_application)).to be_nil
    end

    context 'when the feature flag is disabled' do
      before do
        stub_feature_flags(granular_oauth_tokens: false)
      end

      it 'returns nil' do
        expect(helper.instance_oauth_application_granular_scopes_picker_data(nil, application)).to be_nil
      end
    end
  end

  describe '#authorized_record_remote_application' do
    it 'returns the remote application a consent carries' do
      consent = build(:oauth_consent, :cross_cell)
      consent.remote_application = Authn::IamService::RemoteOauthApplication.placeholder(consent.client_id)

      expect(helper.authorized_record_remote_application(consent)).to eq(consent.remote_application)
    end

    it 'is nil for a consent with a local application' do
      expect(helper.authorized_record_remote_application(build(:oauth_consent))).to be_nil
    end

    it 'is nil for a token' do
      expect(helper.authorized_record_remote_application(build(:oauth_access_token))).to be_nil
    end
  end

  describe '#remote_oauth_application_description' do
    let(:application) do
      Authn::IamService::RemoteOauthApplication.new(
        client_id: 'remote-client', name: 'Remote app', owner_label: 'Jane Doe', created_at: 3.days.ago
      )
    end

    subject(:description) { helper.remote_oauth_application_description(application) }

    it 'names the owner and when the application was added' do
      expect(description).to eq('Jane Doe added this OAuth application 3 days ago.')
    end

    context 'when IAM has no owner label' do
      before do
        application.owner_label = nil
      end

      it 'attributes the application to an administrator' do
        expect(description).to eq('An administrator added this OAuth application 3 days ago.')
      end
    end

    context 'when the application was registered dynamically' do
      before do
        application.dynamic = true
      end

      it 'attributes the application to an anonymous service' do
        expect(description).to eq(
          'An anonymous service added this dynamically created OAuth application 3 days ago.'
        )
      end
    end

    context 'when IAM could not be reached' do
      let(:application) { Authn::IamService::RemoteOauthApplication.placeholder('remote-client') }

      it 'says the details are unavailable' do
        expect(description).to eq(s_('AuthorizedApplication|Application details are temporarily unavailable.'))
      end
    end

    context 'when IAM sent no creation time' do
      before do
        application.created_at = nil
      end

      it 'renders no description instead of failing' do
        expect(description).to be_nil
      end
    end
  end
end

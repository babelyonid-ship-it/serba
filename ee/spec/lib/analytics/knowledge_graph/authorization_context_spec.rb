# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Analytics::KnowledgeGraph::AuthorizationContext, feature_category: :knowledge_graph do
  let_it_be(:user) { create(:user) }
  let_it_be(:admin) { create(:admin) }
  let_it_be(:root_group) { create(:group, :private, reporters: user) }
  let_it_be(:subgroup) { create(:group, :private, parent: root_group) }
  let_it_be(:project) { create(:project, :private, namespace: subgroup) }
  let_it_be(:enabled_namespace) { create(:knowledge_graph_enabled_namespace, namespace: root_group) }
  let_it_be(:non_member) { create(:user) }
  let_it_be(:external_user) { create(:user, :external) }
  let_it_be(:bot_user) { create(:user, :bot) }
  let_it_be(:subgroup_reporter) { create(:user, reporter_of: subgroup) }
  let_it_be(:member_user) { create(:user) }
  let_it_be(:enabled_group) { create(:group, :private) }
  let_it_be(:non_enabled_group) { create(:group, :private) }

  before_all do
    create(:knowledge_graph_enabled_namespace, namespace: enabled_group)
  end

  describe '#admin_user?' do
    context 'with regular user' do
      subject(:context) { described_class.new(user) }

      it 'returns false' do
        expect(context.admin_user?).to be(false)
      end
    end

    context 'with admin user' do
      subject(:context) { described_class.new(admin) }

      before do
        allow(admin).to receive(:can_read_all_resources?).and_return(true)
      end

      it 'returns true' do
        expect(context.admin_user?).to be(true)
      end
    end

    context 'with nil user' do
      subject(:context) { described_class.new(nil) }

      it 'returns false' do
        expect(context.admin_user?).to be(false)
      end
    end
  end

  describe '#anonymous_user?' do
    context 'with user' do
      subject(:context) { described_class.new(user) }

      it 'returns false' do
        expect(context.anonymous_user?).to be(false)
      end
    end

    context 'with nil user' do
      subject(:context) { described_class.new(nil) }

      it 'returns true' do
        expect(context.anonymous_user?).to be(true)
      end
    end
  end

  describe '#internal_access?' do
    subject(:context) { described_class.new(target_user) }

    let(:target_user) { non_member }

    context 'when only private enabled root namespaces exist' do
      it 'returns false' do
        expect(context.internal_access?).to be(false)
      end
    end

    context 'when an internal enabled root namespace exists' do
      let_it_be(:internal_root) { create(:group, :internal) }
      let_it_be(:internal_enabled) { create(:knowledge_graph_enabled_namespace, namespace: internal_root) }

      it 'returns true for an authenticated human non-external user on Self-Managed' do
        expect(context.internal_access?).to be(true)
      end

      it 'memoizes the result within the same instance' do
        context

        control = ActiveRecord::QueryRecorder.new { context.internal_access? }
        cached = ActiveRecord::QueryRecorder.new { context.internal_access? }

        expect(control.count).to eq(1)
        expect(cached.count).to eq(0)
      end

      it 'returns false when the orbit_internal_visibility feature flag is disabled' do
        stub_feature_flags(orbit_internal_visibility: false)

        expect(context.internal_access?).to be(false)
      end

      it 'returns false on GitLab.com', :saas do
        expect(context.internal_access?).to be(false)
      end

      it 'returns false when gitlab_realm_saas? is true even if gitlab_com_subscriptions is disabled', :saas do
        stub_saas_features(gitlab_com_subscriptions: false)

        expect(context.internal_access?).to be(false)
      end

      it 'returns false when gitlab_com_subscriptions is enabled', :saas_gitlab_com_subscriptions do
        expect(context.internal_access?).to be(false)
      end

      it 'returns false when the user has a licensed namespace ban even on an unrelated root' do
        stub_licensed_features(unique_project_download_limit: true)
        create(:namespace_ban, user: target_user, namespace: non_enabled_group)

        expect(context.internal_access?).to be(false)
      end

      it 'returns true when unique_project_download_limit is not licensed even if the user has a namespace ban' do
        stub_licensed_features(unique_project_download_limit: false)
        create(:namespace_ban, user: target_user, namespace: internal_root)

        expect(context.internal_access?).to be(true)
      end

      context 'with an external user' do
        let(:target_user) { external_user }

        it 'returns false' do
          expect(context.internal_access?).to be(false)
        end
      end

      context 'with a bot user' do
        let(:target_user) { bot_user }

        it 'returns false' do
          expect(context.internal_access?).to be(false)
        end
      end

      context 'with a service account user' do
        let(:target_user) { create(:user, :service_account) }

        it 'returns false' do
          expect(context.internal_access?).to be(false)
        end
      end

      context 'with an anonymous user' do
        let(:target_user) { nil }

        it 'returns false' do
          expect(context.internal_access?).to be(false)
        end
      end

      context 'with an admin user who can read all resources' do
        let(:target_user) { admin }

        before do
          allow(admin).to receive(:can_read_all_resources?).and_return(true)
        end

        it 'returns false' do
          expect(context.internal_access?).to be(false)
        end
      end

      context 'with a user in another organization' do
        let(:other_organization) { create(:organization) }
        let(:target_user) { create(:user, organization: other_organization) }

        it 'returns false' do
          expect(context.internal_access?).to be(false)
        end
      end
    end

    context 'when a public enabled root namespace exists' do
      let_it_be(:public_root) { create(:group, :public) }
      let_it_be(:public_enabled) { create(:knowledge_graph_enabled_namespace, namespace: public_root) }

      it 'returns true for an authenticated human non-external user on Self-Managed' do
        expect(context.internal_access?).to be(true)
      end
    end
  end

  describe '#reporter_plus_traversal_ids' do
    subject(:context) { described_class.new(user) }

    let_it_be(:reporter_group) { create(:group) }
    let_it_be(:sec_manager_group) { create(:group) }

    before_all do
      create(:knowledge_graph_enabled_namespace, namespace: reporter_group)
      create(:knowledge_graph_enabled_namespace, namespace: sec_manager_group)
    end

    # Helper: extract just the path strings, ignoring role tags.
    def paths_only(result)
      result[:group_traversal_ids].map { |entry| entry.fetch('path') }
    end

    def path_to_roles(result)
      result[:group_traversal_ids].to_h { |entry| [entry.fetch('path'), entry.fetch('access_levels')] }
    end

    context 'on SaaS with the Orbit promo access gate', :saas_gitlab_com_subscriptions do
      let(:root_prefix) { "#{root_group.organization_id}/#{root_group.id}/" }

      it 'leaves out an enabled root group without the add-on or a trial' do
        expect(paths_only(context.reporter_plus_traversal_ids)).to be_empty
      end

      it 'includes an enabled root group with an active orbit_promo add-on' do
        create(:gitlab_subscription_add_on_purchase, :orbit_promo, namespace: root_group)

        expect(paths_only(context.reporter_plus_traversal_ids)).to include(root_prefix)
      end
    end

    context 'when user has reporter access to a root group' do
      it 'returns hash with group_traversal_ids containing role-tagged tuples' do
        result = context.reporter_plus_traversal_ids

        expect(result).to be_a(Hash)
        expect(result).to have_key(:group_traversal_ids)
        expect(result[:group_traversal_ids]).not_to be_empty
        expect(result[:group_traversal_ids]).to all(include('path', 'access_levels'))
        expect(result[:group_traversal_ids].flat_map(&:keys)).not_to include('access_level')
      end

      it 'tags each entry with integer access_levels matching Gitlab::Access' do
        result = context.reporter_plus_traversal_ids

        access_levels = result[:group_traversal_ids].map { |e| e.fetch('access_levels') }
        expect(access_levels).to all(be_an(Array))
        expect(access_levels.flatten).to all(be_a(Integer))
      end

      it 'marks reporter-only paths at exactly Gitlab::Access::REPORTER' do
        result = context.reporter_plus_traversal_ids

        root_prefix = "#{root_group.organization_id}/#{root_group.id}/"
        expect(path_to_roles(result)[root_prefix]).to eq([Gitlab::Access::REPORTER])
      end

      it 'formats traversal_ids as slash-separated with trailing slash' do
        paths = paths_only(context.reporter_plus_traversal_ids)

        expect(paths).to all(end_with('/'))
        expect(paths).to all(match(%r{\A[\d/]+\z}))
      end

      it 'prefixes traversal_ids with organization_id' do
        paths = paths_only(context.reporter_plus_traversal_ids)

        expect(paths).to all(start_with("#{root_group.organization_id}/"))
      end

      it 'compacts parent and subgroup into a single parent prefix via trie' do
        paths = paths_only(context.reporter_plus_traversal_ids)

        root_prefix = "#{root_group.organization_id}/#{root_group.id}/"
        subgroup_prefix = "#{root_group.organization_id}/#{subgroup.traversal_ids.join('/')}/"

        expect(paths).to include(root_prefix)
        expect(paths).not_to include(subgroup_prefix)
      end

      it 'observes traversal ID count metric' do
        expect(Gitlab::Metrics::KnowledgeGraph::TraversalIds).to receive(:observe_traversal_ids_count)
          .with(a_value > 0).at_least(:once)

        context.reporter_plus_traversal_ids
      end

      it 'memoizes the result within the same instance' do
        control = ActiveRecord::QueryRecorder.new { context.reporter_plus_traversal_ids }
        cached = ActiveRecord::QueryRecorder.new { context.reporter_plus_traversal_ids }

        expect(cached.count).to eq(0)
        expect(control.count).to be > 0
      end
    end

    context 'when user has security manager access on one path and reporter on another' do
      subject(:context) { described_class.new(member_user) }

      before_all do
        reporter_group.add_reporter(member_user)
        sec_manager_group.add_security_manager(member_user)
      end

      it 'tags the security-manager path with SECURITY_MANAGER and the reporter path with REPORTER' do
        result = context.reporter_plus_traversal_ids

        reporter_prefix = "#{reporter_group.organization_id}/#{reporter_group.id}/"
        sec_manager_prefix = "#{sec_manager_group.organization_id}/#{sec_manager_group.id}/"

        mapping = path_to_roles(result)
        expect(mapping[reporter_prefix]).to eq([Gitlab::Access::REPORTER])
        expect(mapping[sec_manager_prefix]).to eq([Gitlab::Access::SECURITY_MANAGER])
      end
    end

    context 'when user has developer access (above security manager)' do
      subject(:context) { described_class.new(member_user) }

      before_all do
        enabled_group.add_developer(member_user)
      end

      it 'tags the path with the raw Developer access level' do
        result = context.reporter_plus_traversal_ids

        prefix = "#{enabled_group.organization_id}/#{enabled_group.id}/"
        expect(path_to_roles(result)[prefix]).to eq([Gitlab::Access::DEVELOPER])
      end
    end

    context 'when user has access via a GroupGroupLink' do
      # The shared group is tagged at LEAST(link_access, direct_access_on_sharer).
      # GroupGroupLink.group_access is restricted to [Guest, Planner, Reporter,
      # Developer, Maintainer, Owner].
      context 'when direct access on the sharer exceeds the link level' do
        subject(:context) { described_class.new(member_user) }

        before_all do
          create(:group_group_link, shared_group: enabled_group, shared_with_group: non_enabled_group,
            group_access: Gitlab::Access::MAINTAINER)
          non_enabled_group.add_developer(member_user)
        end

        it 'tags the shared group at the link cap (LEAST(MAINTAINER, DEVELOPER) = DEVELOPER)' do
          result = context.reporter_plus_traversal_ids

          shared_prefix = "#{enabled_group.organization_id}/#{enabled_group.id}/"
          expect(path_to_roles(result)[shared_prefix]).to eq([Gitlab::Access::DEVELOPER])
        end
      end

      context 'when direct access on the sharer is below the link level' do
        subject(:context) { described_class.new(member_user) }

        before_all do
          create(:group_group_link, shared_group: enabled_group, shared_with_group: non_enabled_group,
            group_access: Gitlab::Access::MAINTAINER)
          non_enabled_group.add_reporter(member_user)
        end

        it 'tags the shared group at the direct cap (LEAST(MAINTAINER, REPORTER) = REPORTER)' do
          result = context.reporter_plus_traversal_ids

          shared_prefix = "#{enabled_group.organization_id}/#{enabled_group.id}/"
          expect(path_to_roles(result)[shared_prefix]).to eq([Gitlab::Access::REPORTER])
        end
      end
    end

    context 'when user has security manager access on the same path that also yields reporter rows' do
      subject(:context) { described_class.new(member_user) }

      before_all do
        enabled_group.add_security_manager(member_user)
      end

      it 'keeps the higher role on that path' do
        result = context.reporter_plus_traversal_ids

        promoted_prefix = "#{enabled_group.organization_id}/#{enabled_group.id}/"
        expect(path_to_roles(result)[promoted_prefix]).to eq([Gitlab::Access::SECURITY_MANAGER])
      end
    end

    context 'when user has access to a subgroup but not the parent' do
      subject(:context) { described_class.new(subgroup_reporter) }

      it 'returns the subgroup traversal path, not the parent' do
        paths = paths_only(context.reporter_plus_traversal_ids)

        sub_prefix = "#{subgroup.organization_id}/#{subgroup.traversal_ids.join('/')}/"
        root_only = "#{root_group.organization_id}/#{root_group.id}/"

        expect(paths).to include(sub_prefix)
        expect(paths).not_to include(root_only)
      end
    end

    context 'when user has access to multiple unrelated groups' do
      subject(:context) { described_class.new(member_user) }

      before_all do
        enabled_group.add_reporter(member_user)
        reporter_group.add_reporter(member_user)
      end

      it 'returns separate traversal paths for each group' do
        paths = paths_only(context.reporter_plus_traversal_ids)

        expect(paths.size).to be >= 2
        expect(paths).to include("#{enabled_group.organization_id}/#{enabled_group.id}/")
        expect(paths).to include("#{reporter_group.organization_id}/#{reporter_group.id}/")
      end
    end

    context 'when user has access to both parent and child' do
      subject(:context) { described_class.new(member_user) }

      before_all do
        root_group.add_reporter(member_user)
        subgroup.add_reporter(member_user)
      end

      it 'deduplicates via trie to parent prefix only' do
        paths = paths_only(context.reporter_plus_traversal_ids)
        parent_prefix = "#{root_group.organization_id}/#{root_group.id}/"
        child_prefix = "#{root_group.organization_id}/#{subgroup.traversal_ids.join('/')}/"

        expect(paths).to include(parent_prefix)
        expect(paths).not_to include(child_prefix)
      end
    end

    context 'when user has access to deeply nested group' do
      let_it_be(:deep_group) { create(:group, :private, parent: subgroup, reporters: member_user) }

      subject(:context) { described_class.new(member_user) }

      it 'returns the full traversal path for the leaf group' do
        paths = paths_only(context.reporter_plus_traversal_ids)

        expected = "#{deep_group.organization_id}/#{deep_group.traversal_ids.join('/')}/"
        expect(paths).to include(expected)
        expect(paths.size).to eq(1)
      end
    end

    context 'when user has reporter access to enabled and non-enabled roots' do
      subject(:context) { described_class.new(member_user) }

      before_all do
        enabled_group.add_reporter(member_user)
        non_enabled_group.add_reporter(member_user)
      end

      it 'includes only paths under enabled root namespaces' do
        paths = paths_only(context.reporter_plus_traversal_ids)

        expect(paths).to contain_exactly("#{enabled_group.organization_id}/#{enabled_group.id}/")
      end
    end

    context 'when user has several paths with different access levels' do
      subject(:context) { described_class.new(member_user) }

      let_it_be(:maintainer_subgroup) { create(:group, parent: reporter_group) }

      before_all do
        reporter_group.add_reporter(member_user)
        maintainer_subgroup.add_maintainer(member_user)
        sec_manager_group.add_security_manager(member_user)
      end

      it 'returns the exact payload, sorted by path' do
        expected = [
          { 'path' => reporter_group.traversal_path(with_organization: true),
            'access_levels' => [Gitlab::Access::REPORTER] },
          { 'path' => maintainer_subgroup.traversal_path(with_organization: true),
            'access_levels' => [Gitlab::Access::MAINTAINER] },
          { 'path' => sec_manager_group.traversal_path(with_organization: true),
            'access_levels' => [Gitlab::Access::SECURITY_MANAGER] }
        ].sort_by { |entry| entry['path'] }

        expect(context.reporter_plus_traversal_ids).to eq({ group_traversal_ids: expected })
      end

      it 'stops at the limit of member group entries' do
        stub_const('Analytics::Orbit::MemberGroups::MAX_ENTRIES', 2)

        expect(paths_only(context.reporter_plus_traversal_ids)).to eq(
          [reporter_group, maintainer_subgroup, sec_manager_group]
            .map { |group| group.traversal_path(with_organization: true) }.sort.first(2)
        )
      end
    end

    context 'when user has no group access' do
      subject(:context) { described_class.new(non_member) }

      it 'returns hash with empty group_traversal_ids' do
        result = context.reporter_plus_traversal_ids

        expect(result).to eq({ group_traversal_ids: [] })
      end
    end

    context 'when user has guest access only' do
      before_all do
        enabled_group.add_guest(member_user)
      end

      subject(:context) { described_class.new(member_user) }

      it 'does not include guest-only groups' do
        result = context.reporter_plus_traversal_ids

        expect(result).to eq({ group_traversal_ids: [] })
      end
    end

    context 'with nil user' do
      subject(:context) { described_class.new(nil) }

      it 'returns hash with empty group_traversal_ids' do
        result = context.reporter_plus_traversal_ids

        expect(result).to eq({ group_traversal_ids: [] })
      end
    end
  end

  describe '#has_enabled_namespaces?' do
    context 'with admin user' do
      subject(:context) { described_class.new(admin) }

      before do
        allow(admin).to receive(:can_read_all_resources?).and_return(true)
      end

      it 'returns true regardless of enabled namespaces' do
        expect(context.has_enabled_namespaces?).to be(true)
      end
    end

    context 'with nil user' do
      subject(:context) { described_class.new(nil) }

      it 'returns false' do
        expect(context.has_enabled_namespaces?).to be(false)
      end
    end

    context 'with user who has groups in enabled namespaces' do
      subject(:context) { described_class.new(user) }

      it 'returns true' do
        expect(context.has_enabled_namespaces?).to be(true)
      end

      context 'on SaaS with the Orbit promo access gate', :saas_gitlab_com_subscriptions do
        it 'returns false when the enabled group has no add-on or trial' do
          expect(context.has_enabled_namespaces?).to be(false)
        end
      end
    end

    context 'with user who has no groups in enabled namespaces' do
      before_all do
        non_enabled_group.add_reporter(member_user)
      end

      subject(:context) { described_class.new(member_user) }

      it 'returns false' do
        expect(context.has_enabled_namespaces?).to be(false)
      end
    end

    context 'with user who has no reporter+ group memberships' do
      subject(:context) { described_class.new(non_member) }

      it 'returns false without querying EnabledNamespace' do
        expect(Analytics::KnowledgeGraph::EnabledNamespace).not_to receive(:for_root_namespace_id)

        expect(context.has_enabled_namespaces?).to be(false)
      end
    end

    context 'with user who has reporter access only on a subgroup of an enabled root' do
      subject(:context) { described_class.new(subgroup_reporter) }

      it 'returns true' do
        expect(context.has_enabled_namespaces?).to be(true)
      end
    end

    context 'with user whose only reporter+ access to an enabled namespace is via group_group_link' do
      before_all do
        create(:group_group_link, shared_group: enabled_group, shared_with_group: non_enabled_group,
          group_access: Gitlab::Access::REPORTER)
        non_enabled_group.add_reporter(member_user)
      end

      subject(:context) { described_class.new(member_user) }

      it 'returns true' do
        expect(context.has_enabled_namespaces?).to be(true)
      end
    end

    context 'when group_group_link grants only guest access to an enabled namespace' do
      before_all do
        create(:group_group_link, shared_group: enabled_group, shared_with_group: non_enabled_group,
          group_access: Gitlab::Access::GUEST)
        non_enabled_group.add_reporter(member_user)
      end

      subject(:context) { described_class.new(member_user) }

      it 'returns false' do
        expect(context.has_enabled_namespaces?).to be(false)
      end
    end

    context 'when an internal enabled root namespace exists' do
      let_it_be(:internal_root) { create(:group, :internal) }
      let_it_be(:internal_enabled) { create(:knowledge_graph_enabled_namespace, namespace: internal_root) }

      it 'returns true for a human non-external user with no memberships on Self-Managed' do
        expect(described_class.new(non_member).has_enabled_namespaces?).to be(true)
      end

      it 'returns false when the orbit_internal_visibility feature flag is disabled' do
        stub_feature_flags(orbit_internal_visibility: false)

        expect(described_class.new(non_member).has_enabled_namespaces?).to be(false)
      end

      it 'returns false when the user has a licensed namespace ban and no memberships' do
        stub_licensed_features(unique_project_download_limit: true)
        create(:namespace_ban, user: non_member, namespace: non_enabled_group)

        expect(described_class.new(non_member).has_enabled_namespaces?).to be(false)
      end

      it 'returns true when a banned user still holds Reporter+ membership in an enabled root' do
        stub_licensed_features(unique_project_download_limit: true)
        create(:namespace_ban, user: subgroup_reporter, namespace: non_enabled_group)

        expect(described_class.new(subgroup_reporter).has_enabled_namespaces?).to be(true)
      end

      it 'returns false on GitLab.com for a user with no memberships', :saas do
        expect(described_class.new(non_member).has_enabled_namespaces?).to be(false)
      end

      it 'returns false for an external user with no memberships' do
        expect(described_class.new(external_user).has_enabled_namespaces?).to be(false)
      end

      it 'returns false for a bot user with no memberships' do
        expect(described_class.new(bot_user).has_enabled_namespaces?).to be(false)
      end
    end
  end

  describe '.for' do
    context 'with a request store', :request_store do
      it 'returns the same context for the same user' do
        first_context = described_class.for(user)

        expect(described_class.for(user)).to be(first_context)
      end

      it 'returns a different context for a different user' do
        expect(described_class.for(user)).not_to be(described_class.for(admin))
      end

      it 'returns the same context for an anonymous user' do
        first_context = described_class.for(nil)

        expect(described_class.for(nil)).to be(first_context)
      end
    end

    it 'returns a new context without a request store' do
      first_context = described_class.for(user)

      expect(described_class.for(user)).not_to be(first_context)
    end
  end

  describe '#enabled_root_namespace?' do
    it 'is true for a Reporter in a group under an enabled root' do
      expect(described_class.new(subgroup_reporter).enabled_root_namespace?(root_group.id)).to be(true)
    end

    it 'is false for an anonymous user' do
      expect(described_class.new(nil).enabled_root_namespace?(root_group.id)).to be(false)
    end

    it 'is false for a Guest under that root' do
      subgroup.add_guest(member_user)

      expect(described_class.new(member_user).enabled_root_namespace?(root_group.id)).to be(false)
    end

    it 'is false for a root where the member is a Reporter but Orbit is off' do
      non_enabled_group.add_reporter(member_user)

      expect(described_class.new(member_user).enabled_root_namespace?(non_enabled_group.id)).to be(false)
    end

    context 'with an administrator who can read all resources' do
      subject(:context) { described_class.new(admin) }

      before do
        allow(admin).to receive(:can_read_all_resources?).and_return(true)
      end

      it 'is true for an enabled root without membership' do
        expect(context.enabled_root_namespace?(root_group.id)).to be(true)
      end

      it 'is false for a root where Orbit is off' do
        expect(context.enabled_root_namespace?(non_enabled_group.id)).to be(false)
      end

      it 'is false for an enabled root that the promo gate does not entitle' do
        stub_saas_features(gitlab_com_subscriptions: true)

        expect(context.enabled_root_namespace?(root_group.id)).to be(false)
      end
    end

    context 'with internal and public enabled roots on Self-Managed' do
      let_it_be(:internal_root) { create(:group, :internal) }
      let_it_be(:public_root) { create(:group, :public) }
      let_it_be(:disabled_internal_root) { create(:group, :internal) }

      before_all do
        create(:knowledge_graph_enabled_namespace, namespace: internal_root)
        create(:knowledge_graph_enabled_namespace, namespace: public_root)
      end

      it 'is true for an enabled internal root without membership' do
        expect(described_class.new(non_member).enabled_root_namespace?(internal_root.id)).to be(true)
      end

      it 'is true for a hybrid user on both their private member root and an internal root', :aggregate_failures do
        hybrid_context = described_class.new(subgroup_reporter)

        expect(hybrid_context.enabled_root_namespace?(root_group.id)).to be(true)
        expect(hybrid_context.enabled_root_namespace?(internal_root.id)).to be(true)
      end

      it 'is false when the orbit_internal_visibility feature flag is disabled' do
        stub_feature_flags(orbit_internal_visibility: false)

        expect(described_class.new(non_member).enabled_root_namespace?(internal_root.id)).to be(false)
      end

      it 'is true for an enabled public root without membership' do
        expect(described_class.new(non_member).enabled_root_namespace?(public_root.id)).to be(true)
      end

      it 'is false for an internal root where Orbit is off' do
        expect(described_class.new(non_member).enabled_root_namespace?(disabled_internal_root.id)).to be(false)
      end

      it 'is false for a private enabled root without membership' do
        expect(described_class.new(non_member).enabled_root_namespace?(root_group.id)).to be(false)
      end

      it 'is false for a non-member internal root when the user has a licensed namespace ban', :aggregate_failures do
        stub_licensed_features(unique_project_download_limit: true)
        create(:namespace_ban, user: subgroup_reporter, namespace: non_enabled_group)

        banned_context = described_class.new(subgroup_reporter)
        expect(banned_context.enabled_root_namespace?(internal_root.id)).to be(false)
        expect(banned_context.enabled_root_namespace?(root_group.id)).to be(true)
      end

      it 'is false for an enabled internal root in another organization' do
        other_organization = create(:organization)
        other_org_root = create(:group, :internal, organization: other_organization)
        create(:knowledge_graph_enabled_namespace, namespace: other_org_root)

        expect(described_class.new(non_member).enabled_root_namespace?(other_org_root.id)).to be(false)
      end

      it 'is false on GitLab.com', :saas do
        expect(described_class.new(non_member).enabled_root_namespace?(internal_root.id)).to be(false)
      end

      it 'is false for an external user' do
        expect(described_class.new(external_user).enabled_root_namespace?(internal_root.id)).to be(false)
      end
    end
  end

  describe '#traversal_paths_in_scope' do
    before_all do
      non_enabled_group.add_guest(user)
    end

    let(:subgroup_path) { subgroup.traversal_path(with_organization: true) }
    let(:project_path) { project.project_namespace.traversal_path(with_organization: true) }
    let(:other_group_path) { non_enabled_group.traversal_path(with_organization: true) }
    let(:paths) { [subgroup_path, project_path, other_group_path] }

    it 'returns the paths under an enabled root where the user is a Reporter' do
      paths_in_scope = described_class.new(user).traversal_paths_in_scope(paths)

      expect(paths_in_scope).to match_array([subgroup_path, project_path])
    end

    it 'returns no paths for a non-member internal user' do
      internal_root = create(:group, :internal)
      create(:knowledge_graph_enabled_namespace, namespace: internal_root)
      internal_path = internal_root.traversal_path(with_organization: true)

      expect(described_class.new(non_member).traversal_paths_in_scope([internal_path])).to be_empty
    end

    it 'returns all paths for an admin' do
      allow(admin).to receive(:can_read_all_resources?).and_return(true)

      expect(described_class.new(admin).traversal_paths_in_scope(paths)).to eq(paths)
    end

    it 'returns no paths for an anonymous user' do
      expect(described_class.new(nil).traversal_paths_in_scope(paths)).to be_empty
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Groups::Security::DependencyFirewallController, :saas_dependency_firewall,
  feature_category: :dependency_firewall do
  include Security::PolicyAvailabilityHelpers

  let_it_be_with_reload(:group) { create(:group, :public) }
  let_it_be(:developer) { create(:user, developer_of: group) }
  let_it_be(:reporter) { create(:user, reporter_of: group) }
  let_it_be(:guest) { create(:user, guest_of: group) }
  let_it_be(:non_member) { create(:user) }

  let(:current_user) { developer }

  before do
    stub_licensed_features(security_orchestration_policies: true, dependency_firewall: true)
    group.namespace_settings.update!(dependency_firewall_enabled: true)
    sign_in(current_user) if current_user
  end

  subject(:request_show) { get group_security_dependency_firewall_path(group) }

  shared_examples 'showing the dashboard' do
    it 'renders the dashboard', :aggregate_failures do
      request_show

      expect(response).to have_gitlab_http_status(:ok)
      expect(response.body).to include('js-dependency-firewall-dashboard')
      expect(response.body).not_to include('js-dependency-firewall-entry')
    end
  end

  shared_examples 'showing the entry page' do
    it 'renders the entry page', :aggregate_failures do
      request_show

      expect(response).to have_gitlab_http_status(:ok)
      expect(response.body).to include('js-dependency-firewall-entry')
      expect(response.body).not_to include('js-dependency-firewall-dashboard')
    end
  end

  shared_examples 'hiding the dashboard' do
    it 'returns 404' do
      request_show

      expect(response).to have_gitlab_http_status(:not_found)
    end
  end

  describe 'authorization' do
    context 'with a developer' do
      it_behaves_like 'showing the dashboard'
    end

    # Developer is the minimum role: widening the ability to Reporter or Guest
    # has to fail one of these two.
    context 'with a reporter' do
      let(:current_user) { reporter }

      it_behaves_like 'hiding the dashboard'
    end

    context 'with a guest' do
      let(:current_user) { guest }

      it_behaves_like 'hiding the dashboard'
    end

    context 'with a non-member' do
      let(:current_user) { non_member }

      it_behaves_like 'hiding the dashboard'
    end

    context 'with an anonymous user' do
      let(:current_user) { nil }

      it_behaves_like 'hiding the dashboard'
    end
  end

  describe 'while the firewall is off' do
    let_it_be(:subgroup) { create(:group, :public, parent: group) }
    let_it_be(:owner) { create(:user, owner_of: group) }
    let_it_be(:security_manager) { create(:user, security_manager_of: group) }
    let_it_be(:minimal_access_member) { create(:group_member, :minimal_access, source: group).user }

    before do
      group.namespace_settings.update!(dependency_firewall_enabled: false)
    end

    it_behaves_like 'showing the entry page'

    it 'passes the group path to the page' do
      request_show

      entry = Nokogiri::HTML.parse(response.body).at_css('#js-dependency-firewall-entry')

      expect(entry['data-full-path']).to eq(group.full_path)
    end

    context 'with an owner' do
      let(:current_user) { owner }

      it_behaves_like 'showing the entry page'
    end

    context 'with a security manager' do
      let(:current_user) { security_manager }

      it_behaves_like 'showing the entry page'
    end

    context 'with a reporter, below the Developer minimum' do
      let(:current_user) { reporter }

      it_behaves_like 'hiding the dashboard'
    end

    context 'with a guest' do
      let(:current_user) { guest }

      it_behaves_like 'hiding the dashboard'
    end

    context 'with a Minimal Access member' do
      let(:current_user) { minimal_access_member }

      before do
        stub_licensed_features(
          security_orchestration_policies: true, dependency_firewall: true, minimal_access_role: true
        )
      end

      it_behaves_like 'hiding the dashboard'
    end

    context 'with a non-member' do
      let(:current_user) { non_member }

      it_behaves_like 'hiding the dashboard'
    end

    context 'with an anonymous user' do
      let(:current_user) { nil }

      it_behaves_like 'hiding the dashboard'
    end

    context 'with a subgroup' do
      subject(:request_show) { get group_security_dependency_firewall_path(subgroup) }

      it_behaves_like 'hiding the dashboard'
    end

    context 'when dependency_firewall_plg_entry is disabled' do
      before do
        stub_feature_flags(dependency_firewall_plg_entry: false)
      end

      it_behaves_like 'hiding the dashboard'
    end

    context 'when the dependency firewall is not licensed' do
      before do
        stub_licensed_features(security_orchestration_policies: true, dependency_firewall: false)
      end

      it_behaves_like 'hiding the dashboard'
    end

    context 'when not on GitLab.com' do
      before do
        stub_saas_features(dependency_firewall: false)
      end

      it_behaves_like 'hiding the dashboard'
    end

    # mode_for will gain a credit check that page loads must not reach:
    # https://gitlab.com/gitlab-org/gitlab/-/work_items/643045
    it 'does not resolve the enforcement mode' do
      expect(::Security::DependencyFirewall::Availability).not_to receive(:mode_for)
      expect(::Security::DependencyFirewall::Availability).not_to receive(:enforced_for?)

      request_show
      get group_path(group)
    end

    # The menu builds this check into every group page.
    it 'adds no queries to a group page', :request_store, :use_sql_query_cache do
      stub_ability(current_user, group, read_dependency_firewall: false)
      get group_path(group) # warm-up
      control = ActiveRecord::QueryRecorder.new(skip_cached: false) { get group_path(group) }

      reset_stubbed_abilities

      expect { get group_path(group) }.to issue_same_number_of_queries_as(control)
    end
  end

  describe 'new policy button' do
    before do
      allow(Ability).to receive(:allowed?).and_call_original
    end

    it 'links to the dependency firewall policy editor with the dashboard return path' do
      request_show

      dashboard = Nokogiri::HTML.parse(response.body).at_css('#js-dependency-firewall-dashboard')

      expect(dashboard['data-new-policy-path']).to eq(
        new_group_security_policy_path(
          group,
          type: 'dependency_firewall_policy',
          continue: { to: group_security_dependency_firewall_path(group) }
        )
      )
    end

    context 'when the user can create security policies' do
      before do
        allow(Ability).to receive(:allowed?).with(current_user, :create_security_policy, group).and_return(true)
      end

      it 'enables the new policy button' do
        request_show

        expect(response.body).to include('data-disable-new-policy="false"')
      end
    end

    context 'when the user cannot create security policies' do
      before do
        allow(Ability).to receive(:allowed?).with(current_user, :create_security_policy, group).and_return(false)
      end

      it 'disables the new policy button' do
        request_show

        expect(response.body).to include('data-disable-new-policy="true"')
      end
    end
  end

  describe 'package rules tab' do
    context 'when the access and package version flags are enabled for the group' do
      before do
        stub_feature_flags(dependency_firewall_access: group, dependency_firewall_package_version: group)
      end

      it 'enables the package rules tab' do
        request_show

        expect(response.body).to include('data-package-rules-enabled="true"')
      end
    end

    context 'when the package version flag is enabled only for another group' do
      before do
        stub_feature_flags(dependency_firewall_access: group, dependency_firewall_package_version: create(:group))
      end

      it 'disables the package rules tab' do
        request_show

        expect(response.body).to include('data-package-rules-enabled="false"')
      end
    end

    context 'when the package version flag is disabled' do
      before do
        stub_feature_flags(dependency_firewall_access: group, dependency_firewall_package_version: false)
      end

      it 'disables the package rules tab' do
        request_show

        expect(response.body).to include('data-package-rules-enabled="false"')
      end
    end
  end

  describe 'enforcement banner data' do
    let_it_be(:owner) { create(:user, owner_of: group) }
    let_it_be(:subgroup) { create(:group, parent: group) }

    subject(:request_show) { get group_security_dependency_firewall_path(subgroup) }

    context 'with a root group owner' do
      let(:current_user) { owner }

      it 'links to the root group setting' do
        request_show

        dashboard = Nokogiri::HTML.parse(response.body).at_css('#js-dependency-firewall-dashboard')

        expect(dashboard['data-enforcement-settings-path'])
          .to eq("/groups/#{group.full_path}/-/settings/secure#js-dependency-firewall-settings")
      end
    end

    context 'with a developer' do
      it 'omits the enforcement settings path' do
        request_show

        dashboard = Nokogiri::HTML.parse(response.body).at_css('#js-dependency-firewall-dashboard')

        expect(dashboard.attributes).not_to include('data-enforcement-settings-path')
      end
    end
  end

  describe 'availability' do
    context 'when the dependency_firewall_access feature flag is disabled' do
      before do
        stub_feature_flags(dependency_firewall_access: false)
      end

      it_behaves_like 'hiding the dashboard'
    end

    context 'when the dependency firewall is not licensed' do
      before do
        stub_licensed_features(security_orchestration_policies: true, dependency_firewall: false)
      end

      it_behaves_like 'hiding the dashboard'
    end

    context 'when the group is monitoring the dependency firewall' do
      before do
        stub_dependency_firewall_monitoring(group, security_orchestration_policies: true)
      end

      it_behaves_like 'showing the dashboard'

      context 'with a reporter' do
        let(:current_user) { reporter }

        it_behaves_like 'hiding the dashboard'
      end

      context 'with a guest' do
        let(:current_user) { guest }

        it_behaves_like 'hiding the dashboard'
      end

      context 'when the dependency_firewall_monitor_mode feature flag is disabled' do
        before do
          stub_feature_flags(dependency_firewall_monitor_mode: false)
        end

        it_behaves_like 'showing the entry page'

        context 'when dependency_firewall_plg_entry is disabled' do
          before do
            stub_feature_flags(dependency_firewall_plg_entry: false)
          end

          it_behaves_like 'hiding the dashboard'
        end
      end
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DependencyFirewallHelper, feature_category: :dependency_firewall do
  let(:user) { build_stubbed(:user) }
  let(:root_group) { build_stubbed(:group, name: 'Root group', path: 'root-group') }
  let(:subgroup) { build_stubbed(:group, parent: root_group) }
  let(:project) { build_stubbed(:project, group: subgroup) }

  before do
    allow(helper).to receive_messages(current_user: user, can_create_or_modify_security_policy?: true)
    stub_ability(user, root_group, update_dependency_firewall_setting: false)
    allow(::Security::DependencyFirewall::Availability)
      .to receive(:package_version_rules_enabled?).and_return(false)
  end

  describe '#dependency_firewall_dashboard_data' do
    subject(:data) { helper.dependency_firewall_dashboard_data(container) }

    context 'with a subgroup' do
      let(:container) { subgroup }

      it 'returns the group dashboard data with the root group name' do
        expect(data).to eq(
          namespace_type: 'group',
          full_path: subgroup.full_path,
          new_policy_path: new_group_security_policy_path(subgroup, type: 'dependency_firewall_policy',
            continue: { to: group_security_dependency_firewall_path(subgroup) }),
          disable_new_policy: 'false',
          package_rules_enabled: 'false',
          root_group_name: 'Root group',
          enforcement_settings_path: nil
        )
      end
    end

    context 'with a project in a subgroup' do
      let(:container) { project }

      it 'returns the project dashboard data with the root group name' do
        expect(data).to eq(
          namespace_type: 'project',
          full_path: project.full_path,
          new_policy_path: new_project_security_policy_path(project, type: 'dependency_firewall_policy',
            continue: { to: project_security_dependency_firewall_path(project) }),
          disable_new_policy: 'false',
          package_rules_enabled: 'false',
          root_group_name: 'Root group',
          enforcement_settings_path: nil
        )
      end
    end

    context 'with a project in a personal namespace' do
      let(:container) { build_stubbed(:project, namespace: build_stubbed(:user, :with_namespace).namespace) }

      it 'omits the root group name and the enforcement settings path', :aggregate_failures do
        expect(data[:root_group_name]).to be_nil
        expect(data[:enforcement_settings_path]).to be_nil
      end
    end

    context 'when the user can update the root group dependency firewall setting' do
      before do
        stub_ability(user, root_group, update_dependency_firewall_setting: true)
      end

      where(:container) { [ref(:root_group), ref(:subgroup), ref(:project)] }

      with_them do
        it 'links to the root group secure settings' do
          expect(data[:enforcement_settings_path])
            .to eq('/groups/root-group/-/settings/secure#js-dependency-firewall-settings')
        end
      end
    end

    context 'when the user cannot create or modify policies' do
      let(:container) { subgroup }

      before do
        allow(helper).to receive(:can_create_or_modify_security_policy?).with(subgroup).and_return(false)
      end

      it 'disables the new policy button' do
        expect(data[:disable_new_policy]).to eq('true')
      end
    end

    context 'when package version rules are enabled' do
      let(:container) { project }

      before do
        allow(::Security::DependencyFirewall::Availability)
          .to receive(:package_version_rules_enabled?).with(project).and_return(true)
      end

      it 'enables package rules' do
        expect(data[:package_rules_enabled]).to eq('true')
      end
    end
  end
end

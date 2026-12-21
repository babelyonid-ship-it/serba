# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Governance::AgentGovernance, feature_category: :software_composition_analysis do
  describe '.enabled_for?' do
    let_it_be_with_reload(:group) { create(:group) }
    let_it_be_with_reload(:project) { create(:project, group: group) }
    let_it_be_with_reload(:personal_project) do
      create(:project, namespace: create(:user, :with_namespace).namespace)
    end

    subject(:enabled) { described_class.enabled_for?(project) }

    it { is_expected.to be(false) }

    it 'reads the project setting' do
      project.project_setting.update!(ai_governance_enabled: true)

      expect(enabled).to be(true)
    end

    it 'reads the project setting for a personal namespace on self-managed' do
      personal_project.project_setting.update!(ai_governance_enabled: true)

      expect(described_class.enabled_for?(personal_project)).to be(true)
    end

    it 'reads the namespace setting of a group container' do
      group.namespace_settings.update!(ai_governance_enabled: true)

      expect(described_class.enabled_for?(group)).to be(true)
    end

    context 'on GitLab.com' do
      before do
        stub_saas_features(gitlab_com_subscriptions: true)
      end

      it 'reads the project setting' do
        project.project_setting.update!(ai_governance_enabled: true)

        expect(enabled).to be(true)
      end

      it 'is false for a project in a personal namespace' do
        personal_project.project_setting.update!(ai_governance_enabled: true)

        expect(described_class.enabled_for?(personal_project)).to be(false)
      end

      it 'is false for a personal namespace container' do
        personal_project.namespace.namespace_settings.update!(ai_governance_enabled: true)

        expect(described_class.enabled_for?(personal_project.namespace)).to be(false)
      end
    end
  end

  describe '.gated_off?' do
    let_it_be_with_reload(:group) { create(:group) }
    let_it_be_with_reload(:project) { create(:project, group: group) }

    it 'is true when the gate is on and AI Governance is off' do
      expect(described_class.gated_off?(project)).to be(true)
    end

    it 'is false when AI Governance is on' do
      project.project_setting.update!(ai_governance_enabled: true)

      expect(described_class.gated_off?(project)).to be(false)
    end

    it 'is false when the ai_governance_session_gate feature flag is disabled' do
      stub_feature_flags(ai_governance_session_gate: false)

      expect(described_class.gated_off?(project)).to be(false)
    end

    it 'reads the namespace setting of a group container' do
      group.namespace_settings.update!(ai_governance_enabled: true)

      expect(described_class.gated_off?(group)).to be(false)
    end

    it 'follows a value locked by the group' do
      group.namespace_settings.update!(ai_governance_enabled: true, lock_ai_governance_enabled: true)

      expect(described_class.gated_off?(project.reload)).to be(false)
    end
  end

  describe '.external_agents_captured?' do
    let_it_be_with_reload(:project) { create(:project, group: create(:group)) }

    subject(:captured) { described_class.external_agents_captured?(project) }

    it { is_expected.to be(false) }

    it 'is false when only AI Governance is on' do
      project.project_setting.update!(ai_governance_enabled: true)

      expect(captured).to be(false)
    end

    it 'is false when only the external agents setting is on' do
      project.project_setting.update!(ai_governance_external_agents_dashboard_enabled: true)

      expect(captured).to be(false)
    end

    it 'is true when AI Governance and the external agents setting are on' do
      project.project_setting.update!(
        ai_governance_enabled: true, ai_governance_external_agents_dashboard_enabled: true
      )

      expect(captured).to be(true)
    end

    context 'when the ai_governance_session_gate feature flag is disabled' do
      before do
        stub_feature_flags(ai_governance_session_gate: false)
      end

      it 'is true when the top-level group has external agents on, whatever AI Governance is' do
        expect(captured).to be(true)
      end

      it 'is false when the top-level group has external agents off, even with AI Governance on' do
        project.project_setting.update!(ai_governance_enabled: true)
        project.root_ancestor.namespace_settings.update!(duo_external_agents_enabled: false)

        expect(captured).to be(false)
      end
    end
  end

  describe '.report_disabled_to?' do
    let_it_be_with_reload(:project) { create(:project, :public) }
    let_it_be(:developer) { create(:user, developer_of: project) }
    let_it_be(:guest) { create(:user, guest_of: project) }
    let_it_be(:non_member) { create(:user) }

    it 'reports it to developers when governance is off' do
      expect(described_class.report_disabled_to?(developer, project)).to be(true)
    end

    it 'does not report it to guests or non-members' do
      expect(described_class.report_disabled_to?(guest, project)).to be(false)
      expect(described_class.report_disabled_to?(non_member, project)).to be(false)
    end

    it 'reports it to admins in admin mode', :enable_admin_mode do
      expect(described_class.report_disabled_to?(create(:admin), project)).to be(true)
    end

    it 'does not report it to admins outside admin mode' do
      expect(described_class.report_disabled_to?(create(:admin), project)).to be(false)
    end

    it 'does not report it when governance and external agent capture are on' do
      project.project_setting.update!(
        ai_governance_enabled: true, ai_governance_external_agents_dashboard_enabled: true
      )

      expect(described_class.report_disabled_to?(developer, project)).to be(false)
    end

    it 'reports it to developers when governance is on and external agent capture is off' do
      project.project_setting.update!(ai_governance_enabled: true)

      expect(described_class.report_disabled_to?(developer, project)).to be(true)
    end

    it 'does not report it to guests when governance is on and external agent capture is off' do
      project.project_setting.update!(ai_governance_enabled: true)

      expect(described_class.report_disabled_to?(guest, project)).to be(false)
    end

    it 'does not report it when the ai_governance_session_gate feature flag is disabled' do
      stub_feature_flags(ai_governance_session_gate: false)

      expect(described_class.report_disabled_to?(developer, project)).to be(false)
    end

    it 'does not report external agent capture being off when the feature flag is disabled' do
      stub_feature_flags(ai_governance_session_gate: false)
      project.project_setting.update!(ai_governance_enabled: true)

      expect(described_class.report_disabled_to?(developer, project)).to be(false)
    end
  end
end

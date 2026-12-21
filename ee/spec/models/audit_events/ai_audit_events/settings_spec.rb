# frozen_string_literal: true

require 'spec_helper'

RSpec.describe AuditEvents::AiAuditEvents::Settings, feature_category: :audit_events do
  describe '.storage_enabled?' do
    using RSpec::Parameterized::TableSyntax

    subject(:storage_enabled) { described_class.storage_enabled?(resource, source: source) }

    let_it_be_with_reload(:project) { create(:project) }
    let_it_be_with_reload(:group) { create(:group) }

    let(:source) { :gitlab_duo }

    context 'when the ai_governance_session_gate feature flag is disabled' do
      before do
        stub_feature_flags(ai_governance_session_gate: false)
      end

      context 'with a project' do
        let(:resource) { project }

        it { is_expected.to be(false) }

        context 'when storage is enabled' do
          before do
            project.project_setting.update!(ai_audit_events_storage_enabled: true)
          end

          it { is_expected.to be(true) }
        end

        context 'when storage is explicitly disabled' do
          before do
            project.project_setting.update!(ai_audit_events_storage_enabled: false)
          end

          it { is_expected.to be(false) }
        end
      end

      context 'with a namespace' do
        let(:resource) { group }

        it { is_expected.to be(false) }

        context 'when storage is enabled' do
          before do
            group.namespace_settings.update!(ai_audit_events_storage_enabled: true)
          end

          it { is_expected.to be(true) }
        end
      end

      context 'without a project or namespace' do
        let(:resource) { nil }

        it { is_expected.to be(false) }
      end
    end

    context 'when the ai_governance_session_gate feature flag is enabled' do
      context 'with a project' do
        let(:resource) { project }

        where(:source, :setting) do
          [
            [:gitlab_duo, :ai_governance_dap_dashboard_enabled],
            [:claude_code_glab, :ai_governance_external_agents_dashboard_enabled],
            [:claude_code_compliance_api, :ai_governance_external_agents_dashboard_enabled],
            [:mcp, :ai_governance_mcp_auditing_enabled]
          ]
        end

        with_them do
          before do
            settings = ::Ai::Governance::SubSettings::SETTINGS.index_with(false).merge(setting => true)
            project.project_setting.update!(settings.merge(ai_governance_enabled: true))
          end

          it { is_expected.to be(true) }

          context 'when only the other source settings are enabled' do
            before do
              settings = ::Ai::Governance::SubSettings::SETTINGS.index_with(true).merge(setting => false)
              project.project_setting.update!(settings)
            end

            it { is_expected.to be(false) }
          end
        end

        context 'with a source that has no setting' do
          let(:source) { nil }

          before do
            project.project_setting.update!(
              ::Ai::Governance::SubSettings::SETTINGS.index_with(true).merge(ai_governance_enabled: true)
            )
          end

          it { is_expected.to be(false) }
        end

        context 'when AI Governance is disabled' do
          before do
            project.project_setting.update!(ai_audit_events_storage_enabled: true)
            project.project_setting.update!(ai_governance_enabled: false, ai_governance_dap_dashboard_enabled: true)
          end

          it { is_expected.to be(false) }
        end
      end

      context 'with a namespace' do
        let(:resource) { group }

        before do
          group.namespace_settings.update!(
            ai_governance_enabled: true,
            ai_governance_dap_dashboard_enabled: true
          )
        end

        it { is_expected.to be(true) }
      end

      context 'with a personal namespace on GitLab.com' do
        let_it_be_with_reload(:personal_project) do
          create(:project, namespace: create(:user, :with_namespace).namespace)
        end

        let(:resource) { personal_project }

        before do
          stub_saas_features(gitlab_com_subscriptions: true)
          personal_project.project_setting.update!(
            ai_governance_enabled: true,
            ai_governance_dap_dashboard_enabled: true
          )
        end

        it { is_expected.to be(false) }
      end

      context 'without a project or namespace' do
        let(:resource) { nil }

        it { is_expected.to be(false) }
      end
    end
  end

  describe '.captured?' do
    using RSpec::Parameterized::TableSyntax

    subject { described_class.captured?(resource, source: source) }

    let_it_be_with_reload(:project) { create(:project) }

    let(:resource) { project }

    where(:source, :ai_governance, :external_agents, :expected) do
      :gitlab_duo                 | true  | false | true
      :mcp                        | true  | false | true
      :claude_code_glab           | true  | true  | true
      :claude_code_glab           | true  | false | false
      :claude_code_compliance_api | true  | true  | true
      :claude_code_compliance_api | true  | false | false
      :gitlab_duo                 | false | true  | false
      :mcp                        | false | true  | false
      :claude_code_glab           | false | true  | false
      nil                         | true  | true  | false
    end

    with_them do
      before do
        project.project_setting.update!(
          ::Ai::Governance::SubSettings::SETTINGS.index_with(false).merge(
            ai_governance_enabled: ai_governance,
            ai_governance_external_agents_dashboard_enabled: external_agents
          )
        )
      end

      it { is_expected.to be(expected) }

      context 'when the ai_governance_session_gate feature flag is disabled' do
        before do
          stub_feature_flags(ai_governance_session_gate: false)
        end

        it { is_expected.to be(expected) }
      end
    end

    context 'with a personal namespace on GitLab.com' do
      let_it_be_with_reload(:personal_project) do
        create(:project, namespace: create(:user, :with_namespace).namespace)
      end

      let(:resource) { personal_project }
      let(:source) { :gitlab_duo }

      before do
        stub_saas_features(gitlab_com_subscriptions: true)
        personal_project.project_setting.update!(ai_governance_enabled: true)
      end

      it { is_expected.to be(false) }
    end

    context 'without a project or namespace' do
      let(:resource) { nil }
      let(:source) { :gitlab_duo }

      it { is_expected.to be(false) }
    end
  end

  describe '.streaming_enabled?' do
    using RSpec::Parameterized::TableSyntax

    subject { described_class.streaming_enabled?(resource, source: source) }

    let_it_be_with_reload(:project) { create(:project) }

    let(:resource) { project }
    let(:source) { :gitlab_duo }

    context 'when streaming is disabled for the organization' do
      before do
        project.project_setting.update!(
          ::Ai::Governance::SubSettings::SETTINGS.index_with(true).merge(ai_governance_enabled: true)
        )
      end

      it { is_expected.to be(false) }

      context 'when the ai_governance_session_gate feature flag is disabled' do
        before do
          stub_feature_flags(ai_governance_session_gate: false)
        end

        it { is_expected.to be(false) }
      end
    end

    context 'when streaming is enabled for the organization' do
      before do
        ::Ai::Setting.for_organization(resource.organization).update!(ai_audit_events_streaming_enabled: true)
      end

      context 'with each source' do
        where(:source, :ai_governance, :external_agents, :expected) do
          :gitlab_duo                 | true  | false | true
          :mcp                        | true  | false | true
          :claude_code_glab           | true  | true  | true
          :claude_code_glab           | true  | false | false
          :claude_code_compliance_api | true  | true  | true
          :claude_code_compliance_api | true  | false | false
          :gitlab_duo                 | false | true  | false
          :mcp                        | false | true  | false
          :claude_code_glab           | false | true  | false
          :claude_code_compliance_api | false | true  | false
        end

        with_them do
          before do
            project.project_setting.update!(
              ::Ai::Governance::SubSettings::SETTINGS.index_with(false).merge(
                ai_governance_enabled: ai_governance,
                ai_governance_external_agents_dashboard_enabled: external_agents
              )
            )
          end

          it { is_expected.to be(expected) }
        end
      end

      context 'with a namespace' do
        let_it_be_with_reload(:group) { create(:group) }

        let(:resource) { group }

        before do
          group.namespace_settings.update!(ai_governance_enabled: true)
        end

        it { is_expected.to be(true) }
      end

      context 'with a personal namespace on GitLab.com' do
        let_it_be_with_reload(:personal_project) do
          create(:project, namespace: create(:user, :with_namespace).namespace)
        end

        let(:resource) { personal_project }

        before do
          stub_saas_features(gitlab_com_subscriptions: true)
          personal_project.project_setting.update!(ai_governance_enabled: true)
        end

        it { is_expected.to be(false) }
      end

      context 'when the ai_governance_session_gate feature flag is disabled' do
        before do
          stub_feature_flags(ai_governance_session_gate: false)
          project.project_setting.update!(
            ::Ai::Governance::SubSettings::SETTINGS.index_with(false).merge(ai_governance_enabled: false)
          )
        end

        where(:source) { [:gitlab_duo, :claude_code_glab, :claude_code_compliance_api, :mcp] }

        with_them do
          it { is_expected.to be(true) }
        end
      end
    end

    context 'without a project or namespace' do
      let(:resource) { nil }

      it { is_expected.to be(false) }
    end
  end

  describe '.stored_or_streamed?' do
    using RSpec::Parameterized::TableSyntax

    subject { described_class.stored_or_streamed?(project, source: source) }

    let_it_be_with_reload(:project) { create(:project) }

    where(:source, :ai_governance, :sub_setting, :streaming, :expected) do
      :gitlab_duo       | true  | true  | false | true
      :gitlab_duo       | true  | false | true  | true
      :gitlab_duo       | true  | false | false | false
      :mcp              | true  | false | true  | true
      :mcp              | true  | true  | false | true
      :claude_code_glab | true  | true  | false | true
      :claude_code_glab | true  | false | true  | false
      :gitlab_duo       | false | true  | true  | false
      :mcp              | false | true  | true  | false
    end

    with_them do
      before do
        setting = ::Ai::Governance::SubSettings.setting_for(source)
        project.project_setting.update!(
          ::Ai::Governance::SubSettings::SETTINGS.index_with(false).merge(
            ai_governance_enabled: ai_governance, setting => sub_setting
          )
        )
        ::Ai::Setting.for_organization(project.organization).update!(ai_audit_events_streaming_enabled: streaming)
      end

      it { is_expected.to be(expected) }
    end

    context 'when the ai_governance_session_gate feature flag is disabled' do
      let(:source) { :gitlab_duo }

      before do
        stub_feature_flags(ai_governance_session_gate: false)
        project.project_setting.update!(ai_governance_enabled: false, ai_audit_events_storage_enabled: storage)
        ::Ai::Setting.for_organization(project.organization).update!(ai_audit_events_streaming_enabled: streaming)
      end

      where(:storage, :streaming, :expected) do
        true  | false | true
        false | true  | true
        false | false | false
      end

      with_them do
        it { is_expected.to be(expected) }
      end
    end
  end

  describe '.event_source' do
    it 'returns gitlab_duo for an event without a governance session, without loading a session source' do
      expect { |block| described_class.event_source(governance_session_id: nil, &block) }.not_to yield_control
    end

    it 'returns gitlab_duo for an event without a governance session' do
      expect(described_class.event_source(governance_session_id: nil) { :mcp }).to eq(:gitlab_duo)
    end

    it "returns the governance session's source" do
      session_id = non_existing_record_id

      source = described_class.event_source(governance_session_id: session_id) { |id| "source_#{id}" }

      expect(source).to eq("source_#{session_id}")
    end
  end
end

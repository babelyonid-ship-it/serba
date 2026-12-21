# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::Configuration::SetGroupSecretPushProtectionService, feature_category: :security_testing_configuration do
  describe '#execute' do
    let_it_be(:user) { create(:user) }

    let_it_be_with_reload(:top_level_group) { create(:group) }
    let_it_be_with_reload(:mid_level_group) { create(:group, parent: top_level_group) }
    let_it_be_with_reload(:bottom_level_group) { create(:group, parent: mid_level_group) }

    let_it_be_with_reload(:top_level_group_project) { create(:project, namespace: top_level_group) }
    let_it_be_with_reload(:mid_level_group_project) { create(:project, namespace: mid_level_group) }
    let_it_be_with_reload(:bottom_level_group_project) { create(:project, namespace: bottom_level_group) }
    let_it_be_with_reload(:excluded_project) { create(:project, namespace: mid_level_group) }

    let(:projects_to_change) { [top_level_group_project, mid_level_group_project, bottom_level_group_project] }

    def execute_service(subject:, enable: true, excluded_projects_ids: [])
      described_class
        .new(subject: subject, enable: enable, current_user: user, excluded_projects_ids: excluded_projects_ids)
        .execute
    end

    describe 'settings change gate' do
      include Govern::SettingsGateHelpers
      include ::Govern::PolicyPlatformHelpers

      let(:organization) { top_level_group.organization }

      # Owned by the opted-in group, as the group-level experiment authors
      # policies; the batch policy set drops a policy whose container has not
      # opted in.
      let(:policy_owner) { top_level_group }
      let(:lifecycle_state) { Govern::PolicyPlatform::Vocabulary::LIFECYCLE_STATE_ACTIVE }

      # Lazy, so the fake client is stubbed before the policy is written through it.
      let(:policy) do
        policy_platform_client(organization).create_policy(
          { display_name: 'SPP baseline', owner_namespace_id: policy_owner.id,
            trigger_key: Govern::PolicyEngine::SettingsChangeGate::TRIGGER, mode: 'enforce',
            lifecycle_state: lifecycle_state,
            rules: [{ 'type' => 'setting_validation',
                      'value' => { 'setting' => 'secret_push_protection_enabled', 'value' => false } }] })
      end

      let(:locked_project) { mid_level_group_project }
      let(:faulted_project) { bottom_level_group_project }

      before do
        stub_policy_platform
        stub_application_setting(policy_store_experiment_enabled: true)
        stub_licensed_features(secret_push_protection: true, security_orchestration_policies: true)
        stub_feature_flags(security_policies_v2: true)
        top_level_group.namespace_settings.update!(policy_store_experiment_enabled: true)

        stub_settings_gate_projects(policy: policy, setting: 'secret_push_protection_enabled',
          refused: [locked_project], faulted: [faulted_project])
      end

      it 'keeps the value on refused and faulted projects and updates the rest' do
        expect { execute_service(subject: top_level_group) }.not_to raise_error

        expect(locked_project.reload.security_setting.secret_push_protection_enabled).to be(false)
        expect(faulted_project.reload.security_setting.secret_push_protection_enabled).to be(false)
        expect(top_level_group_project.reload.security_setting.secret_push_protection_enabled).to be(true)
        expect(excluded_project.reload.security_setting.secret_push_protection_enabled).to be(true)
      end

      it 'schedules the analyzer statuses update worker only for updated projects' do
        expect(Security::AnalyzersStatus::ScheduleSettingChangedUpdateWorker)
          .to receive(:perform_async) do |project_ids, detection_type|
          expect(project_ids).to match_array([top_level_group_project.id, excluded_project.id])
          expect(detection_type).to eq('secret_detection')
        end

        execute_service(subject: top_level_group)
      end

      it 'names the refused and non-evaluated projects in the audit event' do
        expect { execute_service(subject: top_level_group) }
          .to change { AuditEventReader.count }.by(1)

        expect(AuditEventReader.last.details[:custom_message]).to eq(
          "Secret push protection has been enabled for group #{top_level_group.name} and all of its inherited \
groups/projects. Settings policies kept the previous value on #{locked_project.full_path}. \
Settings policies could not be evaluated for #{faulted_project.full_path}, which kept their previous value.")
      end

      it 'does not issue more queries when more projects change' do
        control = ActiveRecord::QueryRecorder.new do
          execute_service(subject: top_level_group)
        end

        added_projects = create_list(:project, 3, namespace: bottom_level_group)
        (projects_to_change + [excluded_project] + added_projects).each do |project|
          (project.security_setting || project.create_security_setting)
            .update!(secret_push_protection_enabled: false)
        end

        expect { execute_service(subject: top_level_group) }
          .not_to exceed_query_limit(control)
      end

      context 'when the gate raises for one project' do
        before do
          raising_gate = instance_double(Govern::PolicyEngine::SettingsChangeGate)
          allow(raising_gate).to receive(:execute).and_raise(StandardError, 'recording failed')

          allow(Govern::PolicyEngine::SettingsChangeGate).to receive(:for_project)
            .and_wrap_original do |original, project:, **kwargs|
              project == faulted_project ? raising_gate : original.call(project: project, **kwargs)
            end
        end

        it 'keeps that project value, tracks the error, and finishes the run', :aggregate_failures do
          expect(Gitlab::ErrorTracking).to receive(:track_exception)
            .with(kind_of(StandardError), subject_id: faulted_project.id)

          expect { execute_service(subject: top_level_group) }.not_to raise_error

          expect(faulted_project.reload.security_setting.secret_push_protection_enabled).to be(false)
          expect(top_level_group_project.reload.security_setting.secret_push_protection_enabled).to be(true)
          expect(AuditEventReader.last.details[:custom_message])
            .to include("Settings policies could not be evaluated for #{faulted_project.full_path}")
        end
      end

      it 'reads policy-platform twice: one existence probe and one batch read' do
        client = stub_policy_platform_client_for(organization)
        allow(client).to receive(:list_policies).and_call_original

        execute_service(subject: top_level_group)

        expect(client).to have_received(:list_policies).twice
      end

      it 'probes for active policies among the ancestors and subgroups of the group only' do
        client = stub_policy_platform_client_for(organization)
        allow(client).to receive(:list_policies).and_call_original

        execute_service(subject: mid_level_group)

        expect(client).to have_received(:list_policies).with(hash_including(
          owner_namespace_ids: match_array([top_level_group.id, mid_level_group.id, bottom_level_group.id]),
          page_size: 1
        ))
      end

      it 'counts a hierarchy too large to probe as having policies, so the gate still guards it',
        :aggregate_failures do
        stub_const('Govern::PolicyPlatform::Limits::MAX_OWNER_NAMESPACE_IDS', 1)
        stub_const('Govern::PolicyPlatform::Pager::MAX_OWNER_SLICES', 1)
        client = stub_policy_platform_client_for(organization)
        allow(client).to receive(:list_policies).and_call_original

        execute_service(subject: top_level_group)

        expect(client).not_to have_received(:list_policies).with(hash_including(page_size: 1))
        expect(locked_project.reload.security_setting.secret_push_protection_enabled).to be(false)
      end

      it 'counts a failed probe as having policies, so the gate still guards the projects' do
        client = stub_policy_platform_client_for(organization)
        allow(client).to receive(:list_policies).and_raise(Govern::PolicyPlatform::Error, 'unreachable')

        expect(Gitlab::ErrorTracking).to receive(:track_exception)
          .with(an_instance_of(Govern::PolicyPlatform::Error), subject_id: top_level_group.id)

        execute_service(subject: top_level_group)

        expect(locked_project.reload.security_setting.secret_push_protection_enabled).to be(false)
      end

      it 'counts a failed token mint as having policies, so the gate still guards the projects' do
        client = stub_policy_platform_client_for(organization)
        allow(client).to receive(:list_policies).and_raise(Govern::PolicyPlatform::Token::NotAMemberError)

        expect(Gitlab::ErrorTracking).to receive(:track_exception)
          .with(an_instance_of(Govern::PolicyPlatform::Token::NotAMemberError), subject_id: top_level_group.id)
        expect(Govern::PolicyEngine::BatchPolicySet).to receive(:new).and_call_original

        execute_service(subject: top_level_group)
      end

      context 'when only a later owner slice has an active policy' do
        let(:policy_owner) { mid_level_group }

        it 'stops the probe at that slice and lets the gate guard the projects' do
          stub_const('Govern::PolicyPlatform::Limits::MAX_OWNER_NAMESPACE_IDS', 1)
          client = stub_policy_platform_client_for(organization)
          allow(client).to receive(:list_policies).and_call_original

          expect(Govern::PolicyEngine::BatchPolicySet).to receive(:new).and_call_original

          execute_service(subject: mid_level_group)

          expect(client).to have_received(:list_policies).with(hash_including(page_size: 1)).twice
        end
      end

      context 'when the active policies govern an unrelated subtree' do
        let_it_be(:unrelated_group) { create(:group, organization: top_level_group.organization) }

        let(:policy_owner) { unrelated_group }

        it 'does not consult the engine and updates every project' do
          expect(Govern::PolicyEngine::BatchPolicySet).not_to receive(:new)
          expect(Govern::PolicyEngine::EvaluateService).not_to receive(:new)

          execute_service(subject: top_level_group)

          expect(locked_project.reload.security_setting.secret_push_protection_enabled).to be(true)
        end
      end

      context 'when a refused project has no security_setting row' do
        before do
          locked_project.security_setting.destroy!
          locked_project.reload
        end

        it 'does not create the row and names the project as withheld' do
          execute_service(subject: top_level_group)

          expect(locked_project.reload.security_setting).to be_nil
          expect(top_level_group_project.reload.security_setting.secret_push_protection_enabled).to be(true)
          expect(AuditEventReader.last.details[:custom_message])
            .to include("Settings policies kept the previous value on #{locked_project.full_path}")
        end

        it 'creates the row without consulting the engine when disabling' do
          expect(Govern::PolicyEngine::EvaluateService).not_to receive(:new)

          execute_service(subject: top_level_group, enable: false)

          expect(locked_project.reload.security_setting.secret_push_protection_enabled).to be(false)
        end
      end

      context 'when every project is refused' do
        let_it_be(:all_projects) do
          [top_level_group_project, mid_level_group_project, bottom_level_group_project, excluded_project]
        end

        before do
          stub_settings_gate_projects(policy: policy, setting: 'secret_push_protection_enabled',
            refused: all_projects)
        end

        it 'changes no project and still writes the audit event' do
          expect { execute_service(subject: top_level_group) }
            .to change { AuditEventReader.count }.by(1)

          all_projects.each do |project|
            expect(project.reload.security_setting.secret_push_protection_enabled).to be(false)
          end

          expect(AuditEventReader.last.details[:custom_message]).to eq(
            "Secret push protection has not been changed for group #{top_level_group.name}. \
Settings policies kept the previous value on #{all_projects.map(&:full_path).sort.join(', ')}.")
        end

        it 'does not schedule the analyzer statuses update worker' do
          expect(Security::AnalyzersStatus::ScheduleSettingChangedUpdateWorker).not_to receive(:perform_async)

          execute_service(subject: top_level_group)
        end

        it 'caps the number of projects the audit message names' do
          stub_const("#{described_class}::AUDIT_PROJECTS_LIMIT", 2)

          execute_service(subject: top_level_group)

          expect(AuditEventReader.last.details[:custom_message])
            .to match(/Settings policies kept the previous value on [^,]+, [^,]+ and 2 more projects\./)
        end

        it 'does not name excluded projects as an exception when nothing was updated' do
          expect { execute_service(subject: top_level_group, excluded_projects_ids: [excluded_project.id]) }
            .to change { AuditEventReader.count }.by(1)

          refused_paths = (all_projects - [excluded_project]).map(&:full_path).sort.join(', ')
          expect(AuditEventReader.last.details[:custom_message]).to eq(
            "Secret push protection has not been changed for group #{top_level_group.name}. \
Settings policies kept the previous value on #{refused_paths}.")
        end
      end

      context 'when the organization has no active settings policy' do
        let(:lifecycle_state) { Govern::PolicyPlatform::Vocabulary::LIFECYCLE_STATE_DISABLED }

        it 'does not consult the engine and updates every project' do
          expect(Govern::PolicyEngine::BatchPolicySet).not_to receive(:new)
          expect(Govern::PolicyEngine::EvaluateService).not_to receive(:new)

          execute_service(subject: top_level_group)

          expect(locked_project.reload.security_setting.secret_push_protection_enabled).to be(true)
        end
      end

      context 'when the policy store experiment is inactive' do
        before do
          stub_application_setting(policy_store_experiment_enabled: false)
        end

        it 'does not consult the engine and updates every project' do
          expect(Govern::PolicyEngine::BatchPolicySet).not_to receive(:new)
          expect(Govern::PolicyEngine::EvaluateService).not_to receive(:new)

          execute_service(subject: top_level_group)

          expect(locked_project.reload.security_setting.secret_push_protection_enabled).to be(true)
        end
      end
    end
  end
end

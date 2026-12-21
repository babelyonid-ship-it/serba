# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::FlowTriggers::DestroyService, feature_category: :dap_triggers do
  include_context 'with scheduled triggers available'

  let_it_be(:project) { create(:project, :in_group) }
  let_it_be(:maintainer) { create(:user, maintainer_of: project) }
  let_it_be(:subscription_purchase) { create(:gitlab_subscription_add_on_purchase, :duo_core, :self_managed) }
  let_it_be(:service_account) do
    create(:service_account, developer_of: project, provisioned_by_group: project.group)
  end

  let_it_be(:trigger) do
    create(:ai_flow_trigger, project: project, user: service_account)
  end

  let(:current_user) { maintainer }
  let(:service) { described_class.new(trigger: trigger, current_user: current_user) }

  before do
    allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
    stub_ee_application_setting(duo_features_enabled: true)
    ::Ai::Setting.for_organization(project.organization).update!(duo_core_features_enabled: true)
  end

  describe '#execute' do
    it 'destroys the flow trigger' do
      expect { service.execute }.to change { Ai::FlowTrigger.count }.by(-1)
    end

    it 'returns a success response' do
      expect(service.execute).to be_success
    end

    it 'deletes a trigger that uses a group service account and leaves that account active', :aggregate_failures do
      expect(service.execute).to be_success
      expect(service_account.reload).to be_active
    end

    it 'emits a flow_trigger_deleted audit event' do
      expect { service.execute }.to change { AuditEventReader.count }.by(1)

      audit_event = AuditEventReader.last

      expect(audit_event).to have_attributes(
        author: current_user,
        entity_type: 'Project',
        entity_id: project.id,
        target_details: "#{trigger.description} (ID: #{trigger.id})"
      )
      expect(audit_event.details).to include(
        event_name: 'flow_trigger_deleted',
        target_type: 'Ai::FlowTrigger'
      )
    end

    context 'when the current user is not allowed to delete the trigger' do
      let_it_be(:developer) { create(:user, developer_of: project) }
      let(:current_user) { developer }

      it 'refuses before deleting anything and records no audit event', :aggregate_failures do
        expect(trigger).not_to receive(:destroy)
        expect(::Gitlab::Audit::Auditor).not_to receive(:audit)

        response = service.execute

        expect(response).to be_error
        expect(response.message).to eq(s_('AICatalog|You have insufficient permissions'))
        expect(response.reason).to eq(:unauthorized)
        expect(Ai::FlowTrigger.exists?(trigger.id)).to be(true)
      end
    end

    context 'with a group trigger' do
      let_it_be(:trigger) { create(:ai_flow_trigger, :for_inheritance_consumer) }

      let(:current_user) { create(:user, maintainer_of: trigger.group) }

      it 'emits the flow_trigger_deleted audit event on the group' do
        expect(service.execute).to be_success

        expect(AuditEventReader.last).to have_attributes(
          entity_type: 'Group',
          entity_id: trigger.group_id
        )
      end
    end

    context 'when deleting the trigger returns false' do
      before do
        allow(trigger).to receive(:destroy).and_return(false)
      end

      it 'returns an error response' do
        expect(service.execute).to be_error
      end

      it 'returns the failure message' do
        expect(service.execute.message).to eq('Failed to delete the flow trigger')
      end

      it 'does not emit an audit event' do
        expect { service.execute }.not_to change { AuditEventReader.count }
      end
    end

    context 'with an autonomous trigger' do
      let_it_be_with_reload(:dedicated_account) do
        create(:service_account, planner_of: project, provisioned_by_project: project,
          composite_identity_enforced: false)
      end

      let!(:trigger) do
        create(:ai_flow_trigger, :for_catalog_consumer, project: project,
          event_types: [::Ai::FlowTrigger::EVENT_TYPES[:scheduled]],
          autonomous_service_account: dedicated_account)
      end

      it 'revokes the dedicated account project access' do
        service.execute

        expect(project.member(dedicated_account)).to be_nil
      end

      it 'blocks the dedicated account and keeps its record', :aggregate_failures do
        expect(service.execute).to be_success

        expect(dedicated_account.reload).to be_blocked
      end

      context 'when the request already cached that the dedicated account is in use', :request_store do
        before do
          Ai::FlowTrigger.dedicated_service_account?(dedicated_account)
        end

        it 'still blocks the dedicated account', :aggregate_failures do
          expect(Ai::FlowTrigger.dedicated_service_account?(dedicated_account)).to be(true)
          expect(service.execute).to be_success

          expect(dedicated_account.reload).to be_blocked
        end
      end

      it 'stops the dedicated account pipelines and imports, and keeps the user_blocked audit event',
        :aggregate_failures do
        stub_licensed_features(admin_audit_log: true)
        expect(Users::DropPipelinesForBlockedUserWorker).to receive(:perform_async).with(dedicated_account.id)
        expect(Users::CancelImportsForBlockedUserWorker).to receive(:perform_async).with(dedicated_account.id)

        expect { service.execute }
          .to change { AuditEvents::UserAuditEvent.where(user_id: dedicated_account.id).count }.by(1)
      end

      it 'records the user who deleted the trigger as the author of the block' do
        allow(::Gitlab::Audit::Auditor).to receive(:audit).and_call_original
        expect(::Gitlab::Audit::Auditor).to receive(:audit)
          .with(hash_including(name: 'user_blocked', author: maintainer)).and_call_original

        service.execute
      end

      it 'records the flow_trigger_deleted audit event after blocking the dedicated account' do
        allow(::Gitlab::Audit::Auditor).to receive(:audit).and_call_original
        expect(::Gitlab::Audit::Auditor).to receive(:audit)
          .with(hash_including(name: 'user_blocked')).ordered.and_call_original
        expect(::Gitlab::Audit::Auditor).to receive(:audit)
          .with(hash_including(name: 'flow_trigger_deleted', author: maintainer)).ordered.and_call_original

        service.execute
      end

      it 'leaves the dedicated account unable to use the API or Git, or to get a new token', :aggregate_failures do
        service.execute

        expect(Ability.allowed?(dedicated_account.reload, :access_api)).to be(false)
        expect(Ability.allowed?(dedicated_account, :access_git)).to be(false)
        expect(Ability.allowed?(maintainer, :create_personal_access_token, dedicated_account)).to be(false)
      end

      context 'with a security policy trigger' do
        let_it_be(:bl_item) do
          create(:ai_catalog_flow, :public,
            foundational_flow_reference: ::Ai::Catalog::FoundationalFlow::BL_SECURITY_FLOW_REFERENCE)
        end

        let!(:trigger) do
          create(:ai_flow_trigger, :autonomous, project: project,
            event_types: [::Ai::FlowTrigger::EVENT_TYPES[:security_policy]],
            autonomous_service_account: dedicated_account,
            ai_catalog_item_consumer: create(:ai_catalog_item_consumer, :child_item_consumer,
              project: project, item: bl_item))
        end

        it 'blocks the dedicated account', :aggregate_failures do
          expect(service.execute).to be_success

          expect(dedicated_account.reload).to be_blocked
        end
      end

      context 'when the dedicated account is deactivated' do
        before do
          dedicated_account.deactivate!
        end

        it 'deletes the trigger and blocks the deactivated dedicated account', :aggregate_failures do
          expect(service.execute).to be_success
          expect(dedicated_account.reload).to be_blocked
        end
      end

      context 'when another trigger still has the dedicated account' do
        before do
          create(:ai_flow_trigger, :autonomous, project: project, autonomous_service_account: dedicated_account,
            active: false)
        end

        it 'keeps the dedicated account active', :aggregate_failures do
          expect(service.execute).to be_success
          expect(dedicated_account.reload).to be_active
        end
      end

      context 'when the dedicated account enforces composite identity' do
        before do
          dedicated_account.update!(composite_identity_enforced: true)
        end

        it 'leaves the account active because it enforces composite identity', :aggregate_failures do
          expect(service.execute).to be_success
          expect(dedicated_account.reload).to be_active
        end
      end

      shared_examples 'changes nothing and asks to try again' do
        it 'keeps the trigger, leaves the dedicated account active and a project member, and returns the block error',
          :aggregate_failures do
          response = service.execute

          expect(response).to be_error
          expect(response.message).to eq(
            "The automation could not be updated or deleted because its service account could not be " \
              'blocked. Try again or contact your administrator.'
          )
          expect(response.reason).to eq(:service_account_block_failed)
          expect(Ai::FlowTrigger.exists?(trigger.id)).to be(true)
          expect(dedicated_account.reload).to be_active
          expect(project.member(dedicated_account)).to be_present
        end

        it 'records no audit event' do
          expect(::Gitlab::Audit::Auditor).not_to receive(:audit)

          service.execute
        end
      end

      context 'when a caller that already authorized the delete passes skip_authorization' do
        let(:current_user) { create(:user, developer_of: project) }
        let(:service) { described_class.new(trigger: trigger, current_user: current_user, skip_authorization: true) }

        it 'deletes the trigger and still blocks the dedicated account', :aggregate_failures do
          expect(service.execute).to be_success
          expect(Ai::FlowTrigger.exists?(trigger.id)).to be(false)
          expect(dedicated_account.reload).to be_blocked
        end
      end

      context 'when the current user is not allowed to delete the trigger' do
        let(:current_user) { create(:user, developer_of: project) }

        it 'keeps the trigger, leaves the dedicated account active, and returns an unauthorized error',
          :aggregate_failures do
          response = service.execute

          expect(response).to be_error
          expect(response.reason).to eq(:unauthorized)
          expect(Ai::FlowTrigger.exists?(trigger.id)).to be(true)
          expect(dedicated_account.reload).to be_active
        end
      end

      context 'when blocking returns an error' do
        before do
          allow_next_instance_of(Users::BlockService) do |instance|
            allow(instance).to receive(:execute).and_return(status: :error, message: 'block failed')
          end
        end

        it_behaves_like 'changes nothing and asks to try again'
      end

      context 'when blocking hits a database error before the consumer loads' do
        before do
          trigger.association(:ai_catalog_item_consumer).reset
          allow_next_instance_of(Users::BlockService) do |instance|
            allow(instance).to receive(:execute) { ApplicationRecord.connection.execute('SELECT 1/0') }
          end
        end

        it 'returns the block error to show the person, not an internal error', :aggregate_failures do
          response = service.execute

          expect(response).to be_error
          expect(response.reason).to eq(:service_account_block_failed)
        end
      end

      context 'when blocking raises an error' do
        before do
          allow_next_instance_of(Users::BlockService) do |instance|
            allow(instance).to receive(:execute).and_raise(StandardError, 'block failed')
          end
        end

        it_behaves_like 'changes nothing and asks to try again'
      end

      context 'when blocking reports an error after the account was blocked' do
        before do
          allow_next_instance_of(Users::BlockService) do |instance|
            allow(instance).to receive(:execute).and_wrap_original do |original, *args|
              original.call(*args)
              { status: :error, message: 'block failed late' }
            end
          end
        end

        it 'undoes the block together with the delete', :aggregate_failures do
          stub_licensed_features(admin_audit_log: true)
          expect(Users::DropPipelinesForBlockedUserWorker).not_to receive(:perform_async)
          expect(Users::CancelImportsForBlockedUserWorker).not_to receive(:perform_async)

          expect(service.execute).to be_error
          expect(Ai::FlowTrigger.exists?(trigger.id)).to be(true)
          expect(dedicated_account.reload).to be_active
          expect(project.member(dedicated_account)).to be_present
          expect(dedicated_account.custom_attributes.by_key(UserCustomAttribute::BLOCKED_BY)).to be_empty
          expect(AuditEvents::UserAuditEvent.where(user_id: dedicated_account.id)).to be_empty
        end
      end

      context 'when deleting the trigger raises an error after the row is deleted' do
        let(:error) { ActiveRecord::StatementInvalid.new('delete failed') }

        before do
          allow(trigger).to receive(:destroy).and_wrap_original do |original|
            original.call
            raise error
          end
        end

        it 'raises the error and undoes the delete, leaving the dedicated account active', :aggregate_failures do
          expect { service.execute }.to raise_error(error)

          expect(Ai::FlowTrigger.exists?(trigger.id)).to be(true)
          expect(dedicated_account.reload).to be_active
          expect(project.member(dedicated_account)).to be_present
        end
      end

      context 'when removing the project membership raises an error' do
        let(:error) { StandardError.new('member removal failed') }

        before do
          allow_next_instance_of(::Ai::ServiceAccountMemberRemoveService) do |instance|
            allow(instance).to receive(:execute).and_raise(error)
          end
        end

        it 'keeps the delete and the block, tracks the error and records the flow_trigger_deleted audit event',
          :aggregate_failures do
          expect(::Gitlab::ErrorTracking).to receive(:track_exception)
            .with(error, hash_including(project_id: project.id, service_account_id: dedicated_account.id))
          allow(::Gitlab::Audit::Auditor).to receive(:audit).and_call_original
          expect(::Gitlab::Audit::Auditor).to receive(:audit)
            .with(hash_including(name: 'flow_trigger_deleted')).and_call_original

          expect(service.execute).to be_success
          expect(Ai::FlowTrigger.exists?(trigger.id)).to be(false)
          expect(dedicated_account.reload).to be_blocked
          expect(project.member(dedicated_account)).to be_present
        end
      end

      context 'when checking for another automation in the project, before removing the membership, raises an error' do
        let(:error) { StandardError.new('revoke failed') }

        before do
          allow(Ai::FlowTrigger).to receive(:for_autonomous_service_account).and_raise(error)
        end

        it 'raises the error, and keeps the delete and the block', :aggregate_failures do
          expect { service.execute }.to raise_error(error)

          expect(Ai::FlowTrigger.exists?(trigger.id)).to be(false)
          expect(dedicated_account.reload).to be_blocked
        end
      end

      context 'when deleting the trigger returns false' do
        before do
          allow(trigger).to receive(:destroy).and_return(false)
        end

        it 'keeps the dedicated account a project member and records no audit event', :aggregate_failures do
          expect(::Gitlab::Audit::Auditor).not_to receive(:audit)

          expect(service.execute).to be_error
          expect(project.member(dedicated_account)).to be_present
        end

        it 'keeps the dedicated account active and returns the delete error', :aggregate_failures do
          expect(service.execute.message).to eq('Failed to delete the flow trigger')
          expect(dedicated_account.reload).to be_active
        end
      end
    end
  end
end

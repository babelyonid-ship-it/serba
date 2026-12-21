# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::FlowTriggers::BlockDedicatedServiceAccountService, feature_category: :dap_triggers do
  include_context 'with scheduled triggers available'

  let_it_be(:project) { create(:project, :in_group) }
  let_it_be(:current_user) { create(:user, maintainer_of: project) }
  let_it_be(:subscription_purchase) { create(:gitlab_subscription_add_on_purchase, :duo_core, :self_managed) }
  let_it_be_with_reload(:dedicated_account) do
    create(:service_account, provisioned_by_project: project, composite_identity_enforced: false)
  end

  let!(:trigger) do
    create(:ai_flow_trigger, :autonomous, project: project, autonomous_service_account: dedicated_account)
  end

  let(:service) { described_class.new(trigger, current_user: current_user) }

  def raised_response
    service.execute!
    raise 'execute! did not raise BlockFailedError'
  rescue described_class::BlockFailedError => e
    e.response
  end

  before do
    allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
    stub_ee_application_setting(duo_features_enabled: true)
    ::Ai::Setting.for_organization(project.organization).update!(duo_core_features_enabled: true)
  end

  describe '#execute!' do
    context 'when the automation is deleted' do
      before do
        trigger.destroy!
      end

      it 'blocks its dedicated account and keeps its record', :aggregate_failures do
        expect(service.execute!).to be_success
        expect(dedicated_account.reload).to be_blocked
      end

      it 'records a user_blocked audit event by the current user' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit)
          .with(hash_including(name: 'user_blocked', author: current_user))

        service.execute!
      end

      context 'with a personal access token for the dedicated account' do
        let(:request) do
          instance_double(ActionDispatch::Request, ip: 'ip', remote_ip: 'ip', path: '/jwt/auth',
            request_method: 'GET', filtered_path: '/jwt/auth', user_agent: '')
        end

        let(:personal_access_token) do
          create(:personal_access_token, user: dedicated_account, scopes: %w[read_registry])
        end

        before do
          stub_container_registry_config(enabled: true)
        end

        def git_client_actor
          Gitlab::Auth.find_for_git_client(dedicated_account.username, personal_access_token.token, project: nil,
            request: request).actor
        end

        it 'refuses the token once the account is blocked', :aggregate_failures do
          expect(git_client_actor).to eq(dedicated_account)

          service.execute!

          expect(git_client_actor).to be_nil
        end
      end
    end

    context 'when the automation is deleted and its dedicated account is deactivated' do
      before do
        dedicated_account.deactivate!
        trigger.destroy!
      end

      it 'blocks the deactivated dedicated account' do
        service.execute!

        expect(dedicated_account.reload).to be_blocked
      end
    end

    context 'when the automation is deleted and its dedicated account is already blocked' do
      before do
        dedicated_account.block!
        trigger.destroy!
      end

      it 'does not record another user_blocked audit event', :aggregate_failures do
        expect(::Gitlab::Audit::Auditor).not_to receive(:audit)

        expect(service.execute!).to be_success
      end
    end

    context 'when the automation is deleted and its account enforces composite identity' do
      before do
        dedicated_account.update!(composite_identity_enforced: true)
        trigger.destroy!
      end

      it 'leaves the account active because it enforces composite identity' do
        service.execute!

        expect(dedicated_account.reload).to be_active
      end
    end

    context 'when the automation is deleted and another automation still uses its account, even a paused one' do
      before do
        create(:ai_flow_trigger, :autonomous, project: project, autonomous_service_account: dedicated_account,
          active: false)
        trigger.destroy!
      end

      it 'leaves the dedicated account active while the paused automation still uses it' do
        service.execute!

        expect(dedicated_account.reload).to be_active
      end
    end

    context 'when the automation is deleted and its account was created by another project' do
      let_it_be_with_reload(:dedicated_account) do
        create(:service_account, provisioned_by_project: create(:project), composite_identity_enforced: false)
      end

      before do
        trigger.destroy!
      end

      it "leaves the other project's account active", :aggregate_failures do
        expect(service.execute!).to be_success
        expect(dedicated_account.reload).to be_active
      end
    end

    context 'when the automation is deleted and its account was created by a group' do
      let_it_be_with_reload(:dedicated_account) do
        create(:service_account, provisioned_by_group: project.group, composite_identity_enforced: false)
      end

      before do
        trigger.destroy!
      end

      it "leaves the group's account active", :aggregate_failures do
        expect(service.execute!).to be_success
        expect(dedicated_account.reload).to be_active
      end
    end

    context 'when the automation is deleted and its account is a person' do
      let_it_be_with_reload(:dedicated_account) do
        create(:user, provisioned_by_project: project, composite_identity_enforced: false)
      end

      before do
        trigger.destroy!
      end

      it 'leaves the human user active', :aggregate_failures do
        expect(service.execute!).to be_success
        expect(dedicated_account.reload).to be_active
      end
    end

    context 'when the deleted automation has no dedicated account' do
      let!(:trigger) { create(:ai_flow_trigger, project: project) }

      before do
        trigger.destroy!
      end

      it 'blocks no account', :aggregate_failures do
        expect(::Users::BlockService).not_to receive(:new)

        expect(service.execute!).to be_success
        expect(trigger.user.reload).to be_active
      end
    end

    context 'when an edit removes the dedicated account from the automation' do
      before do
        trigger.update!(event_types: [::Ai::FlowTrigger::EVENT_TYPES[:mention]], autonomous_service_account: nil)
      end

      it 'blocks the dedicated account that the edit removed', :aggregate_failures do
        expect(service.execute!).to be_success
        expect(dedicated_account.reload).to be_blocked
      end
    end

    context 'when an edit gives the automation a different account' do
      before do
        trigger.update!(autonomous_service_account: create(:service_account, composite_identity_enforced: false))
      end

      it 'leaves the replaced account active' do
        service.execute!

        expect(dedicated_account.reload).to be_active
      end
    end

    context 'when an edit keeps the dedicated account' do
      before do
        trigger.update!(description: 'renamed')
      end

      it 'leaves the dedicated account active', :aggregate_failures do
        expect(service.execute!).to be_success
        expect(dedicated_account.reload).to be_active
      end
    end

    context 'when the automation is neither deleted nor edited' do
      it 'leaves the dedicated account active without looking for other automations', :aggregate_failures do
        expect(::Ai::FlowTrigger).not_to receive(:autonomous_service_account_in_use?)

        expect(service.execute!).to be_success
        expect(dedicated_account.reload).to be_active
      end

      context 'when no saved automation uses the account' do
        let!(:trigger) do
          build(:ai_flow_trigger, :autonomous, project: project, autonomous_service_account: dedicated_account)
        end

        it 'leaves the dedicated account active' do
          service.execute!

          expect(dedicated_account.reload).to be_active
        end
      end
    end

    context 'when the current user is not allowed to delete or edit the automation' do
      let_it_be(:current_user) { create(:user, developer_of: project) }

      shared_examples 'refuses and blocks no account' do
        it 'raises an unauthorized error and blocks no account', :aggregate_failures do
          expect(::Users::BlockService).not_to receive(:new)

          response = raised_response

          expect(response).to be_error
          expect(response.reason).to eq(:unauthorized)
          expect(dedicated_account.reload).to be_active
        end
      end

      context 'when the automation is deleted' do
        before do
          trigger.destroy!
        end

        it_behaves_like 'refuses and blocks no account'
      end

      context 'when an edit removes the dedicated account from the automation' do
        before do
          trigger.update!(event_types: [::Ai::FlowTrigger::EVENT_TYPES[:mention]], autonomous_service_account: nil)
        end

        it_behaves_like 'refuses and blocks no account'
      end
    end

    context 'when the automation is deleted by a user who may edit it but not delete it' do
      before do
        trigger.destroy!
        stub_ability(current_user, trigger, delete_ai_flow_trigger: false)
      end

      it 'raises an unauthorized error and leaves the dedicated account active', :aggregate_failures do
        expect(raised_response.reason).to eq(:unauthorized)
        expect(dedicated_account.reload).to be_active
      end
    end

    context 'when an edit by a user who may delete the automation but not edit it removes the dedicated account' do
      before do
        trigger.update!(event_types: [::Ai::FlowTrigger::EVENT_TYPES[:mention]], autonomous_service_account: nil)
        stub_ability(current_user, trigger, update_ai_flow_trigger: false)
      end

      it 'raises an unauthorized error and leaves the dedicated account active', :aggregate_failures do
        expect(raised_response.reason).to eq(:unauthorized)
        expect(dedicated_account.reload).to be_active
      end
    end

    context 'when the automation is deleted and the caller skips the permission check' do
      let_it_be(:developer) { create(:user, developer_of: project) }
      let(:service) { described_class.new(trigger, current_user: developer, skip_authorization: true) }

      before do
        trigger.destroy!
      end

      it 'blocks the dedicated account anyway', :aggregate_failures do
        expect(service.execute!).to be_success
        expect(dedicated_account.reload).to be_blocked
      end
    end

    context 'when the automation is deleted and blocking its account fails' do
      let(:logger) { Ai::Catalog::Logger.build }

      before do
        trigger.destroy!
        allow(Ai::Catalog::Logger).to receive(:build).and_return(logger)
        allow(logger).to receive(:warn)
        allow_next_instance_of(::Users::BlockService) do |instance|
          allow(instance).to receive(:execute).and_return(status: :error, message: 'block failed')
        end
      end

      it 'raises an error that carries the message to show the user', :aggregate_failures do
        expect { service.execute! }.to raise_error(described_class::BlockFailedError) do |error|
          expect(error.message).to eq(error.response.message)
          expect(error.response.message).to eq(
            "The automation could not be updated or deleted because its service account could not be " \
              'blocked. Try again or contact your administrator.'
          )
          expect(error.response.reason).to eq(:service_account_block_failed)
        end
      end

      it 'logs a warning that the dedicated account could not be blocked' do
        raised_response

        expect(logger).to have_received(:warn).with(
          message: 'Failed to block the dedicated service account',
          Labkit::Fields::GL_PROJECT_ID => project.id,
          flow_trigger_id: trigger.id,
          Labkit::Fields::ERROR_MESSAGE => 'block failed'
        )
      end
    end

    context 'when the automation is deleted and blocking its account hits a database error before the consumer loads' do
      let(:logger) { Ai::Catalog::Logger.build }

      before do
        trigger.destroy!
        trigger.association(:ai_catalog_item_consumer).reset
        allow(Ai::Catalog::Logger).to receive(:build).and_return(logger)
        allow_next_instance_of(::Users::BlockService) do |instance|
          allow(instance).to receive(:execute) { ApplicationRecord.connection.execute('SELECT 1/0') }
        end
      end

      it 'raises the block error and logs the warning, although the transaction is aborted', :aggregate_failures do
        expect(logger).to receive(:warn).with(
          message: 'Failed to block the dedicated service account',
          Labkit::Fields::GL_PROJECT_ID => project.id,
          flow_trigger_id: trigger.id,
          Labkit::Fields::ERROR_TYPE => 'ActiveRecord::StatementInvalid',
          Labkit::Fields::ERROR_MESSAGE => a_string_including('division by zero')
        ).and_call_original

        expect { service.execute! }.to raise_error(described_class::BlockFailedError) do |error|
          expect(error.response.reason).to eq(:service_account_block_failed)
        end
      end
    end

    context 'when the automation is deleted and blocking its account raises an error' do
      let(:error) { StandardError.new('block failed') }
      let(:logger) { Ai::Catalog::Logger.build }

      before do
        trigger.destroy!
        allow(Ai::Catalog::Logger).to receive(:build).and_return(logger)
        allow(logger).to receive(:warn)
        allow_next_instance_of(::Users::BlockService) do |instance|
          allow(instance).to receive(:execute).and_raise(error)
        end
      end

      it 'tracks the exception and raises an error that carries the message to show the user', :aggregate_failures do
        expect(::Gitlab::ErrorTracking).to receive(:track_exception).with(error, flow_trigger_id: trigger.id)

        response = raised_response

        expect(response).to be_error
        expect(response.reason).to eq(:service_account_block_failed)
      end

      it 'logs a warning that the dedicated account could not be blocked, with the exception message' do
        raised_response

        expect(logger).to have_received(:warn).with(
          message: 'Failed to block the dedicated service account',
          Labkit::Fields::GL_PROJECT_ID => project.id,
          flow_trigger_id: trigger.id,
          Labkit::Fields::ERROR_TYPE => 'StandardError',
          Labkit::Fields::ERROR_MESSAGE => 'block failed'
        )
      end
    end
  end
end

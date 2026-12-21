# frozen_string_literal: true

require 'spec_helper'

# Demonstrates that an autonomous (scheduled) trigger and an interactive trigger
# can coexist on the same catalog flow, because the autonomous one runs as its
# own service account instead of the consumer's shared account.
RSpec.describe 'Dedicated service account for autonomous flow triggers', feature_category: :dap_triggers do
  include_context 'with scheduled triggers available'

  def service_accounts_without_composite_identity
    User.where(user_type: 'service_account', composite_identity_enforced: false)
  end

  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:current_user) { create(:user, maintainer_of: project) }
  let_it_be(:subscription_purchase) { create(:gitlab_subscription_add_on_purchase, :duo_core, :self_managed) }

  let_it_be(:shared_service_account) do
    create(:service_account, provisioned_by_group: group, composite_identity_enforced: true, developer_of: project)
  end

  let_it_be(:parent_item_consumer) do
    create(:ai_catalog_item_consumer, :parent_item_consumer, group: group, service_account: shared_service_account)
  end

  let_it_be(:item_consumer) do
    create(:ai_catalog_item_consumer, :for_flow,
      project: project, item: parent_item_consumer.item, parent_item_consumer: parent_item_consumer)
  end

  let(:mention) { Ai::FlowTrigger::EVENT_TYPES[:mention] }
  let(:scheduled) { Ai::FlowTrigger::EVENT_TYPES[:scheduled] }

  let(:logger) { Ai::Catalog::Logger.build }

  before do
    allow(Ai::Catalog::Logger).to receive(:build).and_return(logger)
    stub_feature_flags(autonomous_service_account_execution: true)
    # The factory flow has no real config; master validates custom flow definitions.
    allow_next_instance_of(::Ai::Catalog::Items::ValidateConfigService) do |service|
      allow(service).to receive(:execute).and_return(ServiceResponse.success)
    end
    stub_ee_application_setting(duo_features_enabled: true)
    allow(Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
    ::Ai::Setting.for_organization(project.organization).update!(duo_core_features_enabled: true)
  end

  def create_trigger(event_types:, description:)
    Ai::FlowTriggers::CreateService
      .new(project: project, current_user: current_user)
      .execute(
        ai_catalog_item_consumer_id: item_consumer.id,
        event_types: event_types,
        description: description
      )
  end

  it 'lets an interactive and a scheduled trigger share one flow' do
    interactive = create_trigger(event_types: [mention], description: 'on mention')
    expect(interactive).to be_success

    scheduled_result = create_trigger(event_types: [scheduled], description: 'nightly')
    expect(scheduled_result).to be_success

    expect(interactive.payload.service_account).to eq(shared_service_account)
    expect(scheduled_result.payload.service_account).not_to eq(shared_service_account)
  end

  it 'keeps composite identity on the shared account and off the dedicated one' do
    create_trigger(event_types: [mention], description: 'on mention')
    scheduled_result = create_trigger(event_types: [scheduled], description: 'nightly')

    expect(shared_service_account.reload).to be_composite_identity_enforced
    expect(scheduled_result.payload.service_account).not_to be_composite_identity_enforced
  end

  it 'gives the dedicated account project access' do
    scheduled_result = create_trigger(event_types: [scheduled], description: 'nightly')

    expect(project.team.member?(scheduled_result.payload.service_account)).to be(true)
  end

  def update_trigger(trigger, params)
    Ai::FlowTriggers::UpdateService
      .new(project: project, current_user: current_user, trigger: trigger)
      .execute(params)
  end

  it 'reuses the dedicated account when the trigger is updated' do
    trigger = create_trigger(event_types: [scheduled], description: 'nightly').payload
    original = trigger.service_account

    result = update_trigger(trigger,
      ai_catalog_item_consumer_id: item_consumer.id, event_types: [scheduled], description: 'nightly renamed')

    expect(result).to be_success
    expect(trigger.reload.service_account).to eq(original)
  end

  describe 'keeping a reused account in step with the flow' do
    let(:trigger) { create_trigger(event_types: [scheduled], description: 'nightly').payload }

    def edit(trigger)
      update_trigger(trigger,
        ai_catalog_item_consumer_id: item_consumer.id, event_types: [scheduled], description: 'renamed')
    end

    it 'follows the flow account up when it is promoted' do
      account = trigger.service_account
      project.member(shared_service_account).update!(access_level: Gitlab::Access::MAINTAINER)

      expect(edit(trigger)).to be_success
      expect(project.member(account).access_level).to eq(Gitlab::Access::MAINTAINER)
    end

    it 'follows the flow account down when it is demoted' do
      account = trigger.service_account
      project.member(shared_service_account).update!(access_level: Gitlab::Access::REPORTER)

      expect(edit(trigger)).to be_success
      expect(project.member(account).access_level).to eq(Gitlab::Access::REPORTER)
    end

    it 'restores membership the dedicated account lost' do
      account = trigger.service_account
      project.member(account).destroy!

      expect(edit(trigger)).to be_success
      expect(project.member(account).access_level).to eq(Gitlab::Access::DEVELOPER)
    end

    it 'leaves the role alone when the flow account is no longer a member' do
      account = trigger.service_account
      project.member(shared_service_account).destroy!

      expect(edit(trigger)).to be_success
      expect(project.member(account).access_level).to eq(Gitlab::Access::DEVELOPER)
    end

    it 'does not follow the flow account to Owner' do
      account = trigger.service_account
      project.member(shared_service_account).update!(access_level: Gitlab::Access::OWNER)

      expect(edit(trigger)).to be_success
      expect(project.member(account).access_level).to eq(Gitlab::Access::DEVELOPER)
    end

    context 'when the role cannot be synced' do
      before do
        allow_next_instance_of(::Ai::FlowTriggers::SyncAutonomousServiceAccountRoleService) do |service|
          allow(service).to receive(:execute)
            .and_return(ServiceResponse.error(message: 'membership refused', reason: :validation_error))
        end
      end

      it 'keeps the edit' do
        result = edit(trigger)

        expect(result).to be_success
        expect(result.payload.description).to eq('renamed')
      end
    end

    context 'when the role sync raises' do
      before do
        allow_next_instance_of(::Ai::FlowTriggers::SyncAutonomousServiceAccountRoleService) do |service|
          allow(service).to receive(:execute).and_raise(ActiveRecord::RecordNotUnique, 'duplicate key')
        end
      end

      it 'keeps the edit and tracks the exception' do
        expect(Gitlab::ErrorTracking).to receive(:track_exception).with(
          instance_of(ActiveRecord::RecordNotUnique),
          hash_including(project_id: project.id)
        )

        result = edit(trigger)

        expect(result).to be_success
        expect(result.payload.reload.description).to eq('renamed')
      end
    end

    it 'reconciles only once the trigger change is committed' do
      depth_outside = ApplicationRecord.connection.open_transactions
      depth_during = nil

      allow_next_instance_of(::Ai::FlowTriggers::SyncAutonomousServiceAccountRoleService) do |service|
        allow(service).to receive(:execute) do
          depth_during = ApplicationRecord.connection.open_transactions
          ServiceResponse.success(payload: { changed: false })
        end
      end

      expect(edit(trigger)).to be_success
      expect(depth_during).to eq(depth_outside)
    end

    it 'leaves the role alone when the editor cannot assign it' do
      account = trigger.service_account
      project.member(shared_service_account).update!(access_level: Gitlab::Access::PLANNER)

      expect(edit(trigger)).to be_success
      expect(project.member(account).access_level).to eq(Gitlab::Access::DEVELOPER)
    end

    it 'leaves the role alone when the editor cannot assign the role the account holds' do
      account = trigger.service_account
      project.member(account).update!(access_level: Gitlab::Access::PLANNER)
      project.member(shared_service_account).update!(access_level: Gitlab::Access::REPORTER)

      expect(edit(trigger)).to be_success
      expect(project.member(account).access_level).to eq(Gitlab::Access::PLANNER)
    end

    it 're-levels to a role only an owner can assign when an owner edits' do
      owner = create(:user, owner_of: project)
      account = trigger.service_account
      project.member(shared_service_account).update!(access_level: Gitlab::Access::PLANNER)

      result = Ai::FlowTriggers::UpdateService
        .new(project: project, current_user: owner, trigger: trigger)
        .execute(
          ai_catalog_item_consumer_id: item_consumer.id, event_types: [scheduled], description: 'renamed by owner'
        )

      expect(result).to be_success
      expect(project.member(account).access_level).to eq(Gitlab::Access::PLANNER)
    end
  end

  it 'keeps the dedicated account when an update omits event_types' do
    trigger = create_trigger(event_types: [scheduled], description: 'nightly').payload
    original = trigger.service_account

    result = update_trigger(trigger, ai_catalog_item_consumer_id: item_consumer.id, description: 'renamed only')

    expect(result).to be_success
    expect(trigger.reload.service_account).to eq(original)
  end

  it 'does not leave a service account behind when the trigger fails validation' do
    result = nil

    expect do
      result = create_trigger(event_types: [scheduled], description: '')
    end.not_to change { service_accounts_without_composite_identity.count }

    # Proves provisioning ran and was rolled back, rather than the trigger
    # failing before an account was ever created.
    expect(result.reason).to eq(:validation_error)
  end

  it 'still rejects one trigger that mixes autonomous and interactive events' do
    result = create_trigger(event_types: [mention, scheduled], description: 'both')

    expect(result).to be_error
    expect(result.message).to include(format(
      s_('AICatalog|The following events cannot be in the same automation as other events: ' \
        '%{event_types}. Create a separate automation for them.'), event_types: 'scheduled'))
  end

  it 'matches the dedicated account to the role the flow account holds' do
    trigger = create_trigger(event_types: [scheduled], description: 'nightly').payload

    expect(project.member(shared_service_account).access_level).to eq(Gitlab::Access::DEVELOPER)
    expect(project.member(trigger.service_account).access_level).to eq(Gitlab::Access::DEVELOPER)
  end

  context 'when the flow account is not a member of the project' do
    let!(:existing_trigger) { create_trigger(event_types: [scheduled], description: 'existing').payload }

    before do
      project.member(shared_service_account).destroy!
    end

    it 'refuses to create the trigger' do
      result = create_trigger(event_types: [scheduled], description: 'nightly')

      expect(result).to be_error
      expect(result.message).to include("The flow's service account is not a member of this project")
      expect(result.reason).to eq(:validation_error)
    end

    it 'provisions no account for the refused trigger' do
      expect do
        create_trigger(event_types: [scheduled], description: 'nightly')
      end.not_to change { service_accounts_without_composite_identity.count }
    end

    it 'refuses an update that turns an interactive trigger autonomous' do
      trigger = create_trigger(event_types: [mention], description: 'interactive').payload

      result = update_trigger(trigger,
        ai_catalog_item_consumer_id: item_consumer.id, event_types: [scheduled])

      expect(result).to be_error
      expect(result.message).to include("The flow's service account is not a member of this project")
      expect(trigger.reload.autonomous_service_account_id).to be_nil
    end

    # A trigger that already owns an account does not need a role to match, so
    # editing it must not start failing because the flow account moved on.
    it 'still allows an update to a trigger that already has an account' do
      result = update_trigger(existing_trigger,
        ai_catalog_item_consumer_id: item_consumer.id, event_types: [scheduled], description: 'renamed')

      expect(result).to be_success
      expect(existing_trigger.reload.service_account).to eq(existing_trigger.autonomous_service_account)
    end
  end

  it 'revokes the project access of the dedicated account and blocks it when the trigger is deleted',
    :aggregate_failures do
    trigger = create_trigger(event_types: [scheduled], description: 'nightly').payload
    account = trigger.service_account

    Ai::FlowTriggers::DestroyService.new(trigger: trigger, current_user: current_user).execute

    expect(project.member(account)).to be_nil
    expect(account.reload).to be_blocked
    expect(shared_service_account.reload).to be_active
  end

  it 'revokes and blocks the dropped account when an update turns the trigger interactive', :aggregate_failures do
    trigger = create_trigger(event_types: [scheduled], description: 'nightly').payload
    account = trigger.autonomous_service_account

    result = update_trigger(trigger, ai_catalog_item_consumer_id: item_consumer.id, event_types: [mention])

    expect(result).to be_success
    expect(trigger.reload.autonomous_service_account).to be_nil
    expect(project.member(account)).to be_nil
    expect(account.reload).to be_blocked
  end

  context 'when an update turns a scheduled trigger interactive' do
    let!(:trigger) { create_trigger(event_types: [scheduled], description: 'nightly').payload }
    let!(:account) { trigger.autonomous_service_account }

    def turn_interactive
      update_trigger(trigger, ai_catalog_item_consumer_id: item_consumer.id, event_types: [mention])
    end

    it 'stops the dropped account pipelines and imports, and keeps the user_blocked audit event',
      :aggregate_failures do
      stub_licensed_features(admin_audit_log: true)
      expect(Users::DropPipelinesForBlockedUserWorker).to receive(:perform_async).with(account.id)
      expect(Users::CancelImportsForBlockedUserWorker).to receive(:perform_async).with(account.id)

      expect { turn_interactive }.to change { AuditEvents::UserAuditEvent.where(user_id: account.id).count }.by(1)
    end

    it 'records the user who edited the trigger as the author of the block' do
      allow(::Gitlab::Audit::Auditor).to receive(:audit).and_call_original
      expect(::Gitlab::Audit::Auditor).to receive(:audit)
        .with(hash_including(name: 'user_blocked', author: current_user)).and_call_original

      turn_interactive
    end

    it 'records the flow_trigger_updated audit event and syncs the schedule after blocking the dropped account',
      :aggregate_failures do
      allow(::Gitlab::Audit::Auditor).to receive(:audit).and_call_original
      expect(::Gitlab::Audit::Auditor).to receive(:audit)
        .with(hash_including(name: 'user_blocked')).ordered.and_call_original
      expect(::Gitlab::Audit::Auditor).to receive(:audit)
        .with(hash_including(name: 'flow_trigger_updated')).ordered.and_call_original
      expect_next_instance_of(Ai::FlowSchedules::SyncFromTriggerService) do |sync_service|
        expect(sync_service).to receive(:execute).and_call_original
      end

      turn_interactive
    end

    context 'when the person editing is not allowed to edit the trigger' do
      let_it_be(:developer) { create(:user, developer_of: project) }

      it 'refuses the edit before saving it and leaves the dedicated account active and a project member',
        :aggregate_failures do
        expect(trigger).not_to receive(:update)
        expect(::Users::BlockService).not_to receive(:new)

        response = Ai::FlowTriggers::UpdateService
          .new(project: project, current_user: developer, trigger: trigger)
          .execute(ai_catalog_item_consumer_id: item_consumer.id, event_types: [mention])

        expect(response).to be_error
        expect(trigger.reload.event_types).to eq([scheduled])
        expect(trigger.autonomous_service_account_id).to eq(account.id)
        expect(account.reload).to be_active
        expect(project.member(account)).to be_present
      end
    end

    context 'when saving the edit raises an error after the row is updated' do
      let(:error) { ActiveRecord::StatementInvalid.new('update failed') }

      before do
        allow(trigger).to receive(:update).and_wrap_original do |original, *args|
          original.call(*args)
          raise error
        end
      end

      it 'raises the error and undoes the edit, leaving the dedicated account active', :aggregate_failures do
        expect { turn_interactive }.to raise_error(error)

        expect(trigger.reload.event_types).to eq([scheduled])
        expect(trigger.autonomous_service_account_id).to eq(account.id)
        expect(account.reload).to be_active
        expect(project.member(account)).to be_present
      end
    end

    shared_examples 'keeps the schedule and asks to try again' do
      it 'keeps the trigger scheduled with its dedicated account active, and returns the error', :aggregate_failures do
        response = turn_interactive

        expect(response).to be_error
        expect(response.message).to eq(
          "The automation could not be updated or deleted because its service account could not be " \
            'blocked. Try again or contact your administrator.'
        )
        expect(response.reason).to eq(:service_account_block_failed)
        expect(trigger.reload.event_types).to eq([scheduled])
        expect(trigger.autonomous_service_account_id).to eq(account.id)
        expect(account.reload).to be_active
        expect(project.member(account)).to be_present
      end

      it 'records no flow_trigger_updated audit event and does not sync the schedule' do
        expect(::Gitlab::Audit::Auditor).not_to receive(:audit)
        expect(Ai::FlowSchedules::SyncFromTriggerService).not_to receive(:new)

        turn_interactive
      end
    end

    context 'when blocking returns an error' do
      before do
        allow_next_instance_of(Users::BlockService) do |instance|
          allow(instance).to receive(:execute).and_return(status: :error, message: 'block failed')
        end
      end

      it_behaves_like 'keeps the schedule and asks to try again'
    end

    context 'when blocking raises an error' do
      before do
        allow_next_instance_of(Users::BlockService) do |instance|
          allow(instance).to receive(:execute).and_raise(StandardError, 'block failed')
        end
      end

      it_behaves_like 'keeps the schedule and asks to try again'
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

      it 'undoes the block together with the edit', :aggregate_failures do
        stub_licensed_features(admin_audit_log: true)
        expect(Users::DropPipelinesForBlockedUserWorker).not_to receive(:perform_async)
        expect(Users::CancelImportsForBlockedUserWorker).not_to receive(:perform_async)

        expect(turn_interactive).to be_error
        expect(trigger.reload.autonomous_service_account_id).to eq(account.id)
        expect(account.reload).to be_active
        expect(project.member(account)).to be_present
        expect(AuditEvents::UserAuditEvent.where(user_id: account.id)).to be_empty
      end
    end

    context 'when checking for another automation in the project, before removing the membership, raises an error' do
      let(:error) { StandardError.new('revoke failed') }

      before do
        allow(Ai::FlowTrigger).to receive(:for_autonomous_service_account).and_raise(error)
      end

      it 'raises the error, and keeps the edit and the block', :aggregate_failures do
        expect { turn_interactive }.to raise_error(error)

        expect(trigger.reload.autonomous_service_account_id).to be_nil
        expect(account.reload).to be_blocked
      end
    end
  end

  it 'does not try to block an account when the edit is not saved', :aggregate_failures do
    trigger = create_trigger(event_types: [scheduled], description: 'nightly').payload
    expect(Ai::FlowTriggers::BlockDedicatedServiceAccountService).not_to receive(:new)

    result = update_trigger(trigger, ai_catalog_item_consumer_id: item_consumer.id, event_types: [mention],
      description: 'a' * 256)

    expect(result.reason).to eq(:validation_error)
  end

  it 'keeps the dedicated account active when an update keeps the schedule', :aggregate_failures do
    trigger = create_trigger(event_types: [scheduled], description: 'nightly').payload
    account = trigger.autonomous_service_account

    result = update_trigger(trigger, ai_catalog_item_consumer_id: item_consumer.id, description: 'renamed')

    expect(result).to be_success
    expect(account.reload).to be_active
  end

  it 'gives each autonomous trigger on the same flow its own account' do
    first = create_trigger(event_types: [scheduled], description: 'nightly').payload
    second = create_trigger(event_types: [scheduled], description: 'weekly').payload

    expect(first.autonomous_service_account).to be_present
    expect(second.autonomous_service_account).to be_present
    expect(second.autonomous_service_account).not_to eq(first.autonomous_service_account)
  end

  it 'keeps the dropped account when another trigger still uses it' do
    first = create_trigger(event_types: [scheduled], description: 'nightly').payload
    account = first.autonomous_service_account

    second = create_trigger(event_types: [scheduled], description: 'weekly').payload
    second.update!(autonomous_service_account: account)

    update_trigger(first, ai_catalog_item_consumer_id: item_consumer.id, event_types: [mention])

    expect(project.member(account)).to be_present
  end

  it 'keeps the dedicated account active and a project member while the trigger is paused' do
    trigger = create_trigger(event_types: [scheduled], description: 'nightly').payload
    account = trigger.autonomous_service_account

    result = update_trigger(trigger, ai_catalog_item_consumer_id: item_consumer.id, active: false)

    expect(result).to be_success
    expect(trigger.reload).not_to be_active
    expect(account.reload).to be_active
    expect(project.member(account)).to be_present
  end

  it 'keeps the dropped account when only a paused trigger still uses it' do
    first = create_trigger(event_types: [scheduled], description: 'nightly').payload
    account = first.autonomous_service_account

    second = create_trigger(event_types: [scheduled], description: 'weekly').payload
    second.update!(autonomous_service_account: account, active: false)

    update_trigger(first, ai_catalog_item_consumer_id: item_consumer.id, event_types: [mention])

    expect(project.member(account)).to be_present
  end

  it 'logs when the membership survives a revocation attempt' do
    trigger = create_trigger(event_types: [scheduled], description: 'nightly').payload

    allow_next_instance_of(::Ai::ServiceAccountMemberRemoveService) do |service|
      allow(service).to receive(:execute).and_return(ServiceResponse.success)
    end

    allow(logger).to receive(:context).and_call_original
    expect(logger).to receive(:warn).with(
      hash_including(
        message: 'Failed to revoke the autonomous service account project access',
        Labkit::Fields::GL_PROJECT_ID => project.id,
        service_account_id: trigger.autonomous_service_account_id
      )
    )

    Ai::FlowTriggers::DestroyService.new(trigger: trigger, current_user: current_user).execute

    expect(logger).to have_received(:context).with(consumer: item_consumer)
  end

  it 'keeps the edit and the block when removing the project membership raises an error, and tracks the error',
    :aggregate_failures do
    trigger = create_trigger(event_types: [scheduled], description: 'nightly').payload
    account = trigger.autonomous_service_account
    error = StandardError.new('member removal failed')

    allow_next_instance_of(::Ai::ServiceAccountMemberRemoveService) do |service|
      allow(service).to receive(:execute).and_raise(error)
    end

    expect(::Gitlab::ErrorTracking).to receive(:track_exception)
      .with(error, hash_including(project_id: project.id, service_account_id: account.id))
    expect(logger).to receive(:warn).with(
      hash_including(
        message: 'Failed to revoke the autonomous service account project access',
        Labkit::Fields::GL_PROJECT_ID => project.id,
        service_account_id: account.id
      )
    )

    result = update_trigger(trigger, ai_catalog_item_consumer_id: item_consumer.id, event_types: [mention])

    expect(result).to be_success
    expect(trigger.reload.autonomous_service_account).to be_nil
    expect(account.reload).to be_blocked
  end

  it 'names an account after the trigger when the update omits description' do
    trigger = create_trigger(event_types: [mention], description: 'existing name').payload

    result = update_trigger(trigger, ai_catalog_item_consumer_id: item_consumer.id, event_types: [scheduled])

    expect(result).to be_success
    expect(trigger.reload.autonomous_service_account.name).to eq("Duo Scheduled #{project.path} existing name")
  end

  context 'when the feature flag is disabled' do
    before do
      stub_feature_flags(autonomous_service_account_execution: false)
    end

    it 'rejects the scheduled event type' do
      result = create_trigger(event_types: [scheduled], description: 'nightly')

      expect(result).to be_error
      expect(result.message)
        .to include(s_('AICatalog|A schedule cannot be added because scheduled automations are not available'))
    end
  end
end

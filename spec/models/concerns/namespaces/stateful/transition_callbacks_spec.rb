# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Namespaces::Stateful::TransitionCallbacks, feature_category: :groups_and_projects do
  using RSpec::Parameterized::TableSyntax

  let_it_be(:user) { create(:user) }
  let_it_be_with_refind(:namespace) { create(:group) }

  describe '#update_state_metadata' do
    where(:initial_state, :transition) do
      :ancestor_inherited   | :archive
      :archived             | :unarchive
      :ancestor_inherited   | :schedule_deletion
      :archived             | :schedule_deletion
      :deletion_scheduled   | :start_deletion
      :deletion_in_progress | :reschedule_deletion
      :deletion_scheduled   | :cancel_deletion
      :deletion_in_progress | :cancel_deletion
    end

    with_them do
      before do
        namespace.update!(state: initial_state)
      end

      it "updates state_metadata on successful transition" do
        namespace.public_send(transition, transition_user: user)

        metadata = namespace.reload.state_metadata

        expect(metadata['last_changed_by_user_id']).to eq(user.id)
        expect(metadata['last_updated_at']).to be_present
        expect(metadata['last_error']).to be_nil
      end
    end

    it 'allows nil transition_user' do
      namespace.archive!

      metadata = namespace.reload.state_metadata

      expect(metadata['last_changed_by_user_id']).to be_nil
    end
  end

  describe '#set_deletion_schedule_data', :freeze_time do
    where(:initial_state) { %i[ancestor_inherited archived] }

    with_them do
      before do
        namespace.update!(state: initial_state)
      end

      it 'sets deletion schedule data on successful transition' do
        namespace.schedule_deletion!(transition_user: user)

        namespace.reload
        metadata = namespace.state_metadata

        expect(namespace.deletion_scheduled_at).to eq(Time.current)
        expect(metadata['deletion_scheduled_by_user_id']).to eq(user.id)
      end
    end
  end

  describe '#set_deletion_data' do
    where(:initial_state) { %i[ancestor_inherited archived] }

    with_them do
      before do
        namespace.update!(state: initial_state)
      end

      it 'seeds deletion_attempt_count to 0 and clears deletion_last_failed_at when deletion is scheduled' do
        existing_metadata = namespace.state_metadata.merge(
          'deletion_attempt_count' => 3,
          'deletion_last_failed_at' => 1.day.ago.as_json
        )
        namespace.namespace_details.update!(state_metadata: existing_metadata)

        namespace.schedule_deletion!(transition_user: user)

        expect(namespace.reload.deletion_attempt_count).to eq(0)
        expect(namespace.deletion_last_failed_at).to be_nil
      end
    end

    it 'does not reset deletion_attempt_count when a retry starts deletion' do
      namespace.update!(state: :deletion_scheduled)
      existing_metadata = namespace.state_metadata.merge('deletion_attempt_count' => 3)
      namespace.namespace_details.update!(state_metadata: existing_metadata)

      namespace.start_deletion!(transition_user: user)

      expect(namespace.reload.deletion_attempt_count).to eq(3)
    end
  end

  describe '#clear_deletion_data' do
    before do
      namespace.update!(state: :deletion_scheduled)
      existing_metadata = namespace.state_metadata.merge(
        'deletion_attempt_count' => 2,
        'deletion_last_failed_at' => 1.day.ago.as_json
      )
      namespace.namespace_details.update!(state_metadata: existing_metadata)
    end

    it 'clears deletion failure keys on cancel_deletion' do
      namespace.cancel_deletion!(transition_user: user)

      namespace.reload
      metadata = namespace.state_metadata

      expect(metadata['deletion_attempt_count']).to be_nil
      expect(metadata['deletion_last_failed_at']).to be_nil
    end
  end

  describe '#set_deletion_error_data', :freeze_time do
    before do
      namespace.update!(state: :deletion_in_progress)
    end

    it 'sets deletion_error when provided in transition args' do
      namespace.reschedule_deletion!(transition_user: user, deletion_error: 'Test error message')

      expect(namespace.reload.deletion_error).to eq('Test error message')
    end

    it 'does not set deletion_error when not provided' do
      namespace.reschedule_deletion!(transition_user: user)

      expect(namespace.reload.deletion_error).to be_nil
    end

    it 'does not set deletion_error when provided as empty string' do
      namespace.reschedule_deletion!(transition_user: user, deletion_error: '')

      expect(namespace.reload.deletion_error).to be_nil
    end

    context 'when a deletion_error is provided (actual destroy failure)' do
      it 'increments deletion_attempt_count from nil to 1' do
        namespace.reschedule_deletion!(transition_user: user, deletion_error: 'Something broke')

        expect(namespace.reload.deletion_attempt_count).to eq(1)
      end

      it 'increments deletion_attempt_count on each subsequent failure' do
        existing_metadata = namespace.state_metadata.merge('deletion_attempt_count' => 2)
        namespace.namespace_details.update!(state_metadata: existing_metadata)

        namespace.reschedule_deletion!(transition_user: user, deletion_error: 'Something broke again')

        expect(namespace.reload.deletion_attempt_count).to eq(3)
      end

      it 'records deletion_last_failed_at as the current time' do
        namespace.reschedule_deletion!(transition_user: user, deletion_error: 'Something broke')

        expect(namespace.reload.deletion_last_failed_at).to be_within(1.second).of(Time.current)
      end
    end

    context 'when no deletion_error is provided (non-failure reschedule)' do
      it 'does not increment deletion_attempt_count' do
        existing_metadata = namespace.state_metadata.merge('deletion_attempt_count' => 2)
        namespace.namespace_details.update!(state_metadata: existing_metadata)

        namespace.reschedule_deletion!(transition_user: user)

        expect(namespace.reload.deletion_attempt_count).to eq(2)
      end

      it 'does not set deletion_last_failed_at' do
        namespace.reschedule_deletion!(transition_user: user)

        expect(namespace.reload.deletion_last_failed_at).to be_nil
      end
    end
  end

  describe '#clear_deletion_schedule_data' do
    where(:initial_state) { %i[deletion_scheduled deletion_in_progress] }

    with_them do
      before do
        namespace.update!(state: initial_state)
        namespace.update!(deletion_scheduled_at: 1.day.ago)
        namespace.namespace_details.update!(
          state_metadata: namespace.state_metadata.merge('deletion_scheduled_by_user_id' => user.id)
        )
      end

      it 'clears deletion schedule data on successful transition' do
        namespace.cancel_deletion!(transition_user: user)

        namespace.reload

        expect(namespace.deletion_scheduled_at).to be_nil
        expect(namespace.state_metadata['deletion_scheduled_by_user_id']).to be_nil
      end
    end
  end

  describe '#set_transfer_schedule_data', :freeze_time do
    where(:initial_state) { %i[ancestor_inherited archived] }

    with_them do
      before do
        namespace.update!(state: initial_state)
      end

      it 'sets transfer schedule data on successful transition' do
        namespace.schedule_transfer!(transition_user: user)

        namespace.reload
        metadata = namespace.state_metadata

        expect(metadata['transfer_scheduled_at']).to eq(Time.current.as_json)
        expect(metadata['transfer_scheduled_by_user_id']).to eq(user.id)
      end

      it 'clears the error recorded by a previous transfer' do
        namespace.namespace_details.update!(
          state_metadata: namespace.state_metadata.merge('transfer_last_error' => 'some error')
        )

        namespace.schedule_transfer!(transition_user: user)

        expect(namespace.reload.state_metadata).not_to have_key('transfer_last_error')
      end
    end
  end

  describe '#set_transfer_data', :freeze_time do
    before do
      namespace.update!(state: :transfer_scheduled)
    end

    it 'persists transfer initiation data on start_transfer' do
      namespace.start_transfer!(transition_user: user)

      metadata = namespace.reload.state_metadata

      expect(metadata['transfer_initiated_at']).to eq(Time.current.as_json)
      expect(metadata['transfer_initiated_by_user_id']).to eq(user.id)
      expect(metadata['transfer_attempt_count']).to eq(0)
    end
  end

  describe '#set_transfer_error_data' do
    before do
      namespace.update!(state: initial_state)
    end

    context 'when cancelling from transfer_in_progress' do
      let(:initial_state) { :transfer_in_progress }

      it 'records the error, overriding the callback that clears transfer data' do
        namespace.cancel_transfer!(transition_user: user, transfer_error: 'Namespace already taken')

        expect(namespace.reload.transfer_last_error).to eq('Namespace already taken')
      end

      it 'truncates an over-long error' do
        namespace.cancel_transfer!(transition_user: user, transfer_error: 'a' * 600)

        expect(namespace.reload.transfer_last_error.length)
          .to eq(described_class::TRANSFER_ERROR_MAX_LENGTH)
      end
    end

    context 'when cancelling from transfer_scheduled' do
      let(:initial_state) { :transfer_scheduled }

      it 'records the error' do
        namespace.cancel_transfer!(transition_user: user, transfer_error: 'Namespace already taken')

        expect(namespace.reload.transfer_last_error).to eq('Namespace already taken')
      end
    end

    context 'when no error is given' do
      let(:initial_state) { :transfer_in_progress }

      it 'leaves transfer_last_error unset' do
        namespace.cancel_transfer!(transition_user: user)

        expect(namespace.reload.transfer_last_error).to be_nil
      end
    end
  end

  describe '#clear_transfer_data' do
    let(:transfer_metadata) do
      {
        'transfer_scheduled_at' => 1.day.ago.as_json,
        'transfer_scheduled_by_user_id' => user.id,
        'transfer_initiated_at' => 1.day.ago.as_json,
        'transfer_initiated_by_user_id' => user.id,
        'transfer_target_parent_id' => 123,
        'transfer_attempt_count' => 1,
        'transfer_last_error' => 'some error'
      }
    end

    where(:initial_state, :event) do
      :transfer_scheduled   | :cancel_transfer
      :transfer_in_progress | :complete_transfer
    end

    with_them do
      before do
        namespace.update!(state: initial_state)
        namespace.namespace_details.update!(state_metadata: namespace.state_metadata.merge(transfer_metadata))
      end

      it 'clears all transfer data on successful transition' do
        namespace.public_send(:"#{event}!", transition_user: user)

        namespace.reload
        metadata = namespace.state_metadata

        expect(metadata).not_to have_key('transfer_scheduled_at')
        expect(metadata).not_to have_key('transfer_scheduled_by_user_id')
        expect(metadata).not_to have_key('transfer_initiated_at')
        expect(metadata).not_to have_key('transfer_initiated_by_user_id')
        expect(metadata).not_to have_key('transfer_target_parent_id')
        expect(metadata).not_to have_key('transfer_attempt_count')
        expect(metadata).not_to have_key('transfer_last_error')
      end
    end
  end

  describe '#clear_transfer_data_preserving_target' do
    let(:transfer_metadata) do
      {
        'transfer_scheduled_at' => 1.day.ago.as_json,
        'transfer_scheduled_by_user_id' => user.id,
        'transfer_initiated_at' => 1.day.ago.as_json,
        'transfer_initiated_by_user_id' => user.id,
        'transfer_target_parent_id' => 123,
        'transfer_attempt_count' => 1,
        'transfer_last_error' => 'some error'
      }
    end

    before do
      namespace.update!(state: :transfer_in_progress)
      namespace.namespace_details.update!(state_metadata: namespace.state_metadata.merge(transfer_metadata))
    end

    it 'clears transfer data but preserves transfer_target_parent_id when cancelling from transfer_in_progress' do
      namespace.cancel_transfer!(transition_user: user)

      namespace.reload
      metadata = namespace.state_metadata

      expect(metadata).not_to have_key('transfer_scheduled_at')
      expect(metadata).not_to have_key('transfer_scheduled_by_user_id')
      expect(metadata).not_to have_key('transfer_initiated_at')
      expect(metadata).not_to have_key('transfer_initiated_by_user_id')
      expect(metadata['transfer_target_parent_id']).to eq(123)
      expect(metadata).not_to have_key('transfer_attempt_count')
      expect(metadata).not_to have_key('transfer_last_error')
    end
  end

  describe 'keeping state_metadata attributes in sync without a reload' do
    let(:detail) { namespace.namespace_details }

    it 'resets deletion accessors when deletion data is cleared' do
      namespace.update!(state: :deletion_in_progress)
      detail.update!(
        state_metadata: namespace.state_metadata.merge(
          'deletion_attempt_count' => 3, 'deletion_last_failed_at' => 1.day.ago.as_json
        )
      )

      namespace.cancel_deletion!(transition_user: user)

      expect(namespace.deletion_attempt_count).to be_nil
      expect(namespace.deletion_last_failed_at).to be_nil
      expect(detail.state_metadata.keys).not_to include('deletion_attempt_count', 'deletion_last_failed_at')
    end

    it 'resets transfer accessors when transfer data is cleared' do
      namespace.update!(state: :transfer_in_progress)
      detail.update!(
        state_metadata: namespace.state_metadata.merge('transfer_attempt_count' => 1, 'transfer_last_error' => 'error')
      )

      namespace.complete_transfer!(transition_user: user)

      expect(detail.transfer_attempt_count).to be_nil
      expect(namespace.transfer_last_error).to be_nil
    end

    it 'sets transfer accessors when transfer data is written' do
      namespace.update!(state: :transfer_scheduled)

      namespace.start_transfer!(transition_user: user)

      expect(detail.transfer_initiated_by_user_id).to eq(user.id)
      expect(detail.transfer_attempt_count).to eq(0)
    end
  end

  describe '#update_state_metadata_on_failure' do
    before do
      namespace.update!(state: :archived)
    end

    it 'includes state errors when present' do
      namespace.archive(transition_user: user)

      metadata = namespace.reload.state_metadata

      expect(metadata['last_changed_by_user_id']).to eq(user.id)
      expect(metadata['last_updated_at']).to be_present
      expect(metadata['last_error']).to be_present
      expect(metadata['last_error']).to include("Cannot transition from")
    end
  end

  describe '#build_transition_error_message' do
    let(:base_message) { 'Cannot transition from ancestor_inherited to archived via archive' }
    let(:transition) do
      instance_double(StateMachines::Transition, from_name: :ancestor_inherited, to_name: :archived, event: :archive)
    end

    it 'includes state errors when present' do
      namespace.errors.add(:state, 'is invalid')
      namespace.errors.add(:state, 'requires admin')

      message = namespace.send(:build_transition_error_message, transition)

      expect(message).to eq("#{base_message}: is invalid, requires admin")
    end

    it 'includes unknown reason when no state errors' do
      message = namespace.send(:build_transition_error_message, transition)

      expect(message).to eq("#{base_message}: unknown reason")
    end
  end
end

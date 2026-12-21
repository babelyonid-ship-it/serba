# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ::API::Entities::Namespace::TransferStatus, feature_category: :groups_and_projects do
  using RSpec::Parameterized::TableSyntax

  let_it_be_with_reload(:namespace) { create(:namespace) }

  subject(:json) { described_class.new(namespace).as_json }

  describe 'status' do
    where(:state, :transfer_last_error, :expected_status) do
      :transfer_scheduled   | nil    | 'scheduled'
      :transfer_in_progress | nil    | 'in_progress'
      :ancestor_inherited   | 'boom' | 'failed'
      :archived             | 'boom' | 'failed'
      :ancestor_inherited   | nil    | nil
      :archived             | nil    | nil
    end

    with_them do
      before do
        namespace.state = state
        namespace.transfer_last_error = transfer_last_error
      end

      it { expect(json[:status]).to eq(expected_status) }
    end
  end

  describe 'scheduled_at' do
    it 'returns the scheduled time from the state metadata' do
      namespace.state_metadata = { 'transfer_scheduled_at' => '2026-12-03T10:15:30.000Z' }

      expect(json[:scheduled_at]).to eq('2026-12-03T10:15:30.000Z')
    end

    it 'returns nil when no transfer is scheduled' do
      expect(json[:scheduled_at]).to be_nil
    end

    it 'returns nil when the namespace has no details' do
      allow(namespace).to receive(:namespace_details).and_return(nil)

      expect(json[:scheduled_at]).to be_nil
    end
  end

  describe 'error' do
    it 'returns the error of the last transfer' do
      namespace.transfer_last_error = 'boom'

      expect(json[:error]).to eq('boom')
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'

RSpec.describe WorkItems::Callbacks::EscalationStatus, feature_category: :incident_management do
  let_it_be(:project) { create(:project) }
  let_it_be(:developer) { create(:user, developer_of: project) }
  let_it_be(:reporter) { create(:user, reporter_of: project) }
  let_it_be_with_reload(:work_item) { create(:work_item, :incident, project: project) }

  let(:current_user) { developer }
  let(:params) { { escalation_status: :acknowledged } }
  let(:callback) { described_class.new(issuable: work_item, current_user: current_user, params: params) }

  describe '#before_create' do
    let(:work_item) { build(:work_item, :incident, project: project) }

    subject(:create_with_escalation_status) do
      callback.before_create
      work_item.save!
    end

    it 'sets the escalation status' do
      create_with_escalation_status

      expect(work_item.reload.escalation_status.status_name).to eq(:acknowledged)
    end

    context 'when user is a reporter, who cannot update the escalation status' do
      let(:current_user) { reporter }

      it 'does not set the escalation status' do
        create_with_escalation_status

        expect(work_item.reload.escalation_status).to be_nil
      end
    end
  end

  describe '#before_update' do
    let_it_be_with_reload(:escalation_status) do
      create(:incident_management_issuable_escalation_status, :triggered, issue: work_item)
    end

    subject(:update_escalation_status) do
      callback.before_update
      work_item.save!
    end

    it 'updates the escalation status' do
      expect { update_escalation_status }
        .to change { escalation_status.reload.status_name }.from(:triggered).to(:acknowledged)
    end

    context 'when escalation status param matches the current escalation status' do
      let(:params) { { escalation_status: :triggered } }

      it 'does not assign the escalation status attributes' do
        expect(work_item).not_to receive(:assign_attributes)

        update_escalation_status
      end
    end

    context 'when escalation status param is not present' do
      let(:params) { {} }

      it 'does not update the escalation status' do
        expect { update_escalation_status }.not_to change { escalation_status.reload.status_name }
      end
    end

    context 'when user is a reporter, who cannot update the escalation status' do
      let(:current_user) { reporter }

      it 'does not update the escalation status' do
        expect { update_escalation_status }.not_to change { escalation_status.reload.status_name }
      end
    end
  end
end

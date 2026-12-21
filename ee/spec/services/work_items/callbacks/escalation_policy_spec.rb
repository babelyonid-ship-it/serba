# frozen_string_literal: true

require 'spec_helper'

RSpec.describe WorkItems::Callbacks::EscalationPolicy, feature_category: :incident_management do
  let_it_be(:project) { create(:project) }
  let_it_be(:developer) { create(:user, developer_of: project) }
  let_it_be(:reporter) { create(:user, reporter_of: project) }
  let_it_be(:policy) { create(:incident_management_escalation_policy, project: project) }
  let_it_be_with_reload(:work_item) { create(:work_item, :incident, project: project) }

  let(:current_user) { developer }
  let(:params) { { escalation_policy_id: policy.to_gid } }
  let(:callback) { described_class.new(issuable: work_item, current_user: current_user, params: params) }

  before do
    stub_licensed_features(oncall_schedules: true, escalation_policies: true)
  end

  describe '#before_create' do
    let(:work_item) { build(:work_item, :incident, project: project) }

    subject(:create_with_escalation_policy) do
      callback.before_create
      work_item.save!
    end

    it 'sets the escalation policy' do
      create_with_escalation_policy

      expect(work_item.reload.escalation_status.policy).to eq(policy)
    end

    context 'when user is a reporter, who cannot update the escalation status' do
      let(:current_user) { reporter }

      it 'does not set the escalation policy' do
        create_with_escalation_policy

        expect(work_item.reload.escalation_status).to be_nil
      end
    end
  end

  describe '#before_update' do
    let_it_be_with_reload(:escalation_status) do
      create(:incident_management_issuable_escalation_status, :acknowledged, issue: work_item)
    end

    subject(:update_escalation_policy) do
      callback.before_update
      work_item.save!
    end

    it 'sets the escalation policy and triggers the escalation status' do
      expect { update_escalation_policy }
        .to change { escalation_status.reload.policy }.from(nil).to(policy)
        .and change { escalation_status.status_name }.from(:acknowledged).to(:triggered)
    end

    context 'when escalation policy param matches the current escalation policy' do
      before do
        escalation_status.update!(policy: policy, escalations_started_at: Time.current)
      end

      it 'does not assign the escalation status attributes' do
        expect(work_item).not_to receive(:assign_attributes)

        update_escalation_policy
      end
    end

    context 'when escalation policy param is nil' do
      let(:params) { { escalation_policy_id: nil } }

      before do
        escalation_status.update!(policy: policy, escalations_started_at: Time.current)
      end

      it 'removes the escalation policy' do
        expect { update_escalation_policy }.to change { escalation_status.reload.policy }.from(policy).to(nil)
      end
    end

    context 'when escalation policy param is not present' do
      let(:params) { {} }

      it 'does not update the escalation policy' do
        expect { update_escalation_policy }.not_to change { escalation_status.reload.policy }
      end
    end

    context 'when the escalation policy belongs to another project' do
      let_it_be(:other_policy) { create(:incident_management_escalation_policy) }

      let(:params) { { escalation_policy_id: other_policy.to_gid } }

      it 'raises an error' do
        expect { update_escalation_policy }.to raise_error(
          ::Issuable::Callbacks::Base::Error, "Escalation policy not found for given ID: #{other_policy.to_gid}"
        )
      end
    end

    context 'when the escalation policy does not exist' do
      let(:params) do
        { escalation_policy_id: Gitlab::GlobalId.build(model_name: policy.class.name, id: non_existing_record_id) }
      end

      it 'raises an error' do
        expect { update_escalation_policy }.to raise_error(::Issuable::Callbacks::Base::Error)
      end
    end

    context 'when user is a reporter, who cannot update the escalation status' do
      let(:current_user) { reporter }

      it 'does not update the escalation policy' do
        expect { update_escalation_policy }.not_to change { escalation_status.reload.policy }
      end
    end

    context 'when escalation policies are not licensed' do
      before do
        stub_licensed_features(oncall_schedules: true, escalation_policies: false)
      end

      it 'raises an error, because the policy cannot be read' do
        expect { update_escalation_policy }.to raise_error(::Issuable::Callbacks::Base::Error)
      end
    end
  end
end

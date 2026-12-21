# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::FlowScheduleRun, feature_category: :dap_triggers do
  include_context 'with scheduled triggers available'

  describe 'associations' do
    it { is_expected.to belong_to(:project).required }
    it { is_expected.to belong_to(:flow_trigger).class_name('Ai::FlowTrigger').required }
  end

  describe 'validations' do
    it { is_expected.to validate_presence_of(:reason) }

    context 'when the project does not match the flow trigger project' do
      subject(:run) { build(:ai_flow_schedule_run, project: build_stubbed(:project)) }

      it 'is invalid', :aggregate_failures do
        expect(run).not_to be_valid
        expect(run.errors[:base]).to include('flow_trigger project does not match project')
      end
    end
  end

  describe 'sharding key' do
    subject(:run) { build_stubbed(:ai_flow_schedule_run, project: nil) }

    it { is_expected.to populate_sharding_key(:project_id).with(run.flow_trigger.project_id) }
  end

  describe 'enums' do
    it 'defines the skip reasons' do
      is_expected.to define_enum_for(:reason).with_values(
        project_archived: 0,
        project_pending_deletion: 1,
        usage_quota_exceeded: 2,
        beta_features_unavailable: 3,
        scheduled_automations_disabled: 4,
        flow_execution_disabled: 5
      )
    end
  end

  describe 'foreign keys' do
    let(:run) { create(:ai_flow_schedule_run) }

    it 'deletes the run when its flow trigger is deleted' do
      run.flow_trigger.destroy!

      expect { run.reload }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end
end

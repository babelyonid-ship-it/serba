# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DuoWorkflows::WorkflowsWorkload, feature_category: :duo_agent_platform do
  subject(:workflows_workload) { create(:duo_workflows_workload) }

  it { is_expected.to belong_to(:workflow) }
  it { is_expected.to belong_to(:workload) }
  it { is_expected.to belong_to(:project) }

  it { is_expected.to validate_presence_of(:workflow) }
  it { is_expected.to validate_presence_of(:workload) }
  it { is_expected.to validate_presence_of(:project) }

  context 'with loose foreign key on duo_workflows_workloads.workload_id' do
    it_behaves_like 'cleanup by a loose foreign key' do
      let!(:parent) { create(:ci_workload) }
      let!(:model) { create(:duo_workflows_workload, workload: parent) }
    end
  end

  describe '.count_workloads_since' do
    let_it_be(:project) { create(:project) }
    let(:workflow) { create(:duo_workflows_workflow, project: project) }
    let(:since) { 1.hour.ago }

    def add_job(created_at)
      workload = create(:ci_workload, project: project, created_at: created_at)
      workflow.workflows_workloads.create!(workload: workload, project: project)
    end

    it 'counts the CI jobs created at or after the time, and not the older ones' do
      add_job(since - 1.second)
      add_job(since)
      add_job(since + 1.second)

      expect(described_class.count_workloads_since(workflow, since, limit: 10)).to eq(2)
    end

    it 'stops at the limit, in the query', :aggregate_failures do
      3.times { |n| add_job(since + n.seconds) }

      recorder = ActiveRecord::QueryRecorder.new { described_class.count_workloads_since(workflow, since, limit: 2) }
      count = recorder.log.find { |query| query.include?('COUNT') && query.include?('p_ci_workloads') }

      expect(count).to include('LIMIT 2')
      expect(described_class.count_workloads_since(workflow, since, limit: 2)).to eq(2)
    end
  end
end

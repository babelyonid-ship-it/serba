# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DuoWorkflows::FailStuckWorkflowsWorker, feature_category: :duo_agent_platform do
  subject(:worker) { described_class.new }

  it 'defers on database health signals for the duo_workflows_workflows table' do
    expect(described_class.database_health_check_attrs).to include(
      gitlab_schema: :gitlab_main_org, tables: [:duo_workflows_workflows], delay_by: 1.minute)
  end

  describe '#perform' do
    it 'executes CleanStuckWorkflowsService' do
      expect_next_instance_of(::Ai::DuoWorkflows::CleanStuckWorkflowsService) do |instance|
        expect(instance).to receive(:execute)
      end

      worker.perform
    end

    it 'switches Current.organization per session in the tracked events', :aggregate_failures do
      organization_1 = create(:organization)
      organization_2 = create(:organization)
      project_1 = create(:project, organization: organization_1)
      project_2 = create(:project, organization: organization_2)
      workflow_1 = create(:duo_workflows_workflow, :running, project: project_1, updated_at: 2.days.ago)
      workflow_2 = create(:duo_workflows_workflow, :running, project: project_2, updated_at: 2.days.ago)
      organization_ids_by_project = Hash.new { |h, k| h[k] = [] }

      allow(Gitlab::Tracking::StandardContext).to receive(:new).and_wrap_original do |original, **args|
        original.call(**args).tap do
          project_id = args[:project_id]
          organization_ids_by_project[project_id] << Current.organization.id if project_id
        end
      end

      worker.perform

      expect(workflow_1.reload.status_name).to eq(:failed)
      expect(workflow_2.reload.status_name).to eq(:failed)
      expect(organization_ids_by_project[project_1.id].uniq).to eq([organization_1.id])
      expect(organization_ids_by_project[project_2.id].uniq).to eq([organization_2.id])
    end
  end
end

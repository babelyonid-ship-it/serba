# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Graphql::Loaders::Ai::Governance::SessionLinksLoader, feature_category: :compliance_management do
  include GraphqlHelpers

  let_it_be(:project) { create(:project) }
  let_it_be(:workflow) { create(:duo_workflows_workflow, project: project) }
  let_it_be(:other_workflow) { create(:duo_workflows_workflow, project: project) }
  let_it_be(:workflow_without_links) { create(:duo_workflows_workflow, project: project) }

  let_it_be(:merge_request_links) do
    [:created, :source].map do |link_type|
      create(:duo_workflows_workflow_merge_request, workflow: workflow, link_type: link_type,
        merge_request: create(:merge_request, :skip_diff_creation, :unique_branches, source_project: project))
    end
  end

  let_it_be(:other_merge_request_link) do
    create(:duo_workflows_workflow_merge_request, workflow: other_workflow,
      merge_request: create(:merge_request, :skip_diff_creation, :unique_branches, source_project: project))
  end

  let_it_be(:note_link) { create(:duo_workflows_workflow_note, workflow: workflow) }
  let_it_be(:work_item_link) { create(:duo_workflows_workflow_work_item, workflow: other_workflow) }
  let_it_be(:pipeline_link) { create(:duo_workflows_workflow_pipeline, workflow: workflow) }

  def load_links(kind, *workflow_ids, **options)
    batch_sync { workflow_ids.map { |id| described_class.new(kind, id, **options).find } }
  end

  it 'loads the links of each workflow, ordered by ID' do
    expect(load_links(:merge_request, workflow.id, other_workflow.id, workflow_without_links.id))
      .to eq([merge_request_links.sort_by(&:id), [other_merge_request_link], []])
  end

  it 'loads each kind of link', :aggregate_failures do
    expect(load_links(:note, workflow.id, other_workflow.id)).to eq([[note_link], []])
    expect(load_links(:work_item, workflow.id, other_workflow.id)).to eq([[], [work_item_link]])
    expect(load_links(:pipeline, workflow.id, other_workflow.id)).to eq([[pipeline_link], []])
  end

  describe 'with exclude_session_events' do
    let_it_be(:event_link) do
      create(:duo_workflows_workflow_note, workflow: workflow, link_type: :session_event,
        note: create(:note, :system, project: project))
    end

    it 'excludes session event links when true', :aggregate_failures do
      expect(load_links(:note, workflow.id, exclude_session_events: true)).to eq([[note_link]])
      expect(load_links(:note, workflow.id, exclude_session_events: false)).to eq([[note_link, event_link]])
    end

    it 'keeps each option in its own batch when both are requested together' do
      links = batch_sync do
        [true, false].map { |exclude| described_class.new(:note, workflow.id, exclude_session_events: exclude).find }
      end

      expect(links).to eq([[note_link], [note_link, event_link]])
    end
  end

  it 'accepts a workflow ID given as a string' do
    expect(load_links(:note, workflow.id.to_s)).to eq([[note_link]])
  end

  it 'runs one query per kind across workflows' do
    workflow_ids = [workflow.id, other_workflow.id, workflow_without_links.id]

    recorder = ActiveRecord::QueryRecorder.new do
      batch_sync do
        described_class::MODELS.keys.flat_map do |kind|
          workflow_ids.map { |id| described_class.new(kind, id).find }
        end
      end
    end

    expect(recorder.count).to eq(described_class::MODELS.size)
  end

  it 'returns no links without a query for a nil workflow ID' do
    recorder = ActiveRecord::QueryRecorder.new do
      expect(load_links(:merge_request, nil)).to eq([[]])
    end

    expect(recorder.count).to eq(0)
  end

  it 'raises for an unknown kind' do
    expect { described_class.new(:commit, workflow.id) }.to raise_error(KeyError)
  end
end

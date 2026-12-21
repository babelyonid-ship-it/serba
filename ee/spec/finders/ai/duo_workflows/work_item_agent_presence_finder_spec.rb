# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DuoWorkflows::WorkItemAgentPresenceFinder, feature_category: :duo_agent_platform do
  let_it_be(:project) { create(:project) }
  let_it_be(:user) { create(:user, developer_of: project) }
  let_it_be(:work_item) { create(:work_item, project: project) }
  let_it_be(:other_work_item) { create(:work_item, project: project) }
  let_it_be(:first_workflow) { create(:duo_workflows_workflow, project: project, user: user) }
  let_it_be(:second_workflow) { create(:duo_workflows_workflow, project: project, user: user) }

  let(:work_item_ids) { [work_item.id] }

  subject(:presence) { described_class.new(user, work_item_ids).execute }

  def presence_by_work_item
    presence.index_by(&:presence_work_item_id)
  end

  def link(workflow, item, link_type)
    create(:duo_workflows_workflow_work_item, workflow: workflow, work_item: item, link_type: link_type)
  end

  it 'returns the session that created the work item' do
    link(first_workflow, work_item, :created)

    expect(presence_by_work_item).to eq(work_item.id => first_workflow)
  end

  it 'attributes the work item to the session with the earliest created link' do
    link(second_workflow, work_item, :created)
    link(first_workflow, work_item, :created)

    expect(presence_by_work_item).to eq(work_item.id => second_workflow)
  end

  it 'ignores source links' do
    link(first_workflow, work_item, :source)
    link(second_workflow, work_item, :created)

    expect(presence_by_work_item).to eq(work_item.id => second_workflow)
  end

  it 'has no entry for a work item that no session created' do
    link(first_workflow, work_item, :source)

    expect(presence).to be_empty
  end

  it 'returns a relation' do
    expect(presence).to be_a(ActiveRecord::Relation)
  end

  context 'when one session created several of the requested work items' do
    let(:work_item_ids) { [work_item.id, other_work_item.id] }

    before do
      link(first_workflow, work_item, :created)
      link(first_workflow, other_work_item, :created)
    end

    it 'has an entry for each work item pointing at that session', :aggregate_failures do
      expect(presence.size).to eq(2)
      expect(presence_by_work_item).to eq(work_item.id => first_workflow, other_work_item.id => first_workflow)
    end
  end

  context 'when the linked workflow no longer exists' do
    let(:work_item_ids) { [work_item.id, other_work_item.id] }

    before do
      link(first_workflow, work_item, :created)
      link(second_workflow, other_work_item, :created)
      second_workflow.delete
    end

    it 'has no entry for that work item' do
      expect(presence_by_work_item).to eq(work_item.id => first_workflow)
    end
  end
end

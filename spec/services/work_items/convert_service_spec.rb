# frozen_string_literal: true

require 'spec_helper'

RSpec.describe WorkItems::ConvertService, feature_category: :team_planning do
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:reporter) { create(:user, reporter_of: project) }
  let_it_be(:guest) { create(:user, guest_of: project) }
  let_it_be(:label) { create(:label, project: project) }

  let(:provider) { ::WorkItems::TypesFramework::Provider.new(project) }
  let(:current_user) { reporter }
  let(:work_item) { create(:work_item, :task, project: project, labels: [label]) }
  let(:work_item_type) { provider.find_by_base_type(:issue) }

  subject(:execute) do
    described_class.new(work_item, current_user: current_user, work_item_type: work_item_type).execute
  end

  it 'changes the work item type and returns the work item', :aggregate_failures do
    expect(execute).to be_success
    expect(execute.payload[:work_item]).to eq(work_item)
    expect(work_item.reload.work_item_type).to eq(work_item_type)
    expect(work_item.labels).to contain_exactly(label)
  end

  it 'updates the work item in its resource parent' do
    expect(WorkItems::UpdateService).to receive(:new)
      .with(hash_including(container: project, current_user: reporter, params: { work_item_type: work_item_type }))
      .and_call_original

    execute
  end

  it 'passes perform_spam_check to the update service' do
    expect(WorkItems::UpdateService).to receive(:new).with(hash_including(perform_spam_check: true)).and_call_original

    described_class.new(work_item, current_user: reporter, work_item_type: work_item_type,
      perform_spam_check: true).execute
  end

  context 'when the work item already has the type' do
    let(:work_item_type) { provider.find_by_base_type(:task) }

    it 'succeeds without changing the type' do
      expect(execute).to be_success
      expect(work_item.reload.work_item_type).to eq(work_item_type)
    end
  end

  context 'when the type cannot be a conversion target' do
    let(:work_item_type) { provider.find_by_base_type(:ticket) }

    context 'when the work item already has the type' do
      let(:work_item) { create(:work_item, :ticket, project: project) }

      before do
        allow(::ServiceDesk).to receive(:enabled?).and_return(true)
      end

      it 'succeeds' do
        expect(execute).to be_success
      end
    end

    it 'returns an error and leaves the work item unchanged', :aggregate_failures do
      expect(WorkItems::UpdateService).not_to receive(:new)

      expect(execute).to be_error
      expect(execute.reason).to eq(:not_convertible)
      expect(execute.message).to eq('Work items cannot be converted to Ticket.')
      expect(work_item.reload.work_item_type.base_type).to eq('task')
      expect(work_item.labels).to contain_exactly(label)
    end
  end

  context 'when the user cannot create the target type' do
    let(:current_user) { guest }
    let(:work_item) { create(:work_item, :issue, project: project, author: guest) }
    let(:work_item_type) { provider.find_by_base_type(:incident) }

    it 'returns an error and leaves the work item unchanged', :aggregate_failures do
      expect(WorkItems::UpdateService).not_to receive(:new)

      expect(execute).to be_error
      expect(execute.reason).to eq(:forbidden)
      expect(execute.message).to eq('You are not allowed to change the Work Item type to Incident.')
      expect(work_item.reload.work_item_type.base_type).to eq('issue')
    end
  end

  context 'when the user cannot update the work item' do
    let(:current_user) { guest }

    it 'returns an error and leaves the work item unchanged', :aggregate_failures do
      expect(WorkItems::UpdateService).not_to receive(:new)

      expect(execute).to be_error
      expect(execute.reason).to eq(:forbidden)
      expect(work_item.reload.work_item_type.base_type).to eq('task')
    end
  end

  context 'when the update fails validation' do
    let(:parent) { create(:work_item, :issue, project: project) }

    before do
      create(:parent_link, work_item: work_item, work_item_parent: parent)
    end

    it 'returns the validation errors and leaves the work item unchanged', :aggregate_failures do
      expect(execute).to be_error
      expect(execute.reason).to eq(:invalid)
      expect(execute.message).to contain_exactly(
        'Work item type cannot be changed to issue when linked to a parent issue.'
      )
      expect(work_item.reload.work_item_type.base_type).to eq('task')
      expect(work_item.labels).to contain_exactly(label)
    end
  end
end

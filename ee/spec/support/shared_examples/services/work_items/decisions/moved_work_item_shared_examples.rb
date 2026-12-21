# frozen_string_literal: true

RSpec.shared_examples 'a decision service rejecting a moved work item' do
  let(:moved_message) do
    s_('WorkItemDecisionLog|Decisions on a moved work item cannot be changed. Manage them on the new work item.')
  end

  context 'when the work item was moved before the service loaded it' do
    before do
      moved_work_item.update!(moved_to: create(:work_item, project: moved_work_item.project))
    end

    it 'returns an error and changes no decisions', :aggregate_failures do
      rows_before = decision_rows(moved_work_item)

      expect(response).to be_error
      expect(response.message).to eq(moved_message)
      expect(decision_rows(moved_work_item)).to eq(rows_before)
    end

    context 'when the user cannot write decisions' do
      let(:current_user) { guest }

      it 'returns the permission error, not the moved error' do
        expect(response.message).to eq(_('Operation not allowed'))
      end
    end
  end

  context 'when the work item is moved after the service loaded it' do
    before do
      WorkItem.find(moved_work_item.id).update!(moved_to: create(:work_item, project: moved_work_item.project))
    end

    it 'returns an error and changes no decisions', :aggregate_failures do
      rows_before = decision_rows(moved_work_item)

      expect(moved_work_item).not_to be_moved
      expect(response).to be_error
      expect(response.message).to eq(moved_message)
      expect(decision_rows(moved_work_item)).to eq(rows_before)
    end

    it 'checks for the move after taking the shared lock' do
      log = ActiveRecord::QueryRecorder.new { response }.log
      lock_at = log.index { |sql| sql.include?('pg_advisory_xact_lock_shared') }
      check_at = log.index { |sql| sql.include?('"moved_to_id" IS NOT NULL') }

      expect(lock_at).to be < check_at
    end
  end

  def decision_rows(work_item)
    decisions = WorkItems::Decision.where(work_item_id: work_item.id).order(:id)
    options = WorkItems::DecisionOption.where(work_item_decision_id: decisions.select(:id)).order(:id)

    [decisions.map(&:attributes), options.map(&:attributes)]
  end
end

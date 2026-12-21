# frozen_string_literal: true

require 'spec_helper'

RSpec.describe WorkItems::ResourceLabelEventsFinder, feature_category: :team_planning do
  let_it_be(:work_item) { create(:work_item, :issue) }
  let_it_be(:label) { create(:label, project: work_item.project) }
  let_it_be(:first_event) { create(:resource_label_event, issue: work_item, label: label) }
  let_it_be(:second_event) { create(:resource_label_event, issue: work_item, label: label, action: :remove) }
  let_it_be(:other_event) { create(:resource_label_event, label: label) }

  describe '#execute' do
    subject(:events) { described_class.new(work_item).execute }

    it 'returns the events of the work item ordered by id' do
      expect(events.to_a).to eq([first_event, second_event])
      expect(events.order_values.map(&:to_sql)).to eq(['"resource_label_events"."id" ASC'])
    end

    it 'reads the events of the work item through a materialized CTE' do
      cte = /\AWITH "resource_label_events" AS MATERIALIZED \(.+"issue_id" = #{work_item.id}\) SELECT/

      expect(events.to_sql).to match(cte)
    end

    context 'when looking up one event' do
      subject(:events) { described_class.new(work_item, id: second_event.id).execute }

      it 'returns the event without a CTE' do
        expect(events.to_a).to eq([second_event])
        expect(events.to_sql).not_to include('MATERIALIZED')
      end

      it 'does not return an event of another work item' do
        expect(described_class.new(work_item, id: other_event.id).execute).to be_empty
      end
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Epic, feature_category: :portfolio_management do # rubocop:disable RSpec/SpecFilePathFormat -- split from epic_spec.rb by topic
  context "with relative positioning" do
    let_it_be(:group) { create(:group) }
    let_it_be(:parent) { create(:epic, group: group) }
    # The epic_tree_node factory creates a project for each epic_issue node when the group has none.
    let_it_be(:project) { create(:project, group: group) }

    context 'when there is no parent' do
      let_it_be(:factory) { :epic }
      let_it_be(:default_params) { { group: group } }

      it_behaves_like "no-op relative positioning"
    end

    context 'when there is a parent' do
      it_behaves_like "a class that supports relative positioning" do
        let(:factory) { :epic_tree_node }
        let(:default_params) { { parent: parent, group: parent.group } }
        # Each item creates an epic or an issue. 100 items still fit in one move_nulls batch,
        # so fewer cover the same paths.
        let(:items_with_nil_position_sample_quantity) { 10 }

        def as_item(item)
          item.epic_tree_node_identity
        end
      end

      context 'when the neighbours are an epic and an epic issue with the same id' do
        let(:shared_id) { non_existing_record_id }
        let(:left) { create(:epic, id: shared_id, parent: parent, group: group, relative_position: 100) }
        let(:right) do
          create(:epic_issue, id: shared_id, epic: parent, issue: create(:issue, project: project),
            relative_position: 101)
        end

        let(:middle) { create(:epic, parent: parent, group: group, relative_position: nil) }

        it 'moves the middle item to between left and right', :aggregate_failures do
          middle.move_between(left, right)
          middle.save!

          positions = [left, middle, right].map { |item| item.reset.relative_position }

          expect(positions).to eq(positions.sort)
          expect(positions.uniq.size).to eq(3)
        end
      end

      context 'when an epic and an epic issue without a position have the same id' do
        let(:shared_id) { non_existing_record_id }
        let!(:epic) { create(:epic, id: shared_id, parent: parent, group: group, relative_position: nil) }
        let!(:epic_issue) do
          create(:epic_issue, id: shared_id, epic: parent, issue: create(:issue, project: project),
            relative_position: nil)
        end

        it 'moves both to the end', :aggregate_failures do
          described_class.move_nulls_to_end(described_class.relative_positioning_query_base(epic).to_a)

          positions = [epic, epic_issue].map { |item| item.reset.relative_position }

          expect(positions).to all(be_present)
          expect(positions.uniq.size).to eq(2)
        end
      end
    end
  end
end

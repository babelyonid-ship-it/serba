# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ResourceEvents::SyntheticMilestoneNotesBuilderService, feature_category: :team_planning do
  describe '#execute' do
    let_it_be(:user) { create(:user) }
    let_it_be(:issue) { create(:issue, author: user, project: create(:project, :public)) }
    let_it_be(:milestone) { create(:milestone, project: issue.project) }

    let_it_be(:events) do
      [
        create(:resource_milestone_event, issue: issue, milestone: milestone, action: :add, created_at: '2020-01-01 04:00'),
        create(:resource_milestone_event, issue: issue, milestone: milestone, action: :remove, created_at: '2020-01-02 08:00'),
        create(:resource_milestone_event, issue: issue, milestone: nil, action: :remove, created_at: '2020-01-02 08:00')
      ]
    end

    it 'builds milestone notes for resource milestone events' do
      notes = described_class.new(issue, user).execute

      expect(notes.map(&:created_at)).to eq(events.map(&:created_at))
      expect(notes.map(&:note)).to eq(
        [
          "changed milestone to #{milestone.to_reference(format: :iid, full: true, absolute_path: true)}",
          "removed milestone #{milestone.to_reference(format: :iid, full: true, absolute_path: true)}",
          "removed milestone "
        ])
    end

    context 'when an event milestone belongs to a group the user cannot read #security' do
      let_it_be(:private_group) { create(:group, :private) }
      let_it_be(:private_milestone) { create(:milestone, group: private_group) }
      let_it_be(:private_event) do
        create(:resource_milestone_event, issue: issue, milestone: private_milestone, action: :add)
      end

      it 'skips the event for anonymous users and non-members' do
        [nil, user].each do |current_user|
          notes = described_class.new(issue, current_user).execute

          expect(notes.map(&:event)).to match_array(events)
        end
      end

      it 'keeps the event for members of the milestone group' do
        member = create(:user, guest_of: private_group)

        notes = described_class.new(issue, member).execute

        expect(notes.map(&:event)).to match_array(events + [private_event])
      end

      it 'checks each milestone parent once' do
        create(:resource_milestone_event, issue: issue, milestone: create(:milestone, group: private_group))

        allow(Ability).to receive(:allowed?).and_call_original
        expect(Ability).to receive(:allowed?).with(user, :read_milestone, private_group).once.and_call_original
        expect(Ability).to receive(:allowed?).with(user, :read_milestone, issue.project).once.and_call_original

        described_class.new(issue, user).execute
      end
    end

    # The event factory puts each milestone in its own private project
    context 'when the user can read every milestone', :enable_admin_mode do
      let(:user) { create(:admin) }

      it_behaves_like 'filters by paginated notes', :resource_milestone_event
      it_behaves_like 'filters by limit', :resource_milestone_event
    end
  end
end

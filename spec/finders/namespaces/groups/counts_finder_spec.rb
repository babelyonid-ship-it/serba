# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Namespaces::Groups::CountsFinder, feature_category: :groups_and_projects do
  describe '#descendant_groups_counts' do
    let_it_be(:parent) { create(:group) }
    let_it_be(:group) { create(:group, parent: parent) }
    let_it_be(:project) { create(:project, namespace: parent) }

    subject(:descendant_groups_counts) { described_class.new(Group.id_in(parent)).descendant_groups_counts }

    it 'return a hash of group id and descendant groups count without projects' do
      expect(descendant_groups_counts).to eq({ parent.id => 1 })
    end
  end

  describe '#projects_counts' do
    let_it_be(:parent) { create(:group) }
    let_it_be(:group) { create(:group, parent: parent) }
    let_it_be(:project) { create(:project, namespace: parent) }
    let_it_be(:archived_project) { create(:project, :archived, namespace: parent) }

    subject(:projects_counts) { described_class.new(Group.id_in(parent)).projects_counts }

    it 'return a hash of group id and projects count without counting archived projects' do
      expect(projects_counts).to eq({ parent.id => 1 })
    end
  end

  describe '#group_members_counts' do
    let_it_be(:parent) { create(:group) }
    let_it_be(:group) { create(:group, parent: parent) }

    before_all do
      create(:group_member, group: parent)
      create(:group_member, group: parent, requested_at: Time.current)
      create(:group_member, group: group)
    end

    subject(:group_members_counts) { described_class.new(Group.id_in(parent)).group_members_counts }

    it 'return a hash of group id and approved direct group members' do
      expect(group_members_counts).to eq({ parent.id => 1 })
    end

    context 'with invites' do
      before_all do
        create(:group_member, :invited, group: parent)
      end

      it 'counts pending invitations' do
        expect(group_members_counts).to eq({ parent.id => 2 })
      end

      context 'when exclude_invites is true' do
        subject(:group_members_counts) do
          described_class.new(Group.id_in(parent)).group_members_counts(exclude_invites: true)
        end

        it 'does not count pending invitations' do
          expect(group_members_counts).to eq({ parent.id => 1 })
        end
      end
    end

    context 'with a limit' do
      let_it_be(:empty_group) { create(:group) }
      let(:finder) { described_class.new(Group.id_in([parent, group, empty_group])) }

      before_all do
        create_list(:group_member, 2, group: parent)
        create(:group_member, :invited, group: parent)
      end

      it 'counts up to limit + 1' do
        expect(finder.group_members_counts(limit: 1)).to eq({ parent.id => 2, group.id => 1, empty_group.id => 0 })
      end

      it 'counts pending invitations by default' do
        expect(finder.group_members_counts(limit: 4)).to eq({ parent.id => 4, group.id => 1, empty_group.id => 0 })
      end

      it 'does not count pending invitations when exclude_invites is true' do
        expect(finder.group_members_counts(exclude_invites: true, limit: 3))
          .to eq({ parent.id => 3, group.id => 1, empty_group.id => 0 })
      end
    end
  end
end

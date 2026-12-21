# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Namespaces::Groups::HierarchyForUserFinder, feature_category: :groups_and_projects do
  describe '#execute' do
    let_it_be(:user) { create(:user) }

    subject(:groups) { described_class.new(group, user).execute }

    context 'with a group' do
      let_it_be(:group) { create(:group) }

      it 'makes a call to GroupsFinder' do
        expect(GroupsFinder).to receive_message_chain(:new, :execute, :without_order)

        groups
      end
    end

    context 'when the group is private' do
      let_it_be_with_refind(:group) { create(:group, :private) }

      context 'when the user is not a member of the group' do
        it 'is an empty array' do
          expect(groups).to eq([])
        end
      end

      context 'when the user is a member of the group' do
        before_all do
          group.add_developer(user)
        end

        it 'is equal to the group' do
          expect(groups).to match_array([group])
        end
      end

      context 'when the group has a sub group' do
        let_it_be_with_refind(:subgroup) { create(:group, :private, parent: group) }

        context 'when the user is not a member of the subgroup' do
          it 'is an empty array' do
            expect(groups).to eq([])
          end
        end

        context 'when the user is a member of the subgroup' do
          before_all do
            subgroup.add_developer(user)
          end

          it 'is equal to the group and subgroup' do
            expect(groups).to match_array([group, subgroup])
          end

          context 'when the group has an ancestor' do
            let_it_be(:ancestor) { create(:group, :private) }

            before do
              group.parent = ancestor
              group.save!
            end

            it 'is equal to the ancestor, group and subgroup' do
              expect(groups).to match_array([ancestor, group, subgroup])
            end
          end
        end
      end
    end

    context 'when the group is public' do
      let_it_be(:group) { create(:group, :public) }

      it 'is equal to the public group regardless of membership' do
        expect(groups).to match_array([group])
      end
    end
  end
end

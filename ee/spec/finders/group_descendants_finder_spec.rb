# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GroupDescendantsFinder, feature_category: :groups_and_projects do
  describe 'visibility of searched subgroups' do
    let_it_be_with_reload(:parent) { create(:group, :public) }
    let_it_be(:public_match) { create(:group, :public, parent: parent, name: 'match-public') }
    let_it_be(:private_match) { create(:group, :private, parent: parent, name: 'match-private') }
    let_it_be(:current_user) { create(:user) }

    let(:finder) { described_class.new(current_user: current_user, parent_group: parent, params: { filter: 'match' }) }

    before do
      stub_feature_flags(group_children_advanced_finder: false)
      stub_licensed_features(minimal_access_role: true)
    end

    context 'when the user has minimal access to the parent group' do
      before_all do
        create(:group_member, :minimal_access, source: parent, user: current_user)
      end

      it 'excludes private descendants' do
        expect(finder.execute).to contain_exactly(public_match)
      end
    end
  end
end

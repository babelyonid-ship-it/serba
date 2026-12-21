# frozen_string_literal: true

require 'spec_helper'

RSpec.describe FeatureFlagsUserListsFinder, feature_category: :feature_flags do
  let_it_be_with_refind(:project) { create(:project) }
  let_it_be(:user) { create(:user, maintainer_of: project) }

  describe '#execute' do
    it 'returns user lists' do
      finder = described_class.new(project, user, {})
      user_list = create(:operations_feature_flag_user_list, project: project)

      expect(finder.execute).to contain_exactly(user_list)
    end

    context 'without read_feature_flag_user_list' do
      it 'returns no user lists' do
        create(:operations_feature_flag_user_list, project: project)
        stub_ability(user, project, read_feature_flag_user_list: false)

        expect(described_class.new(project, user, {}).execute).to be_empty
      end
    end

    context 'without read_feature_flag' do
      it 'still returns user lists' do
        user_list = create(:operations_feature_flag_user_list, project: project)
        stub_ability(user, project, read_feature_flag: false)

        expect(described_class.new(project, user, {}).execute).to contain_exactly(user_list)
      end
    end

    context 'with search' do
      it 'returns only matching user lists' do
        create(:operations_feature_flag_user_list, name: 'do not find', project: project)
        user_list = create(:operations_feature_flag_user_list, name: 'testing', project: project)
        finder = described_class.new(project, user, { search: "test" })

        expect(finder.execute).to contain_exactly(user_list)
      end
    end
  end
end

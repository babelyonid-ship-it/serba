# frozen_string_literal: true

require 'spec_helper'

RSpec.describe API::Helpers::MembersHelpers, feature_category: :groups_and_projects do
  let(:helper) do
    Class.new.include(described_class).new
  end

  describe '#source_members' do
    subject(:source_members) { helper.source_members(source) }

    shared_examples_for 'returns all direct members' do
      specify do
        expect(source_members).to match_array(direct_members)
      end
    end

    context 'for a group' do
      let_it_be(:source) { create(:group) }
      let_it_be(:direct_members) { create_list(:group_member, 2, group: source) }

      it_behaves_like 'returns all direct members'
      it_behaves_like 'query with source filters'
    end

    context 'for a project' do
      let_it_be(:source) { create(:project, group: create(:group)) }
      let_it_be(:direct_members) { create_list(:project_member, 2, project: source) }

      it_behaves_like 'returns all direct members'
      it_behaves_like 'query without source filters'
    end
  end

  describe '#member_add_update_rate_limit_cost' do
    where(:member_count, :cost) do
      [
        [0, 1],
        [1, 1],
        [2, 2],
        [10, 10],
        [11, 10],
        [100, 10]
      ]
    end

    with_them do
      it 'charges one unit per member, up to 10 per request' do
        expect(helper.member_add_update_rate_limit_cost(member_count)).to eq(cost)
      end
    end

    it 'keeps the per-request cap within the limit, so one request never costs more than the budget' do
      limit = ::Gitlab::ApplicationRateLimiter::LabkitAdapter::SupportedRateLimits.limit_for(:member_add_update)

      expect(described_class::MEMBER_ADD_UPDATE_MAX_COST_PER_REQUEST).to be <= limit
    end
  end
end

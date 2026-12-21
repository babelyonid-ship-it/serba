# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::HookData::GroupMemberBuilder, feature_category: :webhooks do
  let(:group_member) { create(:group_member, :developer, group: group) }

  describe '#build' do
    let(:event) { :create }
    let(:data) { described_class.new(group_member).build(event) }

    context 'for data' do
      context 'for group_plan attribute', :saas do
        let(:group) { create(:group_with_plan, plan: :ultimate_plan) }

        it 'returns correct group_plan' do
          expect(data).to include(:group_plan)
          expect(data[:group_plan]).to eq('ultimate')
        end
      end

      context 'for group_plan attribute when Organization billing applies to the group', :saas do
        let(:billed_organization) { create(:organization) }
        let(:nominated_group) { create(:group, organization: billed_organization) }
        let(:group) { create(:group, organization: billed_organization) }

        before do
          stub_feature_flags(organization_billing: billed_organization)
          create(:organization_gitlab_subscription, organization: billed_organization,
            gitlab_subscription: create(:gitlab_subscription, :ultimate, namespace: nominated_group))
        end

        it 'returns the Organization subscription plan' do
          expect(data[:group_plan]).to eq('ultimate')
        end
      end
    end
  end
end

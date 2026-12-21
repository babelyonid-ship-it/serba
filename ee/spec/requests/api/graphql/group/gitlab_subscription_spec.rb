# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Querying gitlabSubscription on a group', :saas, feature_category: :consumables_cost_management do
  include GraphqlHelpers

  let_it_be(:owner) { create(:user) }
  let_it_be(:group) { create(:group, owners: owner) }

  let(:current_user) { owner }
  let(:query) do
    graphql_query_for(:group, { fullPath: query_group.full_path }, 'gitlabSubscription { active }')
  end

  let(:query_group) { group }

  subject(:gitlab_subscription) do
    post_graphql(query, current_user: current_user)

    graphql_data_at(:group, :gitlab_subscription)
  end

  context 'when the group has an active paid subscription' do
    before_all do
      create(:gitlab_subscription, :premium, namespace: group)
    end

    it { is_expected.to eq('active' => true) }

    it_behaves_like 'authorizing granular token permissions for GraphQL', %i[read_group read_gitlab_subscription] do
      let(:user) { owner }
      let(:boundary_object) { group }
      let(:request) { post_graphql(query, token: { personal_access_token: pat }) }
    end

    context 'when the user is not an owner' do
      let_it_be(:maintainer) { create(:user, maintainer_of: group) }

      let(:current_user) { maintainer }

      it { is_expected.to be_nil }
    end

    context 'when GitLab.com subscriptions are not available' do
      before do
        stub_saas_features(gitlab_com_subscriptions: false)
      end

      it { is_expected.to be_nil }
    end
  end

  context 'when the group has an expired paid subscription' do
    before_all do
      create(:gitlab_subscription, :premium, :expired, namespace: group)
    end

    it { is_expected.to eq('active' => false) }
  end

  context 'when the group has no subscription' do
    it { is_expected.to be_nil }
  end

  context 'when Organization billing applies to the group' do
    let_it_be(:billed_organization) { create(:organization) }
    let_it_be(:nominated_group) { create(:group, organization: billed_organization) }
    let_it_be(:other_group) { create(:group, organization: billed_organization) }
    let_it_be(:subgroup) { create(:group, parent: other_group) }
    let_it_be(:nominated_group_owner) { create(:user) }
    # A granular token's scope must be in the same Organization as the group it is scoped to.
    let_it_be(:other_group_owner) { create(:user, organization: billed_organization) }

    let(:query_group) { other_group }
    let(:current_user) { other_group_owner }

    before_all do
      nominated_group.add_owner(nominated_group_owner)
      other_group.add_owner(other_group_owner)
      other_group.add_guest(nominated_group_owner)
    end

    before do
      stub_feature_flags(organization_billing: billed_organization)
      create(:organization_gitlab_subscription,
        organization: billed_organization,
        gitlab_subscription: create(:gitlab_subscription, :premium, namespace: nominated_group))
    end

    it 'returns the Organization subscription to an owner of the queried group' do
      is_expected.to eq('active' => true)
    end

    # The subscription belongs to the nominated group, so a token scoped to the queried group must pass on the field
    # check alone.
    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
      %i[read_group read_gitlab_subscription] do
      let(:user) { other_group_owner }
      let(:boundary_object) { other_group }
      let(:skipped_data_path) { %i[group gitlab_subscription] }
      let(:request) { post_graphql(query, token: { personal_access_token: pat }) }
    end

    context 'when the user only owns the nominated group' do
      let(:current_user) { nominated_group_owner }

      it { is_expected.to be_nil }
    end

    context 'when a subgroup is queried' do
      let(:query_group) { subgroup }

      it { is_expected.to be_nil }
    end
  end

  describe 'querying a list of groups' do
    let(:query) do
      graphql_query_for(
        :groups,
        { ownedOnly: true, topLevelOnly: true },
        'nodes { gitlabSubscription { active } }'
      )
    end

    before_all do
      create(:gitlab_subscription, :premium, namespace: group)
      create(:gitlab_subscription, :ultimate, :expired, namespace: create(:group, owners: owner))
    end

    it 'loads the subscriptions for every group in a single query' do
      recorder = ActiveRecord::QueryRecorder.new { post_graphql(query, current_user: current_user) }
      subscription_queries = recorder.log.count { |sql| sql.include?('FROM "gitlab_subscriptions"') }

      expect(graphql_data_at(:groups, :nodes, :gitlab_subscription, :active)).to contain_exactly(true, false)
      expect(subscription_queries).to eq(1)
    end

    context 'when the groups are in a billed Organization' do
      let_it_be(:billed_organization) { create(:organization) }
      let_it_be(:nominated_group) { create(:group, organization: billed_organization) }

      before do
        stub_feature_flags(organization_billing: billed_organization)
        create(:organization_gitlab_subscription, organization: billed_organization,
          gitlab_subscription: create(:gitlab_subscription, :premium, namespace: nominated_group))
        create(:group, owners: owner, organization: billed_organization)
      end

      # Only the reader's own queries: the group policy loads each group's Organization association.
      it "reads the Organization's subscription once, not per billed group", :aggregate_failures do
        reader_queries = Regexp.union('organization_gitlab_subscriptions',
          %("gitlab_subscriptions"."namespace_id" = #{nominated_group.id} ))
        control = ActiveRecord::QueryRecorder.new(skip_cached: false) do
          post_graphql(query, current_user: current_user)
        end

        create_list(:group, 2, owners: owner, organization: billed_organization)

        expect { post_graphql(query, current_user: current_user) }
          .not_to exceed_all_query_limit(control).for_query(reader_queries)
        expect(graphql_data_at(:groups, :nodes, :gitlab_subscription, :active).count(true)).to eq(4)
      end
    end
  end
end

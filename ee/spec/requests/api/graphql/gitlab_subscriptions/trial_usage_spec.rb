# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.trialUsage', :clean_gitlab_redis_rate_limiting, feature_category: :consumables_cost_management do
  include GraphqlHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:root_group) { create(:group, owners: user) }

  let(:subscription_usage_client) { instance_double(Gitlab::SubscriptionPortal::SubscriptionUsageClient) }
  let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

  before do
    stub_feature_flags(enforce_subscription_usage_rate_limits: false)
    allow(Gitlab::SubscriptionPortal::SubscriptionUsageClient).to receive(:new).and_return(subscription_usage_client)
    allow(subscription_usage_client).to receive_messages(
      get_trial_usage: {
        success: true,
        trialUsage: {
          activeTrial: { startDate: '2026-02-01', endDate: '2026-03-03' },
          usersUsage: { creditsUsed: 45.8, totalUsersUsingCredits: 1 }
        }
      },
      get_trial_usage_for_user_ids: {
        success: true,
        usersUsage: [{ userId: user.id, totalCredits: 10.0, creditsUsed: 4.5 }]
      }
    )
  end

  context 'when in GitLab.com', :saas_gitlab_com_subscriptions do
    let(:boundary_object) { root_group }

    let(:query) do
      graphql_query_for(:trial_usage, { namespace_path: root_group.full_path }, [
        query_graphql_field(:active_trial, {}, [:start_date]),
        query_graphql_field(:users_usage, {}, [
          :credits_used,
          query_nodes(:users, [:username, query_graphql_field(:usage, {}, [:credits_used])])
        ])
      ])
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL', :read_subscription_usage

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
      :read_subscription_usage do
      let(:skipped_data_path) { %i[trial_usage active_trial start_date] }
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
      :read_subscription_usage do
      let(:skipped_data_path) { %i[trial_usage users_usage credits_used] }
    end

    it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_subscription_usage do
      let(:parent_data_path) { %i[trial_usage users_usage credits_used] }
      let(:field_data_path) { [:trial_usage, :users_usage, :users, :nodes, 0] }
    end

    context 'when the token can also read the user' do
      let(:pat) do
        user_scope = { boundary: ::Authz::Boundary.for(:user), permissions: [assignable_name(:read_user)] }

        create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(root_group),
          permissions: [assignable_name(:read_subscription_usage)], additional_scopes: [user_scope])
      end

      it 'returns the users with their usage', :aggregate_failures do
        request

        expect(graphql_errors).to be_nil
        expect(graphql_data_at(:trial_usage, :users_usage, :users, :nodes, 0, :username)).to eq(user.username)
        expect(graphql_data_at(:trial_usage, :users_usage, :users, :nodes, 0, :usage, :credits_used)).to eq(4.5)
      end
    end

    context 'with an organization billed through a nominated group' do
      let_it_be(:organization) { create(:organization) }
      let_it_be(:organization_owner) { create(:user, owner_of: organization) }
      let_it_be(:nominated_group) { create(:group, organization: organization) }

      let(:user) { organization_owner }
      let(:boundary_object) { nominated_group }

      let(:query) do
        graphql_query_for(:trial_usage, { organization_id: organization.to_global_id.to_s }, [
          query_graphql_field(:active_trial, {}, [:start_date])
        ])
      end

      before_all do
        create(:organization_gitlab_subscription,
          organization: organization,
          gitlab_subscription: create(:gitlab_subscription, namespace: nominated_group))
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL', :read_subscription_usage

      context 'when the token holds the permission on another group of the organization' do
        let_it_be(:other_group) { create(:group, organization: organization, owners: organization_owner) }

        let(:pat) do
          create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(other_group),
            permissions: [assignable_name(:read_subscription_usage)])
        end

        it 'returns no trial usage' do
          request

          expect(graphql_data_at(:trial_usage)).to be_nil
        end
      end
    end
  end

  context 'when in Self-Managed', :enable_admin_mode do
    let_it_be(:admin) { create(:admin) }

    let(:user) { admin }
    let(:boundary_object) { :instance }

    let(:query) do
      graphql_query_for(:trial_usage, {}, [
        query_graphql_field(:active_trial, {}, [:start_date]),
        query_graphql_field(:users_usage, {}, [:credits_used])
      ])
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL', :read_subscription_usage

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
      :read_subscription_usage do
      let(:skipped_data_path) { %i[trial_usage active_trial start_date] }
    end
  end

  def assignable_name(permission)
    ::Authz::PermissionGroups::Assignable.preferred_for_permission(permission).name
  end
end

# frozen_string_literal: true

module Types
  module GitlabSubscriptions
    class SubscriptionType < BaseObject
      graphql_name 'GitlabSubscription'
      description 'GitLab.com subscription of a namespace.'

      authorize :read_gitlab_subscription
      # Group.gitlabSubscription checks the token against the queried group. The subscription's own namespace can be
      # the Organization's nominated group, so checking it here would deny tokens scoped to the queried group.
      authorize_granular_token parent_authorizes: :read_gitlab_subscription

      field :active, GraphQL::Types::Boolean,
        null: false,
        method: :active_paid_or_trial?,
        description: 'Indicates the subscription is on a paid or trial plan that has not expired.'
    end
  end
end

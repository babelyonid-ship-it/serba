# frozen_string_literal: true

module Types
  class GroupStatsType < BaseObject
    graphql_name 'GroupStats'
    description 'Contains statistics about a group'

    authorize :read_group

    authorize_granular_token parent_authorizes: :read_group

    field :release_stats, Types::GroupReleaseStatsType,
      feature_category: :release_orchestration,
      null: true, method: :itself,
      description: 'Statistics related to releases within the group.'
  end
end

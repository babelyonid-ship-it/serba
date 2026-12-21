# frozen_string_literal: true

module Types
  module DataTransfer
    class GroupDataTransferType < BaseType
      graphql_name 'GroupDataTransfer'

      authorize_granular_token parent_authorizes: :read_usage_quotas

      authorize
    end
  end
end

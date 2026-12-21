# frozen_string_literal: true

module Doorkeeper # rubocop:disable Gitlab/BoundedContexts -- Override from a gem
  module DeviceAuthorizationGrant
    class DeviceGrant < ApplicationRecord
      include Doorkeeper::DeviceAuthorizationGrant::DeviceGrantMixin
      include SafelyChangeColumnDefault

      columns_changing_default :organization_id

      belongs_to :organization, class_name: 'Organizations::Organization', optional: false

      # @note Deletes across organizations: the owner ID bounds the statement, and the caller's organization
      #   is not always the one the grant was approved in. Data isolation does not scope a `DELETE` today,
      #   which the documentation lists as a known issue, so the intent is stated here.
      # @see https://docs.gitlab.com/development/organization/query_scoping/
      def self.delete_approved_by(user)
        across_organizations { approved_by(user).delete_all }
      end

      # @note Counts across organizations, as {.delete_approved_by} deletes. Without this, a caller in
      #   another isolated organization would count none.
      def self.count_approved_by(user)
        across_organizations { approved_by(user).count }
      end

      def self.across_organizations(&)
        ::Gitlab::Database::DataIsolation::ScopeHelper.without_data_isolation(&)
      end
      private_class_method :across_organizations

      # @note A pending grant has no owner, so a user without an ID would match the pending grants of
      #   every user.
      def self.approved_by(user)
        raise ArgumentError, 'user must be a persisted User' unless user.is_a?(::User) && user.persisted?

        where(resource_owner_id: user.id)
      end
      private_class_method :approved_by
    end
  end
end

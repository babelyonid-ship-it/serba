# frozen_string_literal: true

module Gitlab
  module Organizations
    class Isolation
      QUERY_SCOPING_ALLOWED_KEY = :gitlab_organizations_query_scoping_allowed

      # @note Scoping is allowed inside the block, not guaranteed: .enabled? also
      #   requires the data context to resolve to an isolated organization.
      def self.allow_query_scoping
        previous = Thread.current[QUERY_SCOPING_ALLOWED_KEY]
        Thread.current[QUERY_SCOPING_ALLOWED_KEY] = true
        yield
      ensure
        Thread.current[QUERY_SCOPING_ALLOWED_KEY] = previous
      end

      def self.query_scoping_allowed?
        Thread.current[QUERY_SCOPING_ALLOWED_KEY] == true
      end

      def self.enabled?
        return false if Gitlab::Database::DataIsolation::Context.disabled?

        enabled_ignoring_context?
      end

      # Only for callers that run inside without_data_isolation and still need the
      # isolation state, such as the Arel strategy building its sharding subquery.
      # Everything that scopes a query wants .enabled? instead.
      def self.enabled_ignoring_context?
        query_scoping_allowed? && !isolated_organization.nil?
      end

      # @note Queries are scoped to this organization.
      def self.isolated_organization
        data_context = ::Current.data_context
        return unless data_context

        # Resolving the data context runs queries. Scoping them would re-enter this method.
        Gitlab::Database::DataIsolation::ScopeHelper.without_data_isolation do
          data_context.context if data_context.type == :organization
        end
      end

      def self.scoped_organization_id
        isolated_organization.id if enabled?
      end
    end
  end
end

# frozen_string_literal: true

module Repositories
  # GraphQL counterpart of the CheckRepositoryReadRateLimit controller concern.
  # Call before any Gitaly read so the check runs ahead of the expensive lookup.
  #
  module ReadRateLimitable
    private

    def check_repository_read_rate_limit!(project)
      if current_user
        check_repository_read_limit!(:repository_read, scope: { user: current_user })
      else
        check_unauthenticated_repository_read_rate_limit!(project.root_ancestor)
      end
    end

    def check_unauthenticated_repository_read_rate_limit!(root_namespace)
      ip = repository_read_client_ip

      # Skip the per-IP key when no IP is available; keying on a blank value
      # would collapse every anonymous caller into one bucket.
      #
      check_repository_read_limit!(:repository_read_unauthenticated, scope: { ip: ip }) if ip

      check_repository_read_limit!(:repository_read_unauthenticated_namespace, scope: { namespace: root_namespace })
    end

    def check_repository_read_limit!(key, scope:)
      return unless repository_read_throttled?(key, scope: scope)

      raise_resource_not_available_error!(::Gitlab::ApplicationRateLimiter.throttled_error_message)
    end

    def repository_read_throttled?(key, scope:)
      request = context[:request]

      if request
        ::Gitlab::ApplicationRateLimiter.throttled_request?(request, current_user, key, scope: scope)
      else
        ::Gitlab::ApplicationRateLimiter.throttled?(key, scope: scope)
      end
    end

    def repository_read_client_ip
      context[:request]&.ip.presence || ::Gitlab::IpAddressState.current.presence
    end
  end
end

# frozen_string_literal: true

module Govern
  # Entry point to the policy-platform gRPC service
  # (https://gitlab.com/gitlab-org/primitives/policy-platform), which stores
  # and compiles Policy Store policies.
  module PolicyPlatform
    # The UUID that ends a policy's resource name.
    POLICY_ID_REGEX = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/

    Error = Class.new(StandardError)
    NotConfigured = Class.new(Error)
    NotFound = Class.new(Error)
    AlreadyExists = Class.new(Error)
    Conflict = Class.new(Error)
    PermissionDenied = Class.new(Error)
    Unavailable = Class.new(Error)
    # Its message can carry service internals, so it is for logs, not for users.
    EngineError = Class.new(Error)

    class ValidationError < Error
      attr_reader :field_violations

      def initialize(message = nil, field_violations: [])
        super(message)
        @field_violations = field_violations
      end
    end

    class << self
      def enabled?
        config.enabled
      end

      # @note The actor is the instance because platform policies belong to an
      #   organization: a narrower actor would split one organization across two stores.
      def serving?
        ::Feature.enabled?(:policy_store_on_policy_platform, :instance, type: :wip)
      end

      # @note The gem-backed store needs no platform, so the platform has to be
      #   configured only once it is the one serving.
      def available?
        !serving? || enabled?
      end

      def address
        config.address
      end

      def secure?
        config['secure'] != false
      end

      # @note GLAZ names the platform by URI, so the scheme carries the TLS setting.
      def endpoint
        "#{secure? ? 'https' : 'http'}://#{address}"
      end

      # @note Without a user the client reads as the organization's admin bot and cannot write.
      def client(organization, user: nil)
        Client.new(organization: organization, user: user)
      end

      def policy_name(organization, id)
        "organizations/#{organization.uuid}/policies/#{id}"
      end

      # @note When tenants share the organization, policy-platform lists none of its
      #   organization-wide policies, so an unfiltered listing returns nothing (S02).
      def shared_organization?(organization)
        organization.default? && ::Gitlab::Saas.feature_available?(:policy_store_default_organization_isolation)
      end

      private

      def config
        Gitlab.config.policy_platform
      end
    end
  end
end

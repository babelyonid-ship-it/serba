# frozen_string_literal: true

require 'google/protobuf/well_known_types'
require 'google/rpc/error_details_pb'

module Govern
  module PolicyPlatform
    # gRPC client for the policy-platform PolicyService.
    # Every call runs within one organization and carries a JWT that Token mints
    # for that call (ADR 002): for the acting user, or for the organization's admin bot.
    class Client
      Budget = Data.define(:attempts, :timeout_seconds)

      # A web request holds a Puma thread while it waits, so all of its reads share one
      # deadline and each gets a single attempt with whatever time is left.
      WEB_REQUEST_READ_SECONDS = 5
      WEB_REQUEST_DEADLINE_KEY = :govern_policy_platform_read_deadline
      BACKGROUND_READ_BUDGET = Budget.new(attempts: 3, timeout_seconds: 10)
      # A write's first attempt may already have applied, so writes never retry.
      WRITE_BUDGET = Budget.new(attempts: 1, timeout_seconds: 10)
      RETRY_BASE_INTERVAL = 0.1
      RETRIABLE_ERRORS = [::GRPC::Unavailable, ::GRPC::DeadlineExceeded].freeze
      # A later read can pass, so background work tries again. A write keeps the status, which
      # can name a request that is too large.
      TEMPORARY_READ_ERRORS = [::GRPC::Internal, ::GRPC::Unknown, ::GRPC::ResourceExhausted].freeze

      # S02 ends a page before 4 MiB; the headroom covers the response framing.
      MAX_RECEIVE_MESSAGE_BYTES = 5.megabytes
      # The S01 server refuses requests over 1 MiB, so an oversized one fails here without a round trip.
      MAX_SEND_MESSAGE_BYTES = 1.megabyte
      CHANNEL_ARGS = {
        'grpc.max_receive_message_length' => MAX_RECEIVE_MESSAGE_BYTES,
        'grpc.max_send_message_length' => MAX_SEND_MESSAGE_BYTES
      }.freeze

      # TODO: replace with Labkit::Fields::GRPC_METHOD after the gitlab-labkit 5.19.0 bump.
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/647463
      GRPC_METHOD_FIELD = 'grpc.method'

      V1 = ::Gitlab::PolicyPlatform::V1
      STUBS = Concurrent::Map.new
      LOGGED_INSECURE_ADDRESSES = Concurrent::Set.new

      def self.reset_stubs!
        STUBS.clear
      end

      def initialize(organization:, user: nil)
        @organization = organization
        @user = user
      end

      # @note protobuf type-checks eagerly, so every request is built under `build_request`,
      #   which reports a mis-typed attribute as the caller's fault rather than the service's,
      #   and before `call`, so an invalid request never costs a token. The request_id lets
      #   the service replay rather than duplicate a resent create.
      def create_policy(attributes, request_id: SecureRandom.uuid)
        request = build_request do
          V1::CreatePolicyRequest.new(parent: parent, policy: Policy.to_message(attributes), request_id: request_id)
        end

        policy_from(call(:write, :create_policy) { |options| policy_stub.create_policy(request, **options) })
      end

      def find_policy(name)
        request = build_request { V1::GetPolicyRequest.new(name: name) }

        policy_from(call(:read, :get_policy) { |options| policy_stub.get_policy(request, **options) })
      end

      # @note Empty owner_namespace_ids lists every policy of the organization, or none in a
      #   shared one (S02). Empty lifecycle_states means active and disabled.
      def list_policies(
        owner_namespace_ids: [], trigger_keys: [], lifecycle_states: [], page_size: nil, page_token: nil
      )
        request = build_request do
          V1::ListPoliciesRequest.new(
            parent: parent,
            filter: V1::PolicyFilter.new(
              owner_namespace_ids: Array.wrap(owner_namespace_ids),
              trigger_keys: Array.wrap(trigger_keys),
              lifecycle_states: Array.wrap(lifecycle_states)
                .map { |state| Protobuf.enum(state, Policy::LIFECYCLE_STATE_PREFIX) }
            ),
            page_size: page_size.to_i,
            page_token: page_token.to_s
          )
        end

        response = call(:read, :list_policies) { |options| policy_stub.list_policies(request, **options) }

        read_response do
          Page.new(
            items: response.policies.map { |policy| Policy.from_message(policy) },
            next_page_token: response.next_page_token.presence
          )
        end
      end

      private

      attr_reader :organization, :user

      # @note ADR 003 names the organization by its UUID, which is also the
      #   token's gitlab.origin_id, so the service can match the two.
      def parent
        "organizations/#{organization.uuid}"
      end

      # @note Each attempt carries a fresh token and its own deadline. The deadline is
      #   set before the token is minted, so minting counts against the budget.
      def call(access, rpc)
        raise NotConfigured, 'policy_platform is not enabled in gitlab.yml' unless PolicyPlatform.enabled?
        raise ArgumentError, 'a policy-platform write needs a user' if access == :write && user.nil?

        budget = access == :read ? read_budget : WRITE_BUDGET

        log_failure(rpc) do
          Retriable.retriable(on: RETRIABLE_ERRORS, tries: budget.attempts, base_interval: RETRY_BASE_INTERVAL) do
            deadline = Time.now.utc + budget.timeout_seconds

            yield metadata: { 'authorization' => "Bearer #{token}" }, deadline: deadline
          end
        end
      rescue ::GRPC::InvalidArgument => e
        raise validation_error(e)
      rescue ::GRPC::NotFound => e
        raise NotFound, e.details
      rescue ::GRPC::AlreadyExists => e
        raise AlreadyExists, e.details
      rescue ::GRPC::Aborted => e
        raise Conflict, e.details
      rescue ::GRPC::PermissionDenied => e
        raise PermissionDenied, e.details
      rescue *RETRIABLE_ERRORS
        # gRPC's details for a failed connection name the resolved address, so they stay in the cause.
        raise Unavailable, 'policy-platform is unavailable'
      rescue ::GRPC::BadStatus => e
        if access == :read && TEMPORARY_READ_ERRORS.include?(e.class)
          raise Unavailable, 'policy-platform is unavailable'
        end

        raise EngineError, "#{e.class.name.demodulize}: #{e.details}"
      end

      # @note The domain errors drop the gRPC status, so it is logged here.
      #   The duration covers every attempt.
      def log_failure(rpc)
        started_at = ::Gitlab::Metrics::System.monotonic_time

        yield
      rescue ::GRPC::BadStatus => e
        Gitlab::AppJsonLogger.info(
          event: 'govern_policy_platform_call_failed',
          feature_category: :security_policy_management,
          GRPC_METHOD_FIELD => rpc.to_s.camelize,
          Labkit::Fields::CLASS_NAME => self.class.name,
          Labkit::Fields::ERROR_TYPE => e.class.name,
          Labkit::Fields::DURATION_S => (::Gitlab::Metrics::System.monotonic_time - started_at).round(6),
          Labkit::Fields::GL_ORGANIZATION_ID => organization.id
        )

        raise
      end

      def build_request
        yield
      rescue ::Google::Protobuf::TypeError, RangeError => e
        raise ValidationError, e.message
      end

      # @note ViolationDetail already maps unreadable JSON to EngineError.
      def read_response
        yield
      rescue ::Google::Protobuf::TypeError, RangeError => e
        raise EngineError, "policy-platform returned an unreadable response: #{e.message}"
      end

      def policy_from(response)
        read_response { Policy.from_message(response.policy) }
      end

      def read_budget
        return BACKGROUND_READ_BUDGET unless ::Gitlab::Runtime.puma?

        deadline = ::Gitlab::SafeRequestStore.fetch(WEB_REQUEST_DEADLINE_KEY) do
          Time.now.utc + WEB_REQUEST_READ_SECONDS
        end
        remaining = deadline - Time.now.utc
        raise Unavailable, 'the request spent its policy-platform read time' unless remaining > 0

        Budget.new(attempts: 1, timeout_seconds: remaining)
      end

      def validation_error(error)
        violations = Array(error.to_rpc_status&.details)
          .filter_map { |detail| detail.unpack(::Google::Rpc::BadRequest) }
          .flat_map(&:field_violations)
          .map { |violation| { field: violation.field, description: violation.description } }

        return ValidationError.new(error.details) if violations.empty?

        message = violations.map { |violation| "#{violation[:field]}: #{violation[:description]}" }.join('; ')
        ValidationError.new(message, field_violations: violations)
      rescue ::Google::Protobuf::ParseError
        ValidationError.new(error.details)
      end

      # @note A user's token covers every PolicyService RPC. Without a user, reads use
      #   the admin bot's read token (S02 "Callers"). Token's refusals propagate: they are
      #   the caller's fault, like a write without a user.
      def token
        ensure_signing_key!

        return Token.for_user(user, organization: organization) if user

        Token.for_fetch(organization: organization)
      end

      # @note A missing signing key is a deployment fault the caller cannot fix by retrying.
      #   The loader signals it with a bare RuntimeError and caches a key once found.
      def ensure_signing_key!
        ::CloudConnector::CachingKeyLoader.private_jwk
      rescue RuntimeError => e
        raise unless e.instance_of?(RuntimeError)

        raise NotConfigured, "could not mint a policy-platform token: #{e.message}"
      end

      def policy_stub
        stub(V1::PolicyService::Stub)
      end

      # @note Stubs are process-wide: one channel per service, shared across
      #   organizations, since the organization travels in per-call metadata.
      def stub(stub_class)
        STUBS.compute_if_absent(stub_class) do
          stub_class.new(
            PolicyPlatform.address,
            channel_credentials,
            channel_args: CHANNEL_ARGS,
            interceptors: [Labkit::Correlation::GRPC::ClientInterceptor.instance]
          )
        end
      end

      def channel_credentials
        if PolicyPlatform.secure?
          return ::GRPC::Core::ChannelCredentials.new(::Gitlab::X509::Certificate.ca_certs_bundle)
        end

        log_insecure_channel

        :this_channel_is_insecure
      end

      def log_insecure_channel
        return unless LOGGED_INSECURE_ADDRESSES.add?(PolicyPlatform.address)

        Gitlab::AppLogger.info(
          message: 'Using an insecure policy-platform gRPC channel',
          Labkit::Fields::CLASS_NAME => self.class.name,
          address: PolicyPlatform.address
        )
      end
    end
  end
end

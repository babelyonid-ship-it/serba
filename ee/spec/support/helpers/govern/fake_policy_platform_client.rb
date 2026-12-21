# frozen_string_literal: true

module Govern
  # In-memory stand-in for Govern::PolicyPlatform::Client with the same public
  # API. It follows policy-platform's S02 semantics: minted resource names,
  # version and etag, request_id replay, cursor paging, shared
  # organizations and unknown trigger keys. It stores the messages the real
  # client would send, so attribute conversion runs exactly as on the wire. It
  # does not compile Rego.
  #
  # Organizations are not shared unless an example shares one, although the
  # service treats every organization as shared while it is not configured.
  class FakePolicyPlatformClient
    Platform = ::Govern::PolicyPlatform
    Vocabulary = Platform::Vocabulary

    DELETED = :LIFECYCLE_STATE_DELETED
    LISTED_BY_DEFAULT = [Vocabulary::LIFECYCLE_STATE_ACTIVE, Vocabulary::LIFECYCLE_STATE_DISABLED].freeze

    Store = Struct.new(:policies, :requests, :shared_organization_uuids) do
      def initialize
        super({}, {}, Set.new)
      end
    end

    class << self
      def store
        @store ||= Store.new
      end

      def reset!
        @store = nil
      end
    end

    # The store is process-wide, so no example sees another's policies or request ids.
    RSpec.configure do |config|
      config.after { Govern::FakePolicyPlatformClient.reset! }
    end

    # One caller's view of a pinned fake. Stubs on the fake still apply, while the user,
    # and so the write check, stays with the caller that built it.
    Pinned = Struct.new(:client, :user) do
      delegate :organization, :find_policy, :list_policies, to: :client

      def create_policy(...)
        raise ArgumentError, 'a policy-platform write needs a user' if user.nil?

        client.create_policy(...)
      end
    end

    attr_reader :organization, :user

    def initialize(organization:, user: nil)
      @organization = organization
      @user = user
    end

    def create_policy(attributes, request_id: SecureRandom.uuid)
      require_user!

      convert do
        request = Platform::Policy.to_message(attributes)
        check_shared_owner!(request)
        replayed = replay(request_id, request)
        next replayed if replayed

        policy = request.dup
        policy.name = "#{parent}/policies/#{SecureRandom.uuid_v7}"
        policy.mode = :MODE_WARN if policy.mode == :MODE_UNSPECIFIED
        policy.lifecycle_state = :LIFECYCLE_STATE_ACTIVE if policy.lifecycle_state == :LIFECYCLE_STATE_UNSPECIFIED
        policy.create_time = policy.update_time = now
        bump_version(policy, 1)

        validate!(policy)
        store.requests[[parent, request_id]] = [request, policy.name]
        store.policies[policy.name] = policy
      end
    end

    def find_policy(name)
      Platform::Policy.from_message(live!(name))
    end

    def list_policies(
      owner_namespace_ids: [], trigger_keys: [], lifecycle_states: [], page_size: nil, page_token: nil
    )
      owner_namespace_ids = Array.wrap(owner_namespace_ids)
      trigger_keys = Array.wrap(trigger_keys)
      lifecycle_states = Array.wrap(lifecycle_states)
      too_many_owners = owner_namespace_ids.size > Platform::Limits::MAX_OWNER_NAMESPACE_IDS
      raise Platform::ValidationError, 'filter.owner_namespace_ids: too many' if too_many_owners

      unknown_triggers = trigger_keys - Vocabulary::Triggers::TYPES
      if unknown_triggers.any?
        raise Platform::ValidationError, "filter.trigger_keys: unknown #{unknown_triggers.join(', ')}"
      end

      states = lifecycle_states.map(&:to_s)
      unknown_states = states - Vocabulary::LIFECYCLE_STATES
      if unknown_states.any?
        raise Platform::ValidationError, "filter.lifecycle_states: unknown #{unknown_states.join(', ')}"
      end

      return Platform::Page.new(items: [], next_page_token: nil) if shared? && owner_namespace_ids.empty?

      after = decode_page_token(page_token)
      matching = filtered_policies(owner_namespace_ids, trigger_keys, states.presence || LISTED_BY_DEFAULT)
        .sort_by(&:name)
        .select { |policy| after.nil? || policy.name > after }

      items = matching.first(page_limit(page_size))
      next_page_token = Base64.urlsafe_encode64(items.last.name) if matching.size > items.size

      Platform::Page.new(
        items: items.map { |policy| Platform::Policy.from_message(policy) },
        next_page_token: next_page_token
      )
    end

    private

    delegate :store, to: :class

    # @note Matches Client#call, so a spec cannot pass with a write the real client refuses.
    def require_user!
      raise ArgumentError, 'a policy-platform write needs a user' if user.nil?
    end

    def parent
      "organizations/#{organization.uuid}"
    end

    def convert
      Platform::Policy.from_message(yield)
    rescue ::Google::Protobuf::TypeError, RangeError => e
      raise Platform::ValidationError, e.message
    end

    def decode_page_token(page_token)
      Base64.urlsafe_decode64(page_token) if page_token.present?
    rescue ArgumentError
      raise Platform::ValidationError, 'page_token: invalid'
    end

    def replay(request_id, request)
      stored_request, name = store.requests[[parent, request_id]]
      return unless stored_request

      policy = store.policies[name]
      if stored_request != request || policy.lifecycle_state == DELETED
        raise Platform::AlreadyExists, "request_id #{request_id} was already used"
      end

      policy
    end

    def shared?
      store.shared_organization_uuids.include?(organization.uuid)
    end

    def check_shared_owner!(policy)
      return unless shared? && owner_of(policy).nil?

      raise Platform::ValidationError, 'policy.owner_namespace_id: required in a shared organization'
    end

    def validate!(policy)
      raise Platform::ValidationError, 'policy.display_name: is required' if policy.display_name.blank?

      if Vocabulary::Triggers::TYPES.exclude?(policy.trigger_key)
        raise Platform::ValidationError, "policy.trigger_key: unknown #{policy.trigger_key.inspect}"
      end

      if owner_of(policy) && Vocabulary::Triggers::NAMESPACE_SCOPED_TYPES.exclude?(policy.trigger_key)
        raise Platform::ValidationError, 'policy.owner_namespace_id: trigger is not namespace scoped'
      end

      duplicate = organization_policies.any? do |other|
        other.name != policy.name && other.lifecycle_state != DELETED &&
          owner_of(other) == owner_of(policy) && other.display_name == policy.display_name
      end

      raise Platform::AlreadyExists, 'policy.display_name: already taken' if duplicate
    end

    def live!(name)
      policy = store.policies[name]
      hidden = policy.nil? || !in_organization?(policy) || policy.lifecycle_state == DELETED ||
        (shared? && owner_of(policy).nil?)
      raise Platform::NotFound, "#{name} not found" if hidden

      policy
    end

    def filtered_policies(owner_namespace_ids, trigger_keys, states)
      organization_policies.select do |policy|
        states.include?(wire_lifecycle_state(policy)) &&
          (trigger_keys.empty? || trigger_keys.include?(policy.trigger_key)) &&
          (owner_namespace_ids.empty? || owned_by_any?(policy, owner_namespace_ids))
      end
    end

    def page_limit(page_size)
      raise Platform::ValidationError, 'page_size: must not be negative' if page_size.to_i < 0
      return Platform::Limits::DEFAULT_PAGE_SIZE if page_size.to_i == 0

      [page_size.to_i, Platform::Limits::MAX_PAGE_SIZE].min
    end

    def organization_policies
      store.policies.values.select { |policy| in_organization?(policy) }
    end

    def in_organization?(policy)
      policy.name.start_with?("#{parent}/")
    end

    def owned_by_any?(policy, namespace_ids)
      return !shared? if owner_of(policy).nil?

      namespace_ids.include?(owner_of(policy))
    end

    def owner_of(policy)
      policy.owner_namespace_id if policy.has_owner_namespace_id?
    end

    def wire_lifecycle_state(policy)
      Platform::Protobuf.wire(policy.lifecycle_state, Platform::Policy::LIFECYCLE_STATE_PREFIX)
    end

    def bump_version(policy, version)
      policy.version = version
      policy.etag = version.to_s
    end

    def now
      time = Time.current

      ::Google::Protobuf::Timestamp.new(seconds: time.to_i, nanos: time.nsec)
    end
  end
end

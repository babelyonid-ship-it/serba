# frozen_string_literal: true

module Govern
  module PolicyPlatformHelpers
    def stub_policy_platform
      ::Govern::FakePolicyPlatformClient.reset!

      allow(::Govern::PolicyPlatform).to receive(:client) do |organization, user: nil|
        policy_platform_client(organization, user: user)
      end
      allow(::Govern::PolicyPlatform).to receive(:enabled?).and_return(true)
    end

    # @note Spec setup writes as a stand-in user, since a write without one is refused.
    #   Services still get their own user, or none, through stub_policy_platform.
    def policy_platform_client(organization, user: build_stubbed(:user))
      ::Govern::FakePolicyPlatformClient.new(organization: organization, user: user)
    end

    def policy_platform_store
      ::Govern::FakePolicyPlatformClient.store
    end

    def share_policy_platform_organization!(organization)
      policy_platform_store.shared_organization_uuids << organization.uuid
    end

    # @note Pins PolicyPlatform.client to one fake, so an example can stub a single call.
    #   The block seeds with the stand-in user. Each caller gets its own view of the fake
    #   with its own user, so a write without one fails as on the real client.
    def stub_policy_platform_client_for(organization, user: build_stubbed(:user))
      policy_platform_client(organization, user: user).tap do |client|
        yield client if block_given?

        allow(::Govern::PolicyPlatform).to receive(:client) do |_organization, user: nil|
          ::Govern::FakePolicyPlatformClient::Pinned.new(client, user)
        end
      end
    end
  end
end

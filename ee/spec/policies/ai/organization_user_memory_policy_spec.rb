# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::OrganizationUserMemoryPolicy, feature_category: :duo_agent_platform do
  include PolicyHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:other_user) { create(:user) }
  let_it_be(:organization) { create(:organization) }
  let_it_be(:memory) { create(:organization_ai_user_memory, user: user, organization: organization) }

  subject { described_class.new(policy_user, memory) }

  context 'when the user owns the memory' do
    let(:policy_user) { user }

    it { expect_allowed(:read_ai_user_memory) }
  end

  context 'when a different user accesses the memory' do
    let(:policy_user) { other_user }

    it { expect_disallowed(:read_ai_user_memory) }
  end

  context 'when a composite identity service account accesses the memory', :request_store do
    let_it_be(:service_account) { create(:user, :service_account, composite_identity_enforced: true) }
    let_it_be(:service_account_without_access) { create(:user, :service_account, composite_identity_enforced: true) }

    let(:policy_user) { service_account }

    before_all do
      create(:organization_user, organization: organization, user: service_account)
    end

    context 'when it acts for the memory owner' do
      before do
        ::Gitlab::Auth::Identity.new(policy_user).link!(user)
      end

      it { expect_allowed(:read_ai_user_memory) }

      context 'when it does not belong to the organization' do
        let(:policy_user) { service_account_without_access }

        it { expect_disallowed(:read_ai_user_memory) }
      end
    end

    context 'when it acts for another user' do
      before do
        ::Gitlab::Auth::Identity.new(service_account).link!(other_user)
      end

      it { expect_disallowed(:read_ai_user_memory) }
    end

    context 'when it acts for no user' do
      it { expect_disallowed(:read_ai_user_memory) }
    end
  end

  context 'when a service account without composite identity accesses the memory' do
    let(:policy_user) { create(:user, :service_account) }

    it { expect_disallowed(:read_ai_user_memory) }
  end

  context 'when a user who is not a service account acts for the memory owner', :request_store do
    let(:policy_user) { create(:user) }

    before do
      policy_user.composite_identity_enforced!
      ::Gitlab::Auth::Identity.new(policy_user).link!(user)
    end

    it { expect_disallowed(:read_ai_user_memory) }
  end

  context 'when the user is anonymous' do
    let(:policy_user) { nil }

    it { expect_disallowed(:read_ai_user_memory) }
  end
end

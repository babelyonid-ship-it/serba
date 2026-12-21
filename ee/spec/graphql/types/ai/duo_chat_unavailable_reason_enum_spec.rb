# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::Ai::DuoChatUnavailableReasonEnum, feature_category: :duo_chat do
  it { expect(described_class.graphql_name).to eq('AiDuoChatUnavailableReason') }

  it 'exposes all the values' do
    expect(described_class.values.keys).to contain_exactly(
      'NONE',
      'DUO_TURNED_OFF',
      'IDENTITY_VERIFICATION_REQUIRED',
      'SUBSCRIPTION_EXPIRED',
      'DEFAULT_NAMESPACE_MISSING',
      'TRIAL_EXPIRED',
      'TRIAL_PENDING',
      'ACCESS_DENIED'
    )
  end
end

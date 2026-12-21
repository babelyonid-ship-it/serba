# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['GovernPolicyLifecycleStateFilter'], feature_category: :security_policy_management do
  it 'offers every policy store lifecycle state and all of them' do
    expect(described_class.values.transform_values(&:value)).to eq(
      'ACTIVE' => 'active',
      'DISABLED' => 'disabled',
      'ALL' => 'all'
    )
  end
end

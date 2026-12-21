# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::Security::DependencyFirewallStatusEnum, feature_category: :dependency_firewall do
  specify { expect(described_class.graphql_name).to eq('DependencyFirewallStatus') }

  it 'exposes the off and on statuses' do
    expect(described_class.values.keys).to contain_exactly('OFF', 'ON')
  end
end

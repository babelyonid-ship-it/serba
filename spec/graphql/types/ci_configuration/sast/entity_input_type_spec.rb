# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ::Types::CiConfiguration::Sast::EntityInputType, feature_category: :static_application_security_testing do
  it { expect(described_class.graphql_name).to eq('SastCiConfigurationEntityInput') }

  it { expect(described_class.arguments.keys).to match_array(%w[field defaultValue value]) }
end

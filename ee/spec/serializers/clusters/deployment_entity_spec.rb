# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Clusters::DeploymentEntity, feature_category: :deployment_management do
  let(:deployment) { build_stubbed(:deployment) }

  subject(:json) { described_class.new(deployment).as_json }

  it 'exposes id' do
    expect(json).to include(:id)
  end

  it 'exposes iid' do
    expect(json).to include(:iid)
  end

  it 'exposes deployable name' do
    expect(json).to include(:deployable)
    expect(json[:deployable]).to include(:name)
  end
end

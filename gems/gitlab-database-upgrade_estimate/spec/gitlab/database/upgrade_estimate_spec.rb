# frozen_string_literal: true

RSpec.describe Gitlab::Database::UpgradeEstimate do
  it "has a version number" do
    expect(described_class::VERSION).to match(/\A\d+\.\d+\.\d+\z/)
  end
end

# frozen_string_literal: true

require "spec_helper"

RSpec.describe Gitlab::PolicyStore::UpdateResult do
  describe "#changed_attribute_names" do
    it "is a frozen copy, so changing the list it was built with does not reach it", :aggregate_failures do
      names = [:name]
      result = described_class.new(policy: nil, changed_attribute_names: names)

      names << :mode

      expect(result.changed_attribute_names).to eq([:name])
      expect(result.changed_attribute_names).to be_frozen
    end
  end
end

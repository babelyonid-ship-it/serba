# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Graphql::Subscriptions::CoalescePolicy, feature_category: :api do
  describe '.new' do
    it 'rejects a window that is not a positive duration', :aggregate_failures do
      expect { described_class.new(0) }.to raise_error(ArgumentError)
      expect { described_class.new(-1.second) }.to raise_error(ArgumentError)
      expect { described_class.new('1') }.to raise_error(ArgumentError)
    end

    it 'keeps the window' do
      expect(described_class.new(2.seconds).window).to eq(2.seconds)
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::ActionCable::DataContextCallback, feature_category: :organization do
  describe '.wrapper' do
    let(:data_context) { Gitlab::Current::DataContext.new }
    let(:connection) { instance_double(ApplicationCable::Connection, data_context: data_context) }

    it 'sets the data context of the connection in the inner block' do
      inner_data_context = nil

      instance_exec(nil, -> { inner_data_context = Current.data_context }, &described_class.wrapper)

      expect(inner_data_context).to eq(data_context)
    end

    it 'does not leave an application context behind' do
      expect { instance_exec(nil, -> {}, &described_class.wrapper) }
        .not_to change { Thread.current[:labkit_contexts]&.size }
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Embedding::ApplicationRecord, feature_category: :database do
  describe '.model_name' do
    subject(:model_name) { described_class.model_name }

    it 'removes the prefix' do
      expect(model_name.collection).to eq 'application_records'
    end
  end
end

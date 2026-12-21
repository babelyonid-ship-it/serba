# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ci::HasVariableKey, :aggregate_failures, feature_category: :pipeline_composition do
  let(:error_message) { "can contain only letters, digits and '_'." }

  shared_examples 'a model with a variable key' do
    it 'is invalid without a key' do
      variable.key = nil

      expect(variable).not_to be_valid
      expect(variable.errors[:key]).to include("can't be blank")
    end

    it 'accepts a key of the maximum length' do
      variable.key = 'a' * 255

      variable.valid?
      expect(variable.errors[:key]).to be_empty
    end

    it 'rejects a key over the maximum length' do
      variable.key = 'a' * 256

      expect(variable).not_to be_valid
      expect(variable.errors[:key]).to include(a_string_matching(/too long/))
    end

    it 'accepts letters, digits and underscores' do
      variable.key = 'A_b9'

      variable.valid?
      expect(variable.errors[:key]).to be_empty
    end

    ['a-b', 'a b', 'a.b'].each do |invalid_key|
      it "rejects #{invalid_key.inspect}" do
        variable.key = invalid_key

        expect(variable).not_to be_valid
        expect(variable.errors[:key]).to include(error_message)
      end
    end

    it 'strips surrounding whitespace from the key' do
      variable.key = "  MY_VAR \n"

      expect(variable.key).to eq('MY_VAR')
    end
  end

  context 'with an ActiveRecord model' do
    let(:variable) { build(:ci_variable) }

    it_behaves_like 'a model with a variable key'
  end

  context 'with an ActiveModel model' do
    let(:variable) { Ci::PipelineVariableItem.new(pipeline: build_stubbed(:ci_pipeline), key: 'KEY', value: 'value') }

    it_behaves_like 'a model with a variable key'
  end
end

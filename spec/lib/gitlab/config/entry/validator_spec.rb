# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::Config::Entry::Validator, feature_category: :pipeline_composition do
  let(:validator) { Class.new(described_class) }
  let(:validator_instance) { validator.new(node) }
  let(:node_class) { Class.new(Gitlab::Config::Entry::Node) { attr_accessor :test_attribute } }
  let(:node) { node_class.new(nil) }

  before do
    allow(node).to receive_messages(key: 'node', ancestors: [])
  end

  describe 'delegated validator' do
    before do
      validator.class_eval do
        validates :test_attribute, presence: true
      end
    end

    context 'when node is valid' do
      before do
        allow(node).to receive(:test_attribute).and_return('valid value')
      end

      it 'validates attribute in node' do
        expect(node).to receive(:test_attribute)
        expect(validator_instance).to be_valid
      end

      it 'returns no errors' do
        validator_instance.validate

        expect(validator_instance.messages).to be_empty
      end
    end

    context 'when node is invalid' do
      before do
        allow(node).to receive(:test_attribute).and_return(nil)
      end

      it 'validates attribute in node' do
        expect(node).to receive(:test_attribute)
        expect(validator_instance).to be_invalid
      end

      it 'returns errors' do
        validator_instance.validate

        expect(validator_instance.messages)
          .to include(/test attribute can't be blank/)
      end
    end
  end

  describe '.composed_validations?' do
    it 'is false without a composed validation' do
      validator.class_eval do
        validates :test_attribute, presence: true
        validate(on: :new) { nil }
      end

      expect(validator.composed_validations?).to be(false)
    end

    it 'is true with a validate block on composed' do
      validator.class_eval do
        validate(on: :composed) { nil }
      end

      expect(validator.composed_validations?).to be(true)
    end

    it 'is true with validates on composed' do
      validator.class_eval do
        validates :test_attribute, presence: true, on: %i[new composed]
      end

      expect(validator.composed_validations?).to be(true)
    end
  end
end

# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::Ci::Config::Interpolation::Functions::Slugify, feature_category: :pipeline_composition do
  subject(:function) { described_class.new('slugify', nil) }

  describe '#execute' do
    subject(:execute) { function.execute(input_value) }

    context 'when the input is a string' do
      let(:input_value) { 'Feature/My Branch_Name' }

      it 'returns the slug', :aggregate_failures do
        expect(execute).to eq('feature-my-branch-name')
        expect(function).to be_valid
      end
    end

    context 'when the input has dots' do
      let(:input_value) { 'Release/v1.2 - RC1' }

      it 'replaces them with hyphens' do
        expect(execute).to eq('release-v1-2---rc1')
      end
    end

    context 'when the input has leading and trailing separators' do
      let(:input_value) { '--Hello World!--' }

      it 'strips them' do
        expect(execute).to eq('hello-world')
      end
    end

    context 'when the input is longer than 63 characters' do
      let(:input_value) { 'a' * 100 }

      it 'truncates the slug to 63 characters' do
        expect(execute).to eq('a' * 63)
      end
    end

    context 'when the input has a separator at the 63-character limit' do
      let(:input_value) { "#{'a' * 62}/b" }

      it 'strips the trailing hyphen left after truncation' do
        expect(execute).to eq('a' * 62)
      end
    end

    context 'when the input has no letters or digits' do
      let(:input_value) { '///' }

      it 'returns an empty string' do
        expect(execute).to eq('')
      end
    end

    context 'when the input is not a string' do
      let(:input_value) { 100 }

      it 'returns an error', :aggregate_failures do
        expect(execute).to be_nil
        expect(function).not_to be_valid
        expect(function.errors).to contain_exactly(
          'error in `slugify` function: invalid input type: slugify can only be used with string inputs'
        )
      end
    end
  end

  describe '.matches?' do
    it 'matches exactly the slugify function with no arguments', :aggregate_failures do
      expect(described_class.matches?('slugify')).to be_truthy
      expect(described_class.matches?('slugify()')).to be_falsey
      expect(described_class.matches?('slugify(1)')).to be_falsey
      expect(described_class.matches?('unknown')).to be_falsey
    end
  end
end

# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Ci::Inputs::DefaultInterpolator, feature_category: :pipeline_composition do
  subject(:interpolator) { described_class.new(value, current_inputs) }

  let(:value) { '$[[ inputs.stage ]]-job' }
  let(:current_inputs) { { 'stage' => 'test' } }
  let(:too_large_error) { "interpolated default value exceeds the maximum size of #{10.kilobytes} bytes" }

  describe '#inputs' do
    let(:value) { '$[[ inputs.tag | default(inputs.version) ]]' }
    let(:current_inputs) { { 'tag' => '', version: '1.0', 'config' => { 'a' => { 'b' => 'c' } } } }

    it 'returns only the referenced inputs, with symbol keys' do
      expect(interpolator.inputs).to eq(tag: '', version: '1.0')
    end
  end

  describe '#interpolated_value' do
    it 'returns the interpolated value', :aggregate_failures do
      expect(interpolator.interpolated_value).to eq('test-job')
      expect(interpolator.errors).to be_empty
    end

    context 'when the value is only a reference to a non-string input' do
      let(:value) { '$[[ inputs.count ]]' }
      let(:current_inputs) { { 'count' => 3 } }

      it 'keeps the type of the referenced input' do
        expect(interpolator.interpolated_value).to eq(3)
      end
    end

    context 'when a referenced input does not exist' do
      let(:current_inputs) { {} }

      it 'returns nil and records the template error', :aggregate_failures do
        expect(interpolator.interpolated_value).to be_nil
        expect(interpolator.errors).to contain_exactly(
          a_string_matching(/\Aunable to interpolate default value `.*`: .*unknown interpolation provided: `stage`/)
        )
      end
    end

    context 'when a referenced input value is nested too deeply' do
      let(:current_inputs) { { 'stage' => { 'a' => { 'b' => 'c' } } } }

      it 'returns nil and records an error', :aggregate_failures do
        expect(interpolator.interpolated_value).to be_nil
        expect(interpolator.errors).to contain_exactly(
          "unable to interpolate default value `#{value}`: a referenced input value is nested too deeply"
        )
      end
    end

    context 'when the interpolated value is exactly at the size limit' do
      let(:value) { '$[[ inputs.stage ]]' }
      let(:current_inputs) { { 'stage' => 'x' * 10.kilobytes } }

      it 'returns the value', :aggregate_failures do
        expect(interpolator.interpolated_value).to eq('x' * 10.kilobytes)
        expect(interpolator.errors).to be_empty
      end
    end

    context 'when the referenced values exceed the size limit' do
      let(:value) { '$[[ inputs.stage ]]$[[ inputs.stage ]]' }
      let(:current_inputs) { { 'stage' => 'x' * 6.kilobytes } }

      it 'returns nil and records an error without building the value', :aggregate_failures do
        expect(Gitlab::Ci::Config::Interpolation::Template).not_to receive(:new)

        expect(interpolator.interpolated_value).to be_nil
        expect(interpolator.errors).to contain_exactly(too_large_error)
      end
    end

    context 'when the surrounding text takes the value over the size limit' do
      let(:current_inputs) { { 'stage' => 'x' * 10.kilobytes } }

      it 'returns nil and records an error', :aggregate_failures do
        expect(interpolator.interpolated_value).to be_nil
        expect(interpolator.errors).to contain_exactly(too_large_error)
      end
    end
  end
end

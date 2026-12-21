# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Metrics::Samplers::DatabaseSampler, feature_category: :database do
  subject(:sampler) { described_class.new }

  describe '#sample' do
    before do
      described_class::METRIC_DESCRIPTIONS.each_key do |metric|
        allow(sampler.metrics[metric]).to receive(:set)
      end
    end

    context 'for Geo::TrackingBase', :geo do
      let(:labels) { a_hash_including(class: 'Geo::TrackingBase', host: anything, port: anything) }

      context 'when Geo is enabled' do
        it 'samples connection pool statistics' do
          expect(sampler.metrics[:size]).to receive(:set).with(labels, a_value >= 1)
          expect(sampler.metrics[:connections]).to receive(:set).with(labels, a_value >= 0)
          expect(sampler.metrics[:busy]).to receive(:set).with(labels, a_value >= 0)
          expect(sampler.metrics[:dead]).to receive(:set).with(labels, a_value >= 0)
          expect(sampler.metrics[:waiting]).to receive(:set).with(labels, a_value >= 0)

          sampler.sample
        end
      end

      context 'when Geo is not enabled' do
        before do
          allow(Geo::TrackingBase).to receive(:connected?).and_return(false)
        end

        it 'records no samples' do
          expect(sampler.metrics[:size]).not_to receive(:set).with(labels, anything)

          sampler.sample
        end

        it 'still records samples for other connections' do
          expect(sampler.metrics[:size]).to receive(:set)

          sampler.sample
        end
      end
    end
  end
end

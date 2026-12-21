# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Metrics::Samplers::GlobalSearchSampler, feature_category: :global_search do
  subject(:sampler) { described_class.new }

  it_behaves_like 'metrics sampler', 'GLOBAL_SEARCH_SAMPLER'

  describe '#sample' do
    it 'invokes the Elastic::MetricsUpdateService' do
      expect_next_instance_of(::Elastic::MetricsUpdateService) do |service|
        expect(service).to receive(:execute)
      end

      sampler.sample
    end

    context 'when the Elastic metrics update raises' do
      before do
        allow_next_instance_of(::Elastic::MetricsUpdateService) do |service|
          allow(service).to receive(:execute).and_raise(StandardError)
        end
      end

      it 'tracks the exception and does not raise' do
        expect(Gitlab::ErrorTracking).to receive(:track_exception).with(instance_of(StandardError))

        expect { sampler.sample }.not_to raise_error
      end
    end
  end
end

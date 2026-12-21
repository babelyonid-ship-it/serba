# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Metrics::Samplers::SemanticSearchSampler, feature_category: :semantic_code_search do
  subject(:sampler) { described_class.new }

  it_behaves_like 'metrics sampler', 'SEMANTIC_SEARCH_SAMPLER'

  describe '#sample' do
    it 'invokes the ::Ai::ActiveContext::MetricsUpdateService' do
      expect_next_instance_of(::Ai::ActiveContext::MetricsUpdateService) do |service|
        expect(service).to receive(:execute)
      end

      sampler.sample
    end

    context 'when the ActiveContext metrics update raises' do
      before do
        allow_next_instance_of(::Ai::ActiveContext::MetricsUpdateService) do |service|
          allow(service).to receive(:execute).and_raise(NoMethodError)
        end
      end

      it 'tracks the exception and does not raise' do
        expect(Gitlab::ErrorTracking).to receive(:track_exception).with(instance_of(NoMethodError))

        expect { sampler.sample }.not_to raise_error
      end

      it 'does not stop the sampler thread when invoked through safe_sample' do
        expect(Gitlab::ErrorTracking).to receive(:track_exception).with(instance_of(NoMethodError))
        expect(sampler).not_to receive(:stop)

        sampler.safe_sample
      end
    end
  end
end

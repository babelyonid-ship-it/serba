# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Usage::Metrics::Instrumentations::AdvancedSearch::DistributionMetric, feature_category: :global_search do
  let(:mock_es_helper) { instance_double(Search::Elastic::Helper, server_info: { distribution: 'elasticsearch' }) }

  before do
    allow(Search::Elastic::Helper).to receive(:default).and_return(mock_es_helper)
  end

  it_behaves_like 'a correct instrumented metric value', { time_frame: 'all', data_source: 'system' } do
    let(:expected_value) { 'NA' }

    it 'does not query elasticsearch' do
      metric.value

      expect(mock_es_helper).not_to have_received(:server_info)
    end
  end

  context 'when elasticsearch_indexing is enabled' do
    before do
      stub_ee_application_setting(elasticsearch_indexing: true)
    end

    it_behaves_like 'a correct instrumented metric value', { time_frame: 'all', data_source: 'system' } do
      let(:expected_value) { 'elasticsearch' }
    end
  end
end

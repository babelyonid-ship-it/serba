# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Analytics::Glql::Schema, feature_category: :glql do
  before do
    described_class.instance_variable_set(:@document, nil)
  end

  after do
    described_class.instance_variable_set(:@document, nil)
  end

  describe '.document' do
    let(:document) { described_class.document }
    let(:kinds) { %w[dimensions metrics] }

    let(:analytics_modes) do
      document['sources'].flat_map do |source|
        source['modes'].select { |mode| mode['metrics'] }.map { |mode| [source['name'], mode] }
      end
    end

    def entry(source_name, kind, name)
      _, mode = analytics_modes.find { |source, _| source == source_name }
      mode[kind].find { |entry| entry['name'] == name }
    end

    it 'describes every analytics dimension and metric' do
      undescribed = analytics_modes.flat_map do |source, mode|
        kinds.flat_map do |kind|
          mode[kind].reject { |entry| entry['description'].present? }
            .map { |entry| "#{source}.#{kind}.#{entry['name']}" }
        end
      end

      expect(analytics_modes).not_to be_empty
      expect(undescribed).to be_empty, "missing descriptions: #{undescribed.join(', ')}"
    end

    it 'reads the description from the GraphQL field', :aggregate_failures do
      expect(entry('DuoWorkflows', 'dimensions', 'flowType')['description']).to eq('Type of flow.')
      expect(entry('DuoWorkflows', 'metrics', 'creditsUsedMean')['description'])
        .to eq('Mean credits used by the flow.')
    end

    it 'tells apart metrics that share a GraphQL field by their fixed arguments' do
      expect(entry('Pipelines', 'metrics', 'failureRate')['description'])
        .to end_with('For this metric, `status` is always `failed`.')
    end

    it 'publishes only the name, the required dimension, its filter alternative and the description' do
      keys = analytics_modes.flat_map { |_, mode| (mode['dimensions'] + mode['metrics']).flat_map(&:keys) }

      expect(keys.uniq).to contain_exactly('name', 'requires_dimension', 'or_filter_with_both_bounds', 'description')
    end

    it 'freezes the analytics modes it rebuilds', :aggregate_failures do
      _, mode = analytics_modes.first
      metric = mode['metrics'].first

      expect(mode).to be_frozen
      expect(mode['metrics']).to be_frozen
      expect(metric).to be_frozen
      expect(metric['description']).to be_frozen
    end

    context 'when a GraphQL lookup misses' do
      before do
        config = ::Glql.engine_config.deep_dup
        config['Pipelines']['field'] = 'missing.pipelines'
        config['MergeRequests']['dimensions']['state']['field'] = 'missing'
        config['MergeRequests']['metrics']['timeToMergeMean']['field'] = 'missing'

        allow(::Glql).to receive(:engine_config).and_return(config)
      end

      it 'publishes the entries it cannot resolve without a description', :aggregate_failures do
        _, pipelines = analytics_modes.find { |source, _| source == 'Pipelines' }

        expect((pipelines['dimensions'] + pipelines['metrics']).pluck('description')).to all(be_nil)
        expect(entry('MergeRequests', 'dimensions', 'state')).not_to have_key('description')
        expect(entry('MergeRequests', 'metrics', 'timeToMergeMean')).not_to have_key('description')
        expect(entry('MergeRequests', 'metrics', 'timeToMergeMax')['description']).to be_present
      end
    end
  end
end

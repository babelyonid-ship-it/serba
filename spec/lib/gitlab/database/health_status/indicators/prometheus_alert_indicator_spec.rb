# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Database::HealthStatus::Indicators::PrometheusAlertIndicator, :aggregate_failures,
  feature_category: :database do
  let(:connection) { Gitlab::Database.database_base_models[:main].connection }

  let(:context) do
    Gitlab::Database::HealthStatus::Context.new(
      described_class,
      connection,
      ['users']
    )
  end

  let(:invalid_indicator) do
    Class.new(described_class).new(context)
  end

  let(:valid_indicator) do
    Class.new(described_class) do
      def enabled?
        true
      end

      def slo_key
        :test_indicator_slo
      end

      def sli_key
        :test_indicator_sli
      end
    end.new(context)
  end

  describe '#enabled?' do
    it 'throws NotImplementedError for invalid indicator' do
      expect { invalid_indicator.send(:enabled?) }.to raise_error(NotImplementedError)
    end

    it 'returns the defined value for valid indicator' do
      expect(valid_indicator.send(:enabled?)).to be(true)
    end
  end

  describe '#slo_key' do
    it 'throws NotImplementedError for invalid indicator' do
      expect { invalid_indicator.send(:slo_key) }.to raise_error(NotImplementedError)
    end

    it 'returns the defined value for valid indicator' do
      expect(valid_indicator.send(:slo_key)).to eq(:test_indicator_slo)
    end
  end

  describe '#sli_key' do
    it 'throws NotImplementedError for invalid indicator' do
      expect { invalid_indicator.send(:sli_key) }.to raise_error(NotImplementedError)
    end

    it 'returns the defined value for valid indicator' do
      expect(valid_indicator.send(:sli_key)).to eq(:test_indicator_sli)
    end
  end

  describe 'the SLI query and SLO for each database' do
    using RSpec::Parameterized::TableSyntax

    let(:load_balancer) { instance_double(Gitlab::Database::LoadBalancing::LoadBalancer, name: database) }
    let(:connection) { instance_double(Gitlab::Database::LoadBalancing::ConnectionProxy, load_balancer: load_balancer) }

    let(:indicator) do
      Class.new(described_class) do
        def sli_query_key
          :test_sli_query
        end

        def slo_key
          :test_slo
        end
      end.new(context)
    end

    let(:sli_queries) { { main: 'main query', ci: 'ci query', sec: 'sec query', pm: 'pm query' } }
    let(:slos) { { main: 0.99, ci: 0.98, sec: 0.97, pm: 0.96 } }
    let(:databases_without_settings) { has_own_settings ? [] : [database] }

    before do
      stub_application_setting(prometheus_alert_db_indicators_settings: {
        test_sli_query: sli_queries.except(*databases_without_settings),
        test_slo: slos.except(*databases_without_settings)
      })
    end

    where(:database, :has_own_settings, :expected_query, :expected_slo) do
      :main | true  | 'main query' | 0.99
      :ci   | true  | 'ci query'   | 0.98
      :sec  | true  | 'sec query'  | 0.97
      :sec  | false | 'main query' | 0.99
      :pm   | true  | 'pm query'   | 0.96
      :pm   | false | 'main query' | 0.99
    end

    with_them do
      it 'uses the queries for the database, or the main queries for sec and pm when they have none' do
        expect(indicator.send(:sli_query)).to eq(expected_query)
        expect(indicator.send(:slo)).to eq(expected_slo)
      end
    end
  end
end

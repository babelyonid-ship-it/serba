# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Analytics::Aggregation::ClickHouse::MetricDefinition,
  feature_category: :value_stream_management do
  let(:scope_table) { Arel::Table.new('events') }
  let(:context) { { scope: scope_table, inner_query_name: 'ch_aggregation_inner_query' } }

  describe '#requires_window?' do
    it 'returns false' do
      metric = described_class.new(:event_count, :integer)

      expect(metric.requires_window?).to be(false)
    end
  end

  describe '#to_inner_arel' do
    context 'when no expression is provided' do
      it 'returns the scope column reference' do
        metric = described_class.new(:event_count, :integer)

        result = metric.to_inner_arel(context)

        expect(result).to be_a(Arel::Attributes::Attribute)
        expect(result.relation.name).to eq('events')
        expect(result.name).to eq('event_count')
      end
    end

    context 'when an expression is provided' do
      it 'calls the expression and returns its result' do
        expr = ->(_params) { Arel.sql('COUNT(*)') }
        metric = described_class.new(:event_count, :integer, expr)

        result = metric.to_inner_arel(context)

        expect(result.to_s).to eq('COUNT(*)')
      end
    end

    context 'when the name is dotted and no expression is provided' do
      let(:metric) { described_class.new(:"duration.max", :integer) }
      let(:result) { metric.to_inner_arel(context) }

      it 'falls back to the column named by the first segment' do
        expect(result).to be_a(Arel::Attributes::Attribute)
        expect(result.relation.name).to eq('events')
        expect(result.name).to eq('duration')
      end
    end
  end

  describe '#secondary_arel' do
    it 'wraps the condition in parentheses', :aggregate_failures do
      metric = described_class.new(:event_count, :integer, if: ->(_params) { Arel.sql('a OR b') })

      result = metric.secondary_arel(context)

      expect(result).to be_a(Arel::Nodes::Grouping)
      expect(result.to_sql).to eq('(a OR b)')
    end

    it 'returns nil when the condition returns nil' do
      metric = described_class.new(:event_count, :integer, if: ->(_params) {})

      expect(metric.secondary_arel(context)).to be_nil
    end

    it 'returns nil when no condition is given' do
      metric = described_class.new(:event_count, :integer)

      expect(metric.secondary_arel(context)).to be_nil
    end
  end

  describe 'plan part validation' do
    let(:query_plan) { instance_double(Gitlab::Analytics::Aggregation::QueryPlan) }

    def build_part(metric, configuration)
      Gitlab::Analytics::Aggregation::QueryPlan::BasePart.new(metric, configuration, query_plan: query_plan)
    end

    context 'when the metric has no parameters' do
      it 'adds no errors' do
        metric = described_class.new(:count, :integer)
        part = build_part(metric, { identifier: :count })
        part.valid?
        expect(part.errors[:base]).to be_empty
      end
    end

    context 'when the metric has a scalar parameter with in: constraint' do
      let(:metric) do
        described_class.new(:rate, :float, nil,
          parameters: { status: { type: :string, in: %w[success failed] } })
      end

      it 'adds no errors when the value is valid' do
        part = build_part(metric, { identifier: :rate, parameters: { status: 'success' } })
        part.valid?
        expect(part.errors[:base]).to be_empty
      end

      it 'adds an error when the value is invalid' do
        part = build_part(metric, { identifier: :rate, parameters: { status: 'bogus' } })
        part.valid?
        expect(part.errors[:base]).to include(a_string_matching(/Invalid value.*bogus/))
      end
    end

    context 'when the metric has an array: true parameter with in: constraint' do
      let(:metric) do
        described_class.new(:rate, :float, nil,
          parameters: { status: { type: :string, in: %w[success failed cancelled], array: true } })
      end

      it 'adds no errors when all values are valid' do
        part = build_part(metric, { identifier: :rate, parameters: { status: %w[success failed] } })
        part.valid?
        expect(part.errors[:base]).to be_empty
      end

      it 'adds an error listing only invalid elements' do
        part = build_part(metric, { identifier: :rate, parameters: { status: %w[success bogus] } })
        part.valid?
        expect(part.errors[:base]).to include(a_string_matching(/bogus/))
      end
    end
  end

  describe '#to_outer_arel' do
    it 'returns a column reference from the inner query table' do
      metric = described_class.new(:event_count, :integer)
      outer_context = context.merge(local_alias: 'aeq_event_count')

      result = metric.to_outer_arel(outer_context)

      expect(result).to be_a(Arel::Attributes::Attribute)
      expect(result.relation.name).to eq('ch_aggregation_inner_query')
      expect(result.name).to eq('aeq_event_count')
    end

    it 'falls back to name when local_alias is not in context' do
      metric = described_class.new(:event_count, :integer)

      result = metric.to_outer_arel(context)

      expect(result).to be_a(Arel::Attributes::Attribute)
      expect(result.relation.name).to eq('ch_aggregation_inner_query')
      expect(result.name).to eq('event_count')
    end
  end

  describe 'aggregate Arel construction' do
    let(:aggregate_classes) do
      {
        Gitlab::Analytics::Aggregation::ClickHouse::Sum => 'sum',
        Gitlab::Analytics::Aggregation::ClickHouse::Min => 'min',
        Gitlab::Analytics::Aggregation::ClickHouse::Max => 'max',
        Gitlab::Analytics::Aggregation::ClickHouse::Mean => 'avg'
      }
    end

    it 'uses an unconditional aggregate when no secondary projection exists', :aggregate_failures do
      aggregate_classes.each do |metric_class, function_name|
        result = metric_class.new(:value, :integer).to_outer_arel(context.merge(local_alias: 'inner_value'))

        expect(result.name).to eq(function_name)
        expect(result.expressions.first.name).to eq('inner_value')
        expect(result.expressions.length).to eq(1)
      end
    end

    it 'uses a conditional aggregate when a secondary projection exists', :aggregate_failures do
      aggregate_classes.each do |metric_class, function_name|
        result = metric_class.new(:value, :integer).to_outer_arel(
          context.merge(local_alias: 'inner_value', local_secondary_alias: 'inner_condition')
        )

        expect(result.name).to eq("#{function_name}If")
        expect(result.expressions.first.name).to eq('inner_value')
        expect(result.expressions.last.left.name).to eq('inner_condition')
      end
    end
  end

  describe 'rate Arel construction' do
    let(:rate) do
      Gitlab::Analytics::Aggregation::ClickHouse::Rate.new(:completion,
        numerator_if: ->(_params) { Arel.sql('TRUE') },
        denominator_if: ->(_params) { Arel.sql('TRUE') })
    end

    it 'counts all rows when the optional denominator projection is absent' do
      result = rate.to_outer_arel(context.merge(local_alias: 'inner_completion'))

      expect(result.left.name).to eq('countIf')
      expect(result.left.expressions.first.left.name).to eq('inner_completion')
      expect(result.right.name).to eq('nullIf')
      expect(result.right.expressions.first).to be_a(Arel::Nodes::Count)
    end

    it 'counts only matching rows when the denominator projection is present' do
      result = rate.to_outer_arel(
        context.merge(local_alias: 'inner_completion', local_secondary_alias: 'inner_condition')
      )

      denominator = result.right.expressions.first
      expect(denominator.name).to eq('countIf')
      expect(denominator.expressions.first.left.name).to eq('inner_condition')
    end
  end
end

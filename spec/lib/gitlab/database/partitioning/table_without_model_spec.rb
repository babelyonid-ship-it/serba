# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Database::Partitioning::TableWithoutModel, feature_category: :database do
  describe '.for_table' do
    subject(:table) do
      described_class.for_table(
        table_name: '_test_table_without_model', partitioned_column: :created_at, strategy: :monthly,
        limit_connection_names: %i[main], retain_for: 3.months
      )
    end

    it 'returns a subclass for the table with its partitioning strategy', :aggregate_failures do
      expect(table.superclass).to eq(described_class)
      expect(table.table_name).to eq('_test_table_without_model')
      expect(table.limit_connection_names).to eq(%i[main])
      expect(table.partitioning_strategy).to be_a(Gitlab::Database::Partitioning::Time::MonthlyStrategy)
      expect(table.partitioning_strategy.partitioning_key).to eq(:created_at)
    end

    it 'builds a new class each time' do
      other = described_class.for_table(
        table_name: '_test_table_without_model', partitioned_column: :created_at, strategy: :monthly,
        limit_connection_names: %i[main], retain_for: 3.months
      )

      expect(table).not_to be(other)
    end
  end
end

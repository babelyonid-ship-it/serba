# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Database::Partitioning::PartitionedTableNames, feature_category: :database do
  let(:connection) { ApplicationRecord.connection }

  describe '.for' do
    before do
      connection.execute('CREATE TABLE _test_partitioned_table_names (id bigint NOT NULL) PARTITION BY LIST (id)')
      connection.execute('CREATE TABLE _test_not_partitioned_table_names (id bigint NOT NULL)')
    end

    it 'returns the names of the partitioned tables of the connection', :aggregate_failures do
      names = described_class.for(connection)

      expect(names).to be_a(Set).and include('_test_partitioned_table_names')
      expect(names).not_to include('_test_not_partitioned_table_names')
    end

    context 'when the lookup fails' do
      before do
        allow(Gitlab::Database::PostgresPartitionedTable).to receive(:pluck).and_raise(ActiveRecord::StatementInvalid)
      end

      it 'tracks the exception with the connection name and returns no names', :aggregate_failures do
        expect(Gitlab::ErrorTracking).to receive(:track_exception)
          .with(an_instance_of(ActiveRecord::StatementInvalid), connection_name: 'main')

        expect(described_class.for(connection)).to eq(Set.new)
      end
    end
  end
end

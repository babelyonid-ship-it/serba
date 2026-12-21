# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Database::Partitioning::PartitionManager::Context, feature_category: :database do
  let(:context) { described_class.new(Issue, connection: ApplicationRecord.connection) }

  describe '#log_payload' do
    it 'logs under the PartitionManager class_name with the table and connection' do
      expect(context.log_payload(message: 'hi')).to eq(
        'class_name' => Gitlab::Database::Partitioning::PartitionManager.name,
        'table_name' => 'issues',
        'connection_name' => 'main',
        'message' => 'hi'
      )
    end
  end

  describe '#identifier' do
    it 'qualifies the partition name with the dynamic partitions schema' do
      partition = instance_double(Gitlab::Database::Partitioning::TimePartition, partition_name: 'p_1')

      expect(context.identifier(partition)).to eq("#{Gitlab::Database::DYNAMIC_PARTITIONS_SCHEMA}.p_1")
    end
  end
end

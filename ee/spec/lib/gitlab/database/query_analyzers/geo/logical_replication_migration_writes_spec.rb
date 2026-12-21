# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Database::QueryAnalyzers::Geo::LogicalReplicationMigrationWrites,
  query_analyzers: false, feature_category: :geo_replication do
  let(:analyzer) { described_class }
  let(:restrict_allowed_schemas) { Gitlab::Database::QueryAnalyzers::RestrictAllowedSchemas }

  describe '.enabled?' do
    it 'is true outside development and test as well' do
      allow(Gitlab).to receive(:dev_or_test_env?).and_return(false)

      expect(described_class.enabled?).to be(true)
    end
  end

  describe '.per_site_tables' do
    it 'holds the tables each site writes on its own' do
      expect(described_class.per_site_tables).to include(
        'schema_migrations', 'postgres_async_indexes', 'batched_background_migration_job_transition_logs'
      )
      expect(described_class.per_site_tables).not_to include(
        'batched_background_migrations', 'loose_foreign_keys_deleted_records'
      )
    end
  end

  describe '.replicated_exempt_tables' do
    it 'lists the replicated tables of the schemas both migration modes may write' do
      # Like the EXCLUDED_TABLES contract spec: a new table in an exempt schema must be classified
      # on purpose, either here (replicated, so only data migrations may write it) or in
      # EXCLUDED_TABLES (per-site, so only schema migrations may write it).
      expect(described_class.replicated_exempt_tables).to contain_exactly(
        'background_operation_jobs_cell_local',
        'background_operation_workers_cell_local',
        'batched_background_migration_jobs',
        'batched_background_migrations',
        'loose_foreign_keys_deleted_records'
      )
    end
  end

  describe '.allowed_violation?' do
    it 'is true for a listed migration version' do
      expect(described_class.allowed_violation?(20260509012718)).to be(true)
    end

    it 'is false for any other version' do
      expect(described_class.allowed_violation?(20260509012719)).to be(false)
    end
  end

  describe '.analyze' do
    context 'in a data migration (DML mode)' do
      let(:allowed_gitlab_schemas) { [:gitlab_main] }

      it 'raises when a per-site table is written' do
        expect { process_sql("DELETE FROM postgres_async_indexes") }
          .to raise_error(described_class::PerSiteTableWrittenInDataMigrationError,
            /postgres_async_indexes.*restrict_gitlab_migration/m)
      end

      it 'allows writing the batched background migration transition logs' do
        expect do
          process_sql(<<~SQL)
            INSERT INTO batched_background_migration_job_transition_logs
              (batched_background_migration_job_id, created_at, updated_at, previous_status, next_status)
            VALUES (1, NOW(), NOW(), 0, 1)
          SQL
        end.not_to raise_error
      end

      it 'allows writing a monthly partition of the transition logs' do
        expect do
          process_sql(
            "DELETE FROM gitlab_partitions_dynamic.batched_background_migration_job_transition_logs_202601 WHERE false"
          )
        end.not_to raise_error
      end

      it 'allows writing a replicated exempt table' do
        expect { process_sql("UPDATE batched_background_migrations SET status = 1 WHERE false") }
          .not_to raise_error
      end

      it 'allows reading a per-site table while writing a replicated one' do
        expect do
          process_sql(<<~SQL)
            INSERT INTO batched_background_migrations (id)
            SELECT id FROM postgres_async_indexes WHERE false
          SQL
        end.not_to raise_error
      end
    end

    context 'in a schema migration (DDL mode)' do
      let(:allowed_gitlab_schemas) { nil }

      it 'raises when a replicated exempt table is written' do
        expect { process_sql("DELETE FROM loose_foreign_keys_deleted_records WHERE false") }
          .to raise_error(described_class::ReplicatedTableWrittenInSchemaMigrationError,
            /loose_foreign_keys_deleted_records.*restrict_gitlab_migration/m)
      end

      it 'raises when a partition of a replicated exempt table is written' do
        expect do
          process_sql("DELETE FROM gitlab_partitions_dynamic.loose_foreign_keys_deleted_records_1 WHERE false")
        end.to raise_error(described_class::ReplicatedTableWrittenInSchemaMigrationError,
          /loose_foreign_keys_deleted_records/)
      end

      it 'reports a violation to error tracking without raising outside development and test' do
        allow(Gitlab).to receive(:dev_or_test_env?).and_return(false)
        allow(Gitlab::ErrorTracking).to receive(:should_raise_for_dev?).and_return(false)

        expect(Gitlab::ErrorTracking).to receive(:track_and_raise_for_dev_exception)
          .with(an_instance_of(described_class::ReplicatedTableWrittenInSchemaMigrationError))
          .and_call_original
        expect { process_sql("DELETE FROM loose_foreign_keys_deleted_records WHERE false") }.not_to raise_error
      end

      it 'raises when a replicated exempt table is truncated' do
        expect { process_sql("TRUNCATE postgres_async_indexes, loose_foreign_keys_deleted_records") }
          .to raise_error(described_class::ReplicatedTableWrittenInSchemaMigrationError,
            /\["loose_foreign_keys_deleted_records"\].*DELETE instead of TRUNCATE/m)
      end

      it 'allows writing a per-site table' do
        expect { process_sql("DELETE FROM postgres_async_indexes WHERE false") }.not_to raise_error
      end

      it 'allows truncating a per-site table' do
        expect { process_sql("TRUNCATE postgres_async_indexes") }.not_to raise_error
      end

      it 'allows reading a replicated exempt table' do
        expect { process_sql("SELECT 1 FROM batched_background_migrations") }.not_to raise_error
      end

      it 'does nothing when SQL cannot be parsed' do
        expect { process_sql('invalid query') }.not_to raise_error
      end
    end

    it 'does nothing when RestrictAllowedSchemas is not running, since the mode is unknown' do
      expect do
        Gitlab::Database::QueryAnalyzer.instance.within([analyzer]) do
          analyze_sql("DELETE FROM loose_foreign_keys_deleted_records WHERE false")
        end
      end.not_to raise_error
    end
  end

  def process_sql(sql)
    # Mirrors the helper in restrict_allowed_schemas_spec.rb: the SQL is only parsed and analyzed,
    # never executed, so the partitions named above need not exist.
    Gitlab::Database::QueryAnalyzer.instance.within([analyzer, restrict_allowed_schemas]) do
      restrict_allowed_schemas.allowed_gitlab_schemas = allowed_gitlab_schemas

      analyze_sql(sql)
    end
  end

  def analyze_sql(sql, model = ActiveRecord::Base)
    # Skip load balancer and retrieve connection assigned to model
    Gitlab::Database::QueryAnalyzer.instance.send(:process_sql, sql, model.retrieve_connection, 'load')
  end
end

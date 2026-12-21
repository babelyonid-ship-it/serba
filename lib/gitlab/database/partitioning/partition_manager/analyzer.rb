# frozen_string_literal: true

module Gitlab
  module Database
    module Partitioning
      class PartitionManager
        # Refreshes planner statistics of a partitioned table and of its just-created partitions.
        class Analyzer
          include ::Gitlab::Utils::StrongMemoize

          STATEMENT_TIMEOUT = 1.hour

          def initialize(context)
            @context = context
          end

          # @note Rescued separately so an ANALYZE failure is not logged as a partition
          #   create/detach failure: by this point those already committed.
          def run(created_partitions, analyze_tables_with_default_interval: false)
            analyzed = with_analyze_error_handling('Failed to run ANALYZE on partitioned table') do
              run_analyze_on_partitioned_table(analyze_tables_with_default_interval)
            end

            # The whole-table ANALYZE recurses into every leaf, so the per-partition
            # pass is only needed when the interval throttle skipped it.
            return if analyzed

            with_analyze_error_handling('Failed to run ANALYZE on created partitions') do
              run_analyze_on_created_partitions(created_partitions)
            end
          end

          private

          delegate :model, :connection, :log_payload, :identifier, to: :@context, private: true

          def with_analyze_error_handling(message)
            yield
          rescue StandardError => e
            Gitlab::AppLogger.error(
              log_payload(
                message: message,
                exception_class: e.class,
                exception_message: e.message
              )
            )

            false
          end

          def run_analyze_on_partitioned_table(analyze_tables_with_default_interval)
            return false if skip_default_interval_analyze?(analyze_tables_with_default_interval)
            return false if ineligible_for_analyzing?

            primary_transaction(statement_timeout: STATEMENT_TIMEOUT) do
              # Running ANALYZE on partitioned table will go through itself and its partitions
              # rubocop:disable Database/AvoidUsingConnectionExecute -- ANALYZE has no ActiveRecord API
              connection.execute("ANALYZE (SKIP_LOCKED) #{model.quoted_table_name}")
              # rubocop:enable Database/AvoidUsingConnectionExecute
            end

            true
          end

          # @note Checked before ineligible_for_analyzing? to avoid its primary queries. Never applies to
          #   tables with an explicit analyze_interval.
          def skip_default_interval_analyze?(analyze_tables_with_default_interval)
            return false unless model.partitioning_strategy.default_analyze_interval?

            !analyze_tables_with_default_interval ||
              Feature.disabled?(:analyze_partitioned_tables_with_default_interval, type: :ops) # rubocop:disable Gitlab/FeatureFlagWithoutActor -- ops kill-switch
          end

          # @note A just-created partition has no planner statistics, which can produce
          #   pathological plans (INC-13566), so analyze it despite the interval throttle.
          def run_analyze_on_created_partitions(partitions)
            return if partitions.empty? || analyze_interval.blank?
            # Ops kill-switch so post-rotation ANALYZE can be stopped without a deploy
            return unless Feature.enabled?(:analyze_partitioned_tables_on_rotation, type: :ops) # rubocop:disable Gitlab/FeatureFlagWithoutActor -- ops kill-switch

            primary_transaction(statement_timeout: STATEMENT_TIMEOUT) do
              partitions.each do |partition|
                # rubocop:disable Database/AvoidUsingConnectionExecute -- ANALYZE has no ActiveRecord API
                connection.execute("ANALYZE (SKIP_LOCKED) #{connection.quote_table_name(identifier(partition))}")
                # rubocop:enable Database/AvoidUsingConnectionExecute

                next unless analyze_skipped?(partition)

                # SKIP_LOCKED no-ops on lock conflict, leaving the statless state this guards against
                Gitlab::AppLogger.warn(
                  log_payload(message: 'ANALYZE skipped on created partition', partition_name: partition.partition_name)
                )
              end
            end
          end

          # @note ANALYZE always sets reltuples >= 0; -1 means the table was never analyzed
          def analyze_skipped?(partition)
            connection.select_value(
              "SELECT reltuples FROM pg_class WHERE oid = '#{identifier(partition)}'::regclass"
            ).to_f < 0
          end

          def ineligible_for_analyzing?
            analyze_interval.blank? ||
              first_model_partition.blank? ||
              last_analyzed_at_within_interval?
          end

          def last_analyzed_at_within_interval?
            primary_transaction do
              last_analyzed_at = connection.select_value(
                "SELECT pg_stat_get_last_analyze_time(#{connection.quote(model.table_name)}::regclass)"
              )
              last_analyzed_at.present? && last_analyzed_at >= ::Time.current - analyze_interval
            end
          end

          def first_model_partition
            Gitlab::Database::SharedModel.using_connection(connection) do
              Gitlab::Database::PostgresPartition.for_parent_table(model.table_name).first
            end
          end
          strong_memoize_attr :first_model_partition

          def analyze_interval
            model.partitioning_strategy.analyze_interval
          end

          def primary_transaction(statement_timeout: nil)
            Gitlab::Database::LoadBalancing::SessionMap.current(connection.load_balancer).use_primary do
              connection.transaction(requires_new: false) do
                if statement_timeout.present?
                  connection.execute( # rubocop:disable Database/AvoidUsingConnectionExecute -- session configuration
                    format("SET LOCAL statement_timeout TO '%ds'", statement_timeout)
                  )
                  Gitlab::Database::TransactionTimeout.set(connection, statement_timeout, local: true)
                end

                yield
              end
            end
          end
        end
      end
    end
  end
end

# frozen_string_literal: true

module Geo
  class VerificationStateBackfillService
    include ::Gitlab::Geo::LogHelpers

    # A 1,000-row resume UPDATE exceeds 100 ms, mostly from index and heap upkeep of verification_state.
    RESUME_BATCH_SIZE = 100

    attr_reader :replicable_model, :batch_size

    delegate :primary_key, :verification_state_table_name, :verification_state_model_key, :verification_arel_table, :verification_state_table_class, to: :replicable_model

    def initialize(replicable_model, batch_size:)
      @replicable_model = replicable_model
      @batch_size = batch_size
    end

    def execute
      range = next_range!
      return unless range

      handle_differences_in_verifiables(range)
    rescue StandardError => e
      log_error("Error while updating #{verification_state_table_name}", e)

      raise
    end

    private

    # @return [Range] the next range of a batch of records
    def next_range!
      batcher.next_range!
    end

    def batcher
      Gitlab::Geo::BaseBatcher.new(replicable_model, verification_state_table_class, verification_state_model_key, key: batcher_key, batch_size: batch_size)
    end

    def batcher_key
      "verification_backfill:#{replicable_model.name.parameterize}"
    end

    # Looks for replicable records that are eligible for verification (scoped
    # as `verifiables`) but whose corresponding verification details record doesn't
    # exist yet.
    # These would be replicable records that have recently become scoped as
    # `verifiables`, but were not so at the time of creation.
    # New replicable records will automatically create child records in the
    # verification details table, hence not created in this method.
    #
    # When a replicable record is no longer a part of the scope
    # `verifiables`, the corresponding verification state record needs to be deleted.
    # When a replicable record is deleted, the child record in the verification
    # details table is automatically removed, hence not deleted in this method.
    def handle_differences_in_verifiables(range)
      # id values in this method always refer to the source model's primary key
      verifiable_ids = replicable_model.pluck_verifiable_ids_in_range(range) || []
      verification_details = replicable_model.pluck_verification_details_in_range(range) || []
      verification_details_ids = verification_details.map(&:first)
      disabled_ids = verification_details.filter_map { |id, state| id if state == verification_disabled_value }

      for_creation_ids = verifiable_ids - verification_details_ids
      for_deletion_ids = verification_details_ids - verifiable_ids
      for_resume_ids = disabled_ids & verifiable_ids

      create_verification_details(range, for_creation_ids)
      delete_verification_details(range, for_deletion_ids)
      resume_verification_details(range, for_resume_ids)

      for_creation_ids.any? || for_deletion_ids.any? || for_resume_ids.any?
    end

    def create_verification_details(range, for_creation_ids)
      return if for_creation_ids.empty?

      replicable_model.create_verification_details_for(for_creation_ids)

      log_created(range, for_creation_ids)
    end

    def delete_verification_details(range, for_deletion_ids)
      return if for_deletion_ids.empty?

      replicable_model.delete_verification_details_for(for_deletion_ids)

      log_deleted(range, for_deletion_ids)
    end

    def resume_verification_details(range, for_resume_ids)
      return if for_resume_ids.empty?

      for_resume_ids.each_slice(RESUME_BATCH_SIZE) do |ids|
        replicable_model.mark_disabled_as_verification_pending(ids)
      end

      log_resumed(range, for_resume_ids)
    end

    def verification_disabled_value
      replicable_model.verification_state_value(:verification_disabled)
    end

    def log_created(range, for_creation_ids)
      log_debug(
        "Created verification details for ",
        {
          replicable_model: replicable_model.name,
          start: range.first,
          finish: range.last,
          created: for_creation_ids
        }
      )
    end

    def log_deleted(range, for_deletion_ids)
      log_debug(
        "Deleted verification details for ",
        {
          replicable_model: replicable_model.name,
          start: range.first,
          finish: range.last,
          deleted: for_deletion_ids
        }
      )
    end

    def log_resumed(range, for_resume_ids)
      log_debug(
        "Resumed verification of no-longer-excluded records for ",
        {
          replicable_model: replicable_model.name,
          start: range.first,
          finish: range.last,
          resumed: for_resume_ids
        }
      )
    end
  end
end

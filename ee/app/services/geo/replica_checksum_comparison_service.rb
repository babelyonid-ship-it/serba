# frozen_string_literal: true

module Geo
  # On failure, the response reason is one of :disagreed, :incomplete, :unimplemented or :timed_out.
  # Only copies at the repository's latest generation are compared; lagging replicas are ignored.
  class ReplicaChecksumComparisonService
    include ::Gitlab::Geo::LogHelpers

    DisagreementError = Class.new(StandardError)
    ForcedComparisonUnavailableError = Class.new(StandardError)

    def initialize(repository, replicable_name:)
      @repository = repository
      @replicable_name = replicable_name
    end

    def execute
      response = compare
      increment_counter(response)

      response
    end

    private

    attr_reader :repository, :replicable_name

    def compare
      info_service = ::Gitlab::GitalyClient::PraefectInfoService.new(repository.raw_repository)

      # A write during sampling can make up-to-date replicas differ, so the generation is read again afterwards.
      before = info_service.repository_metadata
      up_to_date = up_to_date_storages(before)
      assigned = before.replicas.count(&:assigned)

      if assigned > 1 && up_to_date.size < 2
        return incomplete('Fewer than two replicas are up to date', generation: before.generation,
          up_to_date_storages: up_to_date)
      end

      replicas_response = info_service.replicas
      after = info_service.repository_metadata

      generation_changed = after.generation != before.generation
      if generation_changed
        return incomplete('Replica generation changed during the comparison', generation: before.generation,
          generation_after: after.generation)
      end

      evaluate(replicas_response, up_to_date, before.generation)
    rescue GRPC::Unimplemented
      error(:unimplemented, 'Praefect replica information is not available')
    rescue GRPC::DeadlineExceeded
      error(:timed_out, 'Timed out comparing replica checksums')
    rescue GRPC::BadStatus => e
      log_warning('Replica checksum comparison failed', replicable_name: replicable_name,
        disk_path: repository.disk_path, error: e.class.name)

      error(:incomplete, 'Replica checksum comparison failed')
    end

    def up_to_date_storages(metadata)
      current = metadata.replicas.select { |replica| replica.assigned && replica.generation == metadata.generation }

      current.map(&:storage)
    end

    def evaluate(replicas_response, up_to_date, generation)
      all_copies = [replicas_response.primary, *replicas_response.replicas].compact
      copies = all_copies.select { |copy| up_to_date.include?(copy.repository.storage_name) }
      checksums = copies.map(&:checksum)

      if all_copies.size > 1 && copies.size < 2
        return incomplete('Fewer than two replicas are up to date', generation: generation,
          up_to_date_storages: up_to_date)
      end

      return error(:incomplete, 'Replica checksums are incomplete') if copies.empty? || checksums.any?(&:blank?)
      return ServiceResponse.success(payload: { checksum: checksums.first }) if checksums.uniq.one?

      log_disagreement(copies, generation)

      error(:disagreed, 'Replica checksums disagree')
    end

    def log_disagreement(copies, generation)
      log_warning(
        'Replica checksums disagree',
        replicable_name: replicable_name,
        disk_path: repository.disk_path,
        generation: generation,
        checksums: copies.map { |copy| { storage_name: copy.repository.storage_name, checksum: copy.checksum } }
      )

      nil
    end

    def incomplete(message, **details)
      log_info(message, replicable_name: replicable_name, disk_path: repository.disk_path, **details)

      error(:incomplete, message)
    end

    def error(reason, message)
      ServiceResponse.error(message: message, reason: reason)
    end

    def increment_counter(response)
      result = response.success? ? :agreed : response.reason

      comparisons_counter.increment(replicable_name: replicable_name, result: result)

      nil
    end

    def comparisons_counter
      ::Gitlab::Metrics.counter(
        :geo_replica_checksum_comparisons_total,
        'Total number of Gitaly replica checksum comparisons by result'
      )
    end
  end
end

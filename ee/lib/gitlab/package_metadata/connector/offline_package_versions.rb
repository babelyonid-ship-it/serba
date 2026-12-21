# frozen_string_literal: true

module Gitlab
  module PackageMetadata
    module Connector
      class OfflinePackageVersions < OfflineV3
        UnreadableShardError = Class.new(StandardError)

        def snapshot_years(start_year:, end_year: nil)
          years = (start_year..(end_year || start_year)).filter_map { |year| year_snapshot(year) }
          status = years.empty? ? :year_not_published : :ok

          PackageVersionsPds::YearsResponse.new(status: status, years: years, not_published: [], retry_after: nil)
        end

        def shard_files(shard, snapshot_until:)
          files_from(shard.url, sequence: snapshot_until, chunk: shard.index, snapshot: true)
        rescue SystemCallError, Archive::TarZstReader::DecompressionError, Gem::Package::TarInvalidError => e
          raise UnreadableShardError, "#{File.basename(shard.url)}: #{e.message}"
        end

        private

        def year_snapshot(year)
          checkpoint = year_checkpoint(year)
          return unless checkpoint

          shard_count = checkpoint['shards']
          shards = shard_archives(year_dir(year)).filter_map do |index, name|
            PackageVersionsPds::Shard.new(index: index, url: File.join(year_dir(year), name)) if index < shard_count
          end

          PackageVersionsPds::YearSnapshot.new(year: year, snapshot_until: checkpoint['until'], shards: shards,
            listed_shard_count: shard_count,
            complete: shards.size == shard_count && shards.map(&:index) == (0...shard_count).to_a)
        end

        def year_checkpoint(year)
          path = File.join(year_dir(year), CHECKPOINT_FILENAME)
          return unless File.exist?(path)

          parsed = ::Gitlab::Json::SafeParser.parse(File.read(path))
          parsed if valid_checkpoint?(parsed)
        rescue JSON::ParserError
          nil
        end

        def valid_checkpoint?(parsed)
          parsed.is_a?(Hash) && parsed['until'].is_a?(Integer) && parsed['until'] > 0 &&
            parsed['shards'].is_a?(Integer) && parsed['shards'] > 0
        end

        def year_dir(year)
          File.join(full_dataset_dir, year.to_s)
        end
      end
    end
  end
end

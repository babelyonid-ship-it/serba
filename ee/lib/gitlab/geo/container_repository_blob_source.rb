# frozen_string_literal: true

module Gitlab
  module Geo
    class ContainerRepositoryBlobSource
      # Sized for about 1M digests a generation. 65,536 buckets of about 15 fields, well under Redis's 512-entry hash
      # listpack default, about 28 MB a generation. EXPIRY keeps up to three generations live. Keys keep 64 bits of the
      # digest: a collision only names the wrong source, so the mount answers 202 and the blob is uploaded as usual.
      KEY_PREFIX = 'geo:container_repository_blob_source'
      GENERATION_LENGTH = 1.week
      EXPIRY = 2.weeks
      BUCKET_LENGTH = 4
      FIELD_LENGTH = 12

      class << self
        def record(digest, container_repository_id)
          key, field = key_and_field(digest, current_generation)

          with_redis do |redis|
            redis.pipelined do |pipeline|
              pipeline.hset(key, field, container_repository_id)
              pipeline.expire(key, EXPIRY.to_i)
            end
          end
        end

        def find(digest)
          value = with_redis do |redis|
            [current_generation, current_generation - 1].lazy.filter_map do |generation|
              redis.hget(*key_and_field(digest, generation))
            end.first
          end

          value&.to_i
        end

        private

        def current_generation
          Time.current.to_i / GENERATION_LENGTH.to_i
        end

        def key_and_field(digest, generation)
          hex = digest.to_s.split(':', 2).last

          ["#{KEY_PREFIX}:#{generation}:#{hex[0, BUCKET_LENGTH]}", hex[BUCKET_LENGTH, FIELD_LENGTH]]
        end

        def with_redis(&block)
          Gitlab::Redis::Cache.with(&block) # rubocop:disable CodeReuse/ActiveRecord -- not ActiveRecord
        end
      end
    end
  end
end

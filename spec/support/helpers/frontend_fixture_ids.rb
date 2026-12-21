# frozen_string_literal: true

# Distinct id blocks keep integration fixture records from overwriting each other in the MSW Apollo cache.
# `setval` is non-transactional, so each generator must restore the sequences it reserved.
module FrontendFixtureIds
  # Start above ordinary fixture ids and stay below the 12M limit of test partitions keyed by project/namespace id.
  FIRST_ID = 10_000_000
  BLOCK_SIZE = 20_000
  MAX_ID = 12_000_000
  GENERATORS = Dir.glob(
    %w[spec/frontend/fixtures/*_integration.rb ee/spec/frontend/fixtures/*_integration.rb], base: Rails.root
  ).sort.freeze

  class << self
    def generators
      GENERATORS
    end

    def first_id_for(file_path)
      generator_index = generators.index(file_path.delete_prefix('./'))
      raise ArgumentError, "#{file_path} is not an integration fixture generator" unless generator_index

      first_id = FIRST_ID + (generator_index * BLOCK_SIZE)
      if first_id + BLOCK_SIZE > MAX_ID
        raise ArgumentError, 'No id block left for another integration fixture generator'
      end

      first_id
    end

    def reserve!(first_id)
      sequences = "pg_sequences WHERE max_value >= #{first_id + BLOCK_SIZE}"

      connections.each_with_object({}) do |connection, saved_sequences|
        saved_sequences[connection] = connection.select_rows(
          "SELECT format('%I.%I', schemaname, sequencename), last_value, start_value FROM #{sequences}"
        )
        connection.execute(
          "SELECT setval(format('%I.%I', schemaname, sequencename), #{first_id}, false) FROM #{sequences}"
        )
      end
    end

    def restore!(saved_sequences)
      saved_sequences.each do |connection, saved|
        saved.each do |name, last_value, start_value|
          connection.execute("SELECT setval('#{name}', #{last_value || start_value}, #{!last_value.nil?})")
        end
      end
    end

    private

    def connections
      Gitlab::Database.database_base_models.values.map(&:connection).uniq(&:current_database)
    end
  end
end

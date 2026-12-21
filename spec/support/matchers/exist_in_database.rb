# frozen_string_literal: true

# Checks if the row of a persisted record is still in the database.
#
# Example: expect(record).not_to exist_in_database
RSpec::Matchers.define :exist_in_database do
  match do |record|
    raise ArgumentError, "#{record.class} record is not persisted" if record.new_record?

    # Wrapping the id in an array also supports composite primary keys.
    record.class.where(record.class.primary_key => [record.id]).exists?
  end

  failure_message do |record|
    "expected #{record.class} with id #{record.id} to exist in the database"
  end

  failure_message_when_negated do |record|
    "expected #{record.class} with id #{record.id} not to exist in the database"
  end
end

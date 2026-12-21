# frozen_string_literal: true

module Gitlab
  module Import
    # Keeps data supplied by the import source, such as titles, tags and usernames, out of import logs.
    # Import failures still store the full identifiers, because the UI lists a failure by its title.
    # Only validation failures have their exception message sanitized; other messages are logged as is.
    # @todo Sanitize other exception messages: https://gitlab.com/gitlab-org/gitlab/-/work_items/648044
    module LogSanitizer
      # A protected branch's `id` is its name, so these keys are only logged with an Integer value.
      INTEGER_IDENTIFIER_KEYS = %w[
        db_id id iid issuable_iid label_id merge_request_id merge_request_iid note_id noteable_iid review_id size
        target_id
      ].to_set.freeze
      STRING_IDENTIFIER_KEYS = %w[event issuable_type noteable_type object_type oid target_type].to_set.freeze
      REDACTED_ERROR_TYPE = :invalid

      class << self
        def external_identifiers(identifiers)
          identifiers&.select do |key, value|
            key = key.to_s

            STRING_IDENTIFIER_KEYS.include?(key) || (INTEGER_IDENTIFIER_KEYS.include?(key) && value.is_a?(Integer))
          end
        end

        # @note A custom error message can interpolate the rejected value, so only symbol error types are logged.
        def validation_errors(errors)
          errors.map do |error|
            type = error.type.is_a?(Symbol) ? error.type : REDACTED_ERROR_TYPE

            "#{error.attribute}: #{type}"
          end
        end

        def exception_message(exception)
          return exception.message unless exception.is_a?(ActiveRecord::RecordInvalid) && exception.record

          "Validation failed: #{validation_errors(exception.record.errors).join(', ')}"
        end
      end
    end
  end
end

# frozen_string_literal: true

module Ai
  module DuoWorkflows
    module CodeReview
      class RemoveProgressNotesService
        def initialize(merge_request:)
          @merge_request = merge_request
        end

        def execute
          return if merge_request.duo_code_review_in_flight?

          merge_request.notes.with_system_note_action('duo_code_review_started').each(&:destroy)
        end

        private

        attr_reader :merge_request
      end
    end
  end
end

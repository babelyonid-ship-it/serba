# frozen_string_literal: true

module API
  module Entities
    class Discussion < Grape::Entity
      expose :id, documentation: {
        type: 'String', example: '6a9c1750b37d513a43987b574953fceb50b03ce7', desc: 'ID of the discussion.'
      }
      expose :individual_note?, as: :individual_note, documentation: {
        type: 'Boolean', example: false, desc: 'If `true`, the discussion is a single note and not a thread.'
      }
      expose :resolvable?, as: :resolvable, documentation: {
        type: 'Boolean', example: true,
        desc: 'If `true`, the thread can be resolved. True for a thread that has at least one thread or diff ' \
          'note that is not a system note, on an issue, work item, merge request, design, wiki page, epic ' \
          '(Premium and Ultimate only), or compliance violation (Ultimate only). False for a single note that ' \
          'is not a thread, for threads on commits and snippets, and for threads of older-format diff notes ' \
          '(`type` is `LegacyDiffNote`), such as most diff comments imported from GitHub.'
      }
      expose :resolved?, as: :resolved, documentation: {
        type: 'Boolean', example: false,
        desc: 'If `true`, every note in the thread that can be resolved is resolved. Changes back to `false` ' \
          'when the thread is unresolved. A reply to a resolved thread is resolved too, so it does not ' \
          'change the value. Returned only for resolvable threads.'
      }, if: ->(d, _) { d.resolvable? }
      expose :notes, using: ::API::Entities::Note, documentation: {
        type: '::API::Entities::Note', is_array: true, desc: 'Notes in the discussion.'
      }
    end
  end
end

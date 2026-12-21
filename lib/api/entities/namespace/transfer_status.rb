# frozen_string_literal: true

module API
  module Entities
    class Namespace
      class TransferStatus < Grape::Entity
        expose :status,
          documentation: {
            type: 'String',
            values: %w[scheduled in_progress failed],
            desc: 'Status of the latest transfer. ' \
              '`null` if no transfer was requested, or if the latest transfer succeeded.',
            example: 'failed'
          } do |namespace|
          if namespace.transfer_scheduled?
            'scheduled'
          elsif namespace.transfer_in_progress?
            'in_progress'
          elsif namespace.transfer_last_error.present?
            'failed'
          end
        end

        expose :scheduled_at,
          documentation: {
            type: 'DateTime',
            desc: 'When the current transfer was scheduled. `null` unless `status` is `scheduled` or `in_progress`.',
            example: '2026-12-03T10:15:30.000Z'
          } do |namespace|
          namespace.state_metadata['transfer_scheduled_at'] if namespace.state_metadata
        end

        expose :transfer_last_error, as: :error,
          documentation: {
            type: 'String',
            desc: 'Reason the last transfer failed. `null` unless `status` is `failed`.',
            example: 'Project with same name or path in target namespace already exists'
          }
      end
    end
  end
end

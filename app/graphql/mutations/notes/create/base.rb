# frozen_string_literal: true

module Mutations
  module Notes
    module Create
      # This is a Base class for the Note creation Mutations and is not
      # mounted as a GraphQL mutation itself.
      class Base < Mutations::Notes::Base
        DIFF_NOTE_INTERNAL_DESCRIPTION = 'Not supported for diff notes. Returns an error when true.'

        authorize :create_note

        authorize_granular_token permissions: :create_note,
          boundaries: [
            { boundary_argument: :noteable_id, boundary: :resource_parent, boundary_type: :project },
            { boundary_argument: :noteable_id, boundary: :resource_parent, boundary_type: :group }
          ]

        argument :noteable_id,
          ::Types::GlobalIDType[::Noteable],
          required: true,
          description: 'Global ID of the resource to add a note to.'

        argument :body,
          GraphQL::Types::String,
          required: true,
          description: copy_field_description(Types::Notes::NoteType, :body)

        argument :internal,
          GraphQL::Types::Boolean,
          required: false,
          description: 'Internal flag for a note. Default is false.'

        def resolve(args)
          noteable = authorized_find!(id: args[:noteable_id])
          verify_rate_limit!(current_user)

          note_params = create_note_params(noteable, args)
          verify_internal_supported!(note_params)

          note = ::Notes::CreateService.new(
            noteable.project,
            current_user,
            note_params.merge(scope_validator: context[:scope_validator])
          ).execute

          data = {
            note: (note if note.persisted?),
            errors: errors_on_object(note)
          }

          data.tap do |payload|
            payload[:quick_actions_status] = note.quick_actions_status.to_h if note.quick_actions_status
          end
        end

        private

        def create_note_params(noteable, args)
          {
            noteable: noteable,
            note: args[:body],
            internal: args[:internal]
          }
        end

        # @note Without this, a user who can't mark notes as internal would silently get a public diff note.
        # @raise [Gitlab::Graphql::Errors::ArgumentError] when internal is set on a note type that can't be internal
        def verify_internal_supported!(note_params)
          return unless note_params[:internal]
          return if ::Note.internal_supported_for_type?(note_params[:type])

          raise Gitlab::Graphql::Errors::ArgumentError, 'Internal notes are not supported for this note type'
        end

        def verify_rate_limit!(_current_user)
          return unless rate_limit_throttled?

          raise_resource_not_available_error! Gitlab::ApplicationRateLimiter.throttled_error_message
        end

        def rate_limit_throttled?
          rate_limiter = ::Gitlab::ApplicationRateLimiter
          allowlist = Gitlab::CurrentSettings.current_application_settings.notes_create_limit_allowlist

          rate_limiter.throttled?(:notes_create, scope: { user: current_user }, users_allowlist: allowlist)
        end
      end
    end
  end
end

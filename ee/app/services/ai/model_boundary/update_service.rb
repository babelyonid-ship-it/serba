# frozen_string_literal: true

module Ai
  class ModelBoundary
    class UpdateService
      LevelSavedConcurrently = Class.new(StandardError)
      LIST_ATTRIBUTES = %w[excluded_developer_countries blocked_families blocked_providers blocked_models].freeze

      def initialize(
        level, current_user, excluded_developer_countries:, blocked_families:, blocked_providers:, blocked_models:)
        @level = level
        @current_user = current_user
        @lists = {
          excluded_developer_countries: excluded_developer_countries,
          blocked_families: blocked_families,
          blocked_providers: blocked_providers,
          blocked_models: blocked_models.map do |block|
            { 'base_model' => block[:base_model], 'reason' => block[:reason] }
          end
        }
      end

      # @note Two first saves of one level can race. The loser fails the uniqueness validation or hits the unique index,
      #   depending on when the winner commits. It retries once, and then finds and locks the winner's row.
      def execute
        return forbidden_error unless ::Ai::ModelBoundary::LevelAccess.permitted?(@current_user, @level, save: true)

        attempts = 0

        begin
          attempts += 1
          save
        rescue ActiveRecord::RecordNotUnique, LevelSavedConcurrently
          retry if attempts == 1

          raise
        end
      end

      private

      def save
        before = nil
        result = ::Ai::ModelBoundary.transaction do
          boundary = ::Ai::ModelBoundary.for_level(@level)
          # Locking the row also reloads policy_version, so concurrent saves each count.
          boundary.lock! if boundary.persisted?
          before = lists_of(boundary)

          if boundary.replace_lists(**@lists)
            ServiceResponse.success(payload: boundary)
          elsif boundary.new_record? && boundary.errors.any? { |error| error.type == :taken }
            raise LevelSavedConcurrently
          else
            ServiceResponse.error(message: boundary.errors.full_messages)
          end
        end

        # The audit event is written after the transaction commits, so a rolled back save leaves none.
        audit(result.payload, before) if result.success?
        result
      end

      def audit(boundary, before)
        ::Gitlab::Audit::Auditor.audit(
          name: 'model_governance_updated',
          author: @current_user,
          scope: audit_scope,
          target: boundary,
          target_details: boundary.set_by,
          message: "Updated the Model governance settings of #{boundary_label(boundary)} to policy version " \
            "#{boundary.policy_version}",
          additional_details: {
            boundary_level: boundary.set_by,
            before: before,
            after: lists_of(boundary),
            policy_version: boundary.policy_version
          }
        )
      end

      def audit_scope
        @level == ::Ai::ModelBoundary::INSTANCE_LEVEL ? ::Gitlab::Audit::InstanceScope.new : @level
      end

      def boundary_label(boundary)
        boundary.instance_level? ? 'the instance' : boundary.set_by
      end

      def lists_of(boundary)
        boundary.attributes.slice(*LIST_ATTRIBUTES)
      end

      def forbidden_error
        ServiceResponse.error(message: _('You are not authorized to perform this action'), reason: :forbidden)
      end
    end
  end
end

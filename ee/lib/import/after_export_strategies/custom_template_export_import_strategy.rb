# frozen_string_literal: true

module Import
  module AfterExportStrategies
    class CustomTemplateExportImportStrategy < BaseAfterExportStrategy
      include ::Gitlab::Utils::StrongMemoize
      include ::Gitlab::TemplateHelper

      TemplateExportMissingError = Class.new(StrategyError)

      validates :export_into_project_id, presence: true

      def self.mark_destination_failed(project_id, error)
        return if project_id.blank?

        import_state = ::Project.find_by_id(project_id)&.import_state
        return unless import_state&.in_progress? && import_state.last_error.blank?

        # Only messages we control are shown to users; the details stay in error tracking.
        reason = case error
                 when ExportNotReadyError then _('The template export was not ready in time')
                 when TemplateExportMissingError then error.message
                 when ::Excon::Error then _('The template export could not be read from storage')
                 else _('An unexpected error occurred')
                 end

        import_state.mark_as_failed(format(_('Failed to create project from template: %{reason}'), reason: reason))
      rescue StandardError => e
        ::Gitlab::ErrorTracking.track_exception(e, project_id: project_id)
      end

      attr_reader :params

      def initialize(export_into_project_id:)
        super

        @params = {}
      end

      protected

      def strategy_execute
        return unless export_into_project_exists?

        ensure_template_export_present!
        prepare_template_environment(export_file, current_user)

        set_import_attributes
        attach_template_to_new_project

        ::RepositoryImportWorker.new.perform(export_into_project_id)
      ensure
        export_file.close if export_file.respond_to?(:close)
      end

      def handle_failure(error)
        self.class.mark_destination_failed(export_into_project_id, error)
      end

      def export_file
        project.export_file(current_user)&.file
      end
      strong_memoize_attr :export_file

      def set_import_attributes
        ::Project.update(export_into_project_id, params.except(:import_export_upload))
      end

      def ensure_template_export_present!
        return if template_export_exists?

        raise TemplateExportMissingError, _('The template export file is missing')
      end

      def template_export_exists?
        export_file&.exists?
      rescue ::Excon::Error => e
        # Excon messages can include hosts and headers, so they stay out of the user-visible error.
        ::Gitlab::ErrorTracking.track_exception(e, project_id: export_into_project_id)

        false
      end

      def attach_template_to_new_project
        import_export_upload = params[:import_export_upload]
        import_export_upload.project_id = export_into_project_id
        import_export_upload.save!
      rescue ActiveRecord::RecordInvalid
        destination_project.import_state.mark_as_failed(
          import_export_upload.errors.full_messages.to_sentence
        )

        raise
      end

      # rubocop: disable CodeReuse/ActiveRecord -- override predates class move
      def export_into_project_exists?
        ::Project.exists?(export_into_project_id)
      end
      # rubocop: enable CodeReuse/ActiveRecord

      def destination_project
        ::Project.find_by_id(export_into_project_id)
      end
      strong_memoize_attr :destination_project
    end
  end
end

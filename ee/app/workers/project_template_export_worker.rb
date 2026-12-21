# frozen_string_literal: true

# ProjectTemplateExportWorker is identical to ProjectExportWorker
# with the only exception of having higher urgency (low instead of throttled)
# and separate queue in order to allow users to create projects
# from custom templates faster, without getting stuck in the queue,
# since project_export queue can get congested by export requests
# which significantly delays project creation from custom templates.
class ProjectTemplateExportWorker < ProjectExportWorker # rubocop:disable Scalability/IdempotentWorker
  extend ::Gitlab::Utils::Override

  feature_category :importers
  loggable_arguments 2, 3
  sidekiq_options retry: false, dead: false
  sidekiq_options status_expiration: StuckExportJobsWorker::EXPORT_JOBS_EXPIRATION

  override :perform
  def perform(current_user_id, project_id, after_export_strategy = {}, params = {})
    destination_project_id = after_export_strategy&.dig('export_into_project_id')

    super
  rescue StandardError => e
    Import::AfterExportStrategies::CustomTemplateExportImportStrategy
      .mark_destination_failed(destination_project_id, e)

    raise
  end
end

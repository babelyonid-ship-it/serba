# frozen_string_literal: true

module ServiceDesk
  class ServiceDeskSettingChangesAuditor < ::AuditEvents::BaseChangesAuditor
    AUDITED_COLUMNS = {
      add_external_participants_from_cc: 'add external participants from CC',
      outgoing_name: 'outgoing name'
    }.freeze

    def initialize(current_user, settings, project)
      @project = project

      super(current_user, settings)
    end

    def execute
      AUDITED_COLUMNS.each do |column, as|
        next unless should_audit?(column)

        audit_changes(column, as: as, entity: @project, model: model, event_type: "service_desk_#{column}_updated")
      end

      nil
    end

    def attributes_from_auditable_model(column)
      {
        from: model.previous_changes[column].first,
        to: model.previous_changes[column].last,
        target_details: @project.full_path
      }
    end
  end
end

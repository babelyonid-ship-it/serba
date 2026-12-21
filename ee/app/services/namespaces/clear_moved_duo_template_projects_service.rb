# frozen_string_literal: true

module Namespaces
  class ClearMovedDuoTemplateProjectsService
    def initialize(settings)
      @settings = settings
    end

    def execute
      moved_pairs = load_moved_pairs

      return if moved_pairs.empty?

      cleared_namespace_ids = clear_duo_template_projects(moved_pairs)

      ::ActiveRecord.after_all_transactions_commit do
        moved_pairs.slice(*cleared_namespace_ids).each do |namespace_id, project_id|
          log_cleared_duo_template_project(namespace_id, project_id)
        end
      end
    end

    private

    attr_reader :settings

    def load_moved_pairs
      settings.with_duo_template_project_and_namespace
        .reject(&:checked_duo_template_project)
        .to_h { |setting| [setting.namespace_id, setting.duo_template_project_id] }
    end

    def clear_duo_template_projects(moved_pairs)
      moved_settings = settings.with_namespace_and_duo_template_project_pairs(moved_pairs.to_a)
      arel_table = moved_settings.arel_table
      connection = moved_settings.connection

      stmt = Arel::UpdateManager.new
      stmt.table(arel_table)
      stmt.set(arel_table[:duo_template_project_id] => nil)
      stmt.wheres = moved_settings.arel.constraints

      sql = "#{connection.to_sql(stmt)} RETURNING namespace_id"

      connection.exec_query(sql, "#{self.class.name} Clear Duo template projects").rows.flatten
    end

    def log_cleared_duo_template_project(namespace_id, project_id)
      ::Gitlab::AppJsonLogger.info(
        Labkit::Fields::CLASS_NAME => self.class.name,
        message: 'Cleared a Duo template project that moved out of its namespace',
        event: 'duo_template_project_cleared',
        Labkit::Fields::GL_NAMESPACE_ID => namespace_id,
        Labkit::Fields::GL_PROJECT_ID => project_id
      )
    end
  end
end

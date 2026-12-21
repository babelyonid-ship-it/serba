# frozen_string_literal: true

class RenameAttachScanProfileToolRules < Gitlab::Database::Migration[2.4]
  milestone '19.7'

  disable_ddl_transaction!
  restrict_gitlab_migration gitlab_schema: :gitlab_main_org

  OLD_NAME = 'attach_scan_profile'
  NEW_NAME = 'attach_security_scan_profile'
  NEW_SOURCE = 'gitlab'
  ACCESS_COLUMNS = %i[web_access local_access background_access].freeze
  DIRECT_COLUMNS = %i[web_access local_access].freeze
  FALLBACK_COLUMNS = %i[background_access messaging_access].freeze
  DENY = 2

  class MigrationAiToolRule < MigrationRecord
    include EachBatch

    self.table_name = 'ai_tool_rules'
  end

  def up
    namespace_ids = Set.new

    MigrationAiToolRule.where(tool_name: OLD_NAME).each_batch(of: 100) do |relation|
      relation.each do |rule|
        namespace_ids << rule.namespace_id
        existing_rule = find_existing_rule(rule)

        if existing_rule
          merge_into_existing(rule, existing_rule)
        else
          begin
            rule.update_columns(tool_name: NEW_NAME, tool_source: NEW_SOURCE)
          rescue ActiveRecord::RecordNotUnique
            # Post-deploy migration: an attach_security_scan_profile row can be created concurrently,
            # between find_existing_rule above and this update.
            existing_rule = find_existing_rule(rule)
            raise unless existing_rule

            merge_into_existing(rule, existing_rule)
          end
        end
      end
    end

    namespace_ids.each { |namespace_id| clamp_project_rules_to_namespace_rule(namespace_id) }
  end

  def down
    # no-op: renamed rows can't be distinguished from rows already named attach_security_scan_profile
    # before this ran, and merged/deleted rows can't be split back apart
  end

  private

  def find_existing_rule(old_rule)
    MigrationAiToolRule.find_by(
      namespace_id: old_rule.namespace_id,
      project_id: old_rule.project_id,
      tool_name: NEW_NAME
    )
  end

  def clamp_project_rules_to_namespace_rule(namespace_id)
    namespace_rule = MigrationAiToolRule.find_by(namespace_id: namespace_id, project_id: nil, tool_name: NEW_NAME)
    return unless namespace_rule

    project_rules = MigrationAiToolRule.where(namespace_id: namespace_id, tool_name: NEW_NAME)
      .where.not(project_id: nil)

    project_rules.each_batch(of: 100) do |relation|
      relation.each do |rule|
        clamped = DIRECT_COLUMNS.each_with_object({}) do |column, changes|
          next if rule[column].nil? || namespace_rule[column].nil?

          changes[column] = namespace_rule[column] if namespace_rule[column] > rule[column]
        end

        FALLBACK_COLUMNS.each do |column|
          value = clamped_fallback_access(rule, namespace_rule, column, clamped[:web_access])
          clamped[column] = value if value
        end

        rule.update_columns(clamped) if clamped.any?
      end
    end
  end

  def merge_into_existing(old_rule, existing_rule)
    # Per column, the stricter set value wins (higher is stricter), so a Deny on either tool is never
    # loosened. An unset column takes the other row's value, as it would after a plain rename.
    merged = DIRECT_COLUMNS.index_with { |column| [existing_rule[column], old_rule[column]].compact.max }
    FALLBACK_COLUMNS.each { |column| merged[column] = merged_fallback_access(column, existing_rule, old_rule) }

    existing_rule.update_columns(merged)
    old_rule.delete

    Gitlab::AppLogger.warn(
      message: "Merged attach_scan_profile ai_tool_rules row into attach_security_scan_profile row " \
        "for the same namespace/project",
      ai_tool_rule_id: old_rule.id,
      deleted_rule_access: old_rule.slice(*ACCESS_COLUMNS, :messaging_access),
      Labkit::Fields::GL_NAMESPACE_ID => old_rule.namespace_id,
      Labkit::Fields::GL_PROJECT_ID => old_rule.project_id
    )
  end

  def merged_fallback_access(column, *rules)
    return if rules.all? { |rule| rule[column].nil? }

    rules.filter_map { |rule| effective_access(rule, column) }.max
  end

  def clamped_fallback_access(rule, namespace_rule, column, raised_web_access)
    floor = effective_access(namespace_rule, column)
    return (floor if floor && floor > rule[column]) if rule[column]
    return unless raised_web_access

    enforced = [effective_access(rule, column), floor].compact.max
    enforced unless enforced == effective_access({ web_access: raised_web_access }, column)
  end

  # @note Matches Ai::ToolRule#effective_messaging_access and #effective_background_access.
  def effective_access(rule, column)
    case column
    when :messaging_access then rule[:messaging_access] || rule[:web_access]
    when :background_access then rule[:background_access] || (DENY if rule[:web_access].to_i > 0)
    end
  end
end

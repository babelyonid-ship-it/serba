# frozen_string_literal: true

class ResetNotesUpdateLimitCreatedByDefault < Gitlab::Database::Migration[2.4]
  restrict_gitlab_migration gitlab_schema: :gitlab_main
  milestone '19.8'

  FLAG_NAME = 'notes_update_rate_limit'
  PREVIOUS_DEFAULT = 300

  def up
    # Settings rows created on 19.7 stored the old default of 300, hidden by the flag.
    # GitLab.com stores 300 on purpose. Checking the host too keeps it safe if the flag is deleted first.
    return if Gitlab.com_except_jh? || flag_enabled?

    execute(<<~SQL)
      UPDATE application_settings
      SET rate_limits = rate_limits - 'notes_update_limit',
      updated_at = NOW()
      WHERE id = (SELECT MAX(id) FROM application_settings)
      AND rate_limits @> '{"notes_update_limit": #{PREVIOUS_DEFAULT}}'
    SQL
  end

  def down
    # no-op: we can't tell which rows held the previous default.
  end

  private

  def flag_enabled?
    feature_gates.where(feature_key: FLAG_NAME, key: 'boolean', value: 'true').exists?
  end
end

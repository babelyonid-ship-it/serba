# frozen_string_literal: true

class ResetMergeRequestsRebaseLimitCreatedByDefault < Gitlab::Database::Migration[2.4]
  restrict_gitlab_migration gitlab_schema: :gitlab_main
  milestone '19.8'

  FLAG_NAME = 'merge_requests_rebase_rate_limit'
  PREVIOUS_DEFAULT = 30

  def up
    # Settings rows created on 19.6 and 19.7 stored the old default of 30, hidden by the flag.
    # GitLab.com stores 30 on purpose, and instances with the flag on for anyone enforce it today.
    return if Gitlab.com_except_jh? || flag_enabled?

    execute(<<~SQL)
      UPDATE application_settings
      SET rate_limits = rate_limits - 'merge_requests_rebase_limit',
      updated_at = NOW()
      WHERE id = (SELECT MAX(id) FROM application_settings)
      AND rate_limits @> '{"merge_requests_rebase_limit": #{PREVIOUS_DEFAULT}}'
    SQL
  end

  def down
    # no-op: we can't tell which rows held the previous default.
  end

  private

  def flag_enabled?
    feature_gates.where(feature_key: FLAG_NAME)
      .where.not(key: 'boolean', value: 'false')
      .where.not(key: %w[percentage_of_actors percentage_of_time], value: '0')
      .exists?
  end
end

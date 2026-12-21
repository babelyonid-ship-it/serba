# frozen_string_literal: true

class SeedApplicationSettingsInstanceUuid < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  restrict_gitlab_migration gitlab_schema: :gitlab_main_cell_setting

  UUID_NAMESPACE_IDS = {
    development: 'a143e9e2-41b3-47bc-9a19-081d089229f4',
    test: 'a143e9e2-41b3-47bc-9a19-081d089229f4',
    staging: 'a6930898-a1b2-4365-ab18-12aa474d9b26',
    production: '58dc0f06-936c-43b3-93bb-71693f1b6570'
  }.freeze

  class ApplicationSetting < MigrationRecord
    self.table_name = 'application_settings'

    encrypts :instance_uuid
  end

  def up
    ApplicationSetting.reset_column_information

    ApplicationSetting.where(instance_uuid: nil).find_each do |setting|
      setting.update_column(:instance_uuid, derived_instance_uuid)
    end
  end

  def down
    # no-op: the schema migration's down drops the column.
  end

  private

  def derived_instance_uuid
    current_secret = Settings.db_key_base_keys.last[0..31]
    instance_id = Digest::SHA256.base64digest("instance#{current_secret}")

    Digest::UUID.uuid_v5(UUID_NAMESPACE_IDS.fetch(Rails.env.to_sym), instance_id)
  end
end

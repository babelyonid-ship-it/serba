# frozen_string_literal: true

class AddInstanceUuidToApplicationSettings < Gitlab::Database::Migration[2.4]
  milestone '19.8'
  disable_ddl_transaction!

  CONSTRAINT_NAME = 'check_application_settings_instance_uuid_size'

  def up
    with_lock_retries do
      add_column :application_settings, :instance_uuid, :jsonb, null: true, if_not_exists: true
    end

    add_check_constraint :application_settings, 'octet_length(instance_uuid::text) <= 1024', CONSTRAINT_NAME
  end

  def down
    remove_check_constraint :application_settings, CONSTRAINT_NAME

    with_lock_retries do
      remove_column :application_settings, :instance_uuid, if_exists: true
    end
  end
end

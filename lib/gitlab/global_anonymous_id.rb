# frozen_string_literal: true

module Gitlab
  module GlobalAnonymousId
    UNKNOWN_ID = 'unknown'

    # @note Globally unique, so that we can anonymously identify even self-managed users and instances that make
    #   requests into GitLab infrastructure.
    def self.user_id(user)
      user_id = user&.id

      return UNKNOWN_ID unless user_id
      raise ArgumentError, 'must pass a user instance' unless user.is_a?(User)

      Gitlab::CryptoHelper.sha256("#{instance_id}#{user_id}")
    end

    def self.instance_uuid
      settings = ::Gitlab::CurrentSettings.current_application_settings
      return derived_instance_uuid unless stores_instance_uuid?(settings)

      decrypted_instance_uuid(settings) || store_instance_uuid(settings)
    end

    def self.instance_id
      ::Gitlab::CurrentSettings.uuid.presence || GITLAB_INSTANCE_UUID_NOT_SET
    end

    # @note The value each instance used before it was stored, from the current `db_key_base` key. The key peppers
    #   the value so that databases cloned onto unrelated secrets get distinct values.
    def self.derived_instance_uuid
      ::Gitlab::UUID.v5(::Gitlab::CryptoHelper.sha256('instance'))
    end
    private_class_method :derived_instance_uuid

    def self.stores_instance_uuid?(settings)
      settings.is_a?(::ApplicationSetting) && settings.persisted? && settings.has_attribute?(:instance_uuid) &&
        ::ApplicationSetting.columns_hash.key?('instance_uuid')
    end
    private_class_method :stores_instance_uuid?

    def self.decrypted_instance_uuid(settings)
      settings.instance_uuid.presence
    rescue ActiveRecord::Encryption::Errors::Decryption
      nil
    end
    private_class_method :decrypted_instance_uuid

    # @note The row lock makes the first writer win, so processes that derive different values can't overwrite
    #   each other. A Geo secondary site's database is read-only and gets the primary site's value.
    def self.store_instance_uuid(settings)
      derived_uuid = derived_instance_uuid
      return derived_uuid if ::Gitlab::Database.read_only?

      # Locks a fresh copy, because the shared cached record may hold unsaved changes, which with_lock rejects.
      # with_lock reloads it, so a value another process stored in the meantime wins.
      row = ::ApplicationSetting.find(settings.id)
      uuid = decrypted_instance_uuid(row)
      # A row lock taken inside the caller's transaction is held until that transaction commits.
      return derived_uuid if uuid.nil? && ::ApplicationSetting.inside_transaction?

      uuid ||= row.with_lock do
        decrypted_instance_uuid(row) || write_instance_uuid(row, derived_uuid)
      end

      ::Gitlab::CurrentSettings.expire_current_application_settings
      uuid
    rescue ActiveRecord::ActiveRecordError, ActiveRecord::Encryption::Errors::Base => e
      ::Gitlab::ErrorTracking.track_exception(e)
      derived_uuid
    end
    private_class_method :store_instance_uuid

    def self.write_instance_uuid(settings, uuid)
      unless settings.instance_uuid_before_type_cast.nil?
        ::Gitlab::AppLogger.warn(
          message: 'Could not decrypt the stored instance UUID, replacing it with a newly derived value',
          Labkit::Fields::ERROR_TYPE => ActiveRecord::Encryption::Errors::Decryption.name
        )
      end

      settings.update_column(:instance_uuid, uuid)
      uuid
    end
    private_class_method :write_instance_uuid
  end
end

Gitlab::GlobalAnonymousId.prepend_mod

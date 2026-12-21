# frozen_string_literal: true

module DbKeyBaseHelpers
  # The last key is the current one, as in `db_key_base` configuration.
  def stub_db_key_base_keys(*keys)
    allow(Settings).to receive(:db_key_base_keys).and_return(keys)
    # KeyProvider memoizes providers built from the previous keys
    allow(Gitlab::Encryption::KeyProvider.instance).to receive(:providers).and_return({})
  end

  def create_with_key(key)
    stub_db_key_base_keys(key)
    yield
  end

  # @note The keys of the `encrypts` attributes without their own key provider. The last key is the
  #   current one, as in `active_record_encryption_primary_key` configuration. The SHA-1 previous scheme
  #   from `support_sha1_for_non_deterministic_encryption` keeps the configured key, so a value on that
  #   key still decrypts: check the message header's key ID to tell that a value was re-encrypted.
  def stub_active_record_encryption_keys(*keys)
    allow(ActiveRecord::Encryption).to receive(:key_provider).and_return(active_record_encryption_key_provider(*keys))
  end

  # @note A provider tags its encryption key with its ID and a tag can't be set twice, so it gets copies.
  def active_record_encryption_key_provider(*keys)
    ActiveRecord::Encryption::KeyProvider.new(keys.map { |key| ActiveRecord::Encryption::Key.new(key.secret) })
  end

  def create_with_active_record_encryption_key(key)
    stub_active_record_encryption_keys(key)
    yield
  end

  # @note 32 bytes, the key size of AES-256-GCM
  def new_active_record_encryption_key
    ActiveRecord::Encryption::Key.new(SecureRandom.random_bytes(32))
  end

  # @note Another key with the same 16-bit ID, to test what the key ID alone can't tell apart
  def active_record_encryption_key_with_id_of(key)
    (0..).lazy
      .map { |index| ActiveRecord::Encryption::Key.new(Digest::SHA256.digest("#{key.id}-#{index}")) }
      .find { |candidate| candidate.id == key.id && candidate.secret != key.secret }
  end

  def count_decrypts(record_class)
    count = 0
    allow(record_class).to receive(:attr_encrypted_decrypt).and_wrap_original do |method, *args|
      count += 1
      method.call(*args)
    end

    yield

    count
  end
end

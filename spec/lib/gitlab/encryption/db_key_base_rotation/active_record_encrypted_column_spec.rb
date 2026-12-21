# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Encryption::DbKeyBaseRotation::ActiveRecordEncryptedColumn, feature_category: :cell do
  using RSpec::Parameterized::TableSyntax

  include DbKeyBaseHelpers

  subject(:column) { described_class.new(Import::UserCredential, :access_token) }

  # Read before any example stubs the keys
  let!(:old_key) { ActiveRecord::Encryption.key_provider.encryption_key }
  let(:new_key) { new_active_record_encryption_key }
  let(:token) { 'gho_token' }

  def model_encrypting(before_encrypts: nil, **options)
    Class.new(ApplicationRecord) do
      self.table_name = 'import_user_credentials'

      def self.name
        'Import::UserCredentialCopy'
      end

      class_exec(&before_encrypts) if before_encrypts
      encrypts :access_token, **options
    end
  end

  def create_credential(key)
    create_with_active_record_encryption_key(key) { create(:import_user_credential, access_token: token) }
  end

  def stored_values(credential)
    value = ActiveRecord::Encryption.without_encryption do
      Import::UserCredential.where(id: credential.id).pick(:access_token)
    end

    { 'access_token' => value }
  end

  def write(credential, values)
    ActiveRecord::Encryption.without_encryption do
      Import::UserCredential.where(id: credential.id).update_all(values)
    end
  end

  # @note Writes a value encrypted outside the model, as a scheme or key it no longer has would have.
  def write_ciphertext(credential, plaintext, key_provider)
    ciphertext = ActiveRecord::Encryption::Encryptor.new.encrypt(plaintext, key_provider: key_provider)
    write(credential, 'access_token' => Gitlab::Json::SafeParser.parse(ciphertext))
  end

  def raw_ciphertext(credential)
    # Aliased, or the attribute type would decrypt it
    Import::UserCredential.where(id: credential.id).pick(Arel.sql('access_token::text AS raw_access_token'))
  end

  def raw_plaintext(credential, key)
    ActiveRecord::Encryption::Encryptor.new.decrypt(
      raw_ciphertext(credential), key_provider: active_record_encryption_key_provider(key))
  end

  def reencrypt_and_write(credential)
    column.reencrypt(stored_values(credential)).tap { |new_values| write(credential, new_values) if new_values }
  end

  def token_with_new_key_only(credential)
    stub_active_record_encryption_keys(new_key)

    Import::UserCredential.find(credential.id).access_token
  end

  describe '.supported?' do
    it 'supports an attribute encrypted with the default scheme' do
      expect(described_class.supported?(Import::UserCredential, :access_token)).to be(true)
    end

    it 'supports an attribute with a previous key provider' do
      model = model_encrypting(previous: { key_provider: active_record_encryption_key_provider(old_key) })

      expect(described_class.supported?(model, :access_token)).to be(true)
    end

    it 'supports an attribute normalized after it is encrypted' do
      expect(described_class.supported?(Notifications::MobileDevicePushSubscription, :device_token)).to be(true)
    end

    it 'does not support an attribute normalized before it is encrypted' do
      model = model_encrypting(before_encrypts: -> { normalizes :access_token, with: ->(token) { token.downcase } })

      expect(described_class.supported?(model, :access_token)).to be(false)
    end

    it 'does not support an attribute that is not encrypted' do
      expect(described_class.supported?(Import::UserCredential, :provider_host)).to be(false)
    end

    where(:options) do
      [
        [{ deterministic: true }],
        [{ downcase: true }],
        [{ compress: false }],
        [{ previous: { compress: false } }],
        [{ key_provider: ActiveRecord::Encryption::EnvelopeEncryptionKeyProvider.new }]
      ]
    end

    with_them do
      it 'does not support it' do
        expect(described_class.supported?(model_encrypting(**options), :access_token)).to be(false)
      end
    end
  end

  describe '.new' do
    it 'raises for an attribute it does not support' do
      expect { described_class.new(Import::UserCredential, :provider_host) }
        .to raise_error(ArgumentError, "Import::UserCredential#provider_host can't be re-encrypted from its ciphertext")
    end
  end

  describe '#columns' do
    it 'is the attribute column' do
      expect(column.columns).to eq(%w[access_token])
    end
  end

  describe '#definition' do
    it 'is the cast type and the scheme, with the previous schemes' do
      expect(column.definition).to match(
        cast_type: 'ActiveRecord::ConnectionAdapters::PostgreSQL::OID::Jsonb',
        scheme: {
          key_provider: 'ActiveRecord::Encryption::DerivedSecretKeyProvider',
          key_digests: [OpenSSL::Digest::SHA256.hexdigest(old_key.secret)],
          deterministic: false,
          # The SHA-1 key derivation scheme, from `support_sha1_for_non_deterministic_encryption`
          previous_schemes: [a_hash_including(deterministic: false)]
        }
      )
    end

    it 'is the same for another model encrypting the column the same way' do
      expect(described_class.new(model_encrypting, :access_token).definition).to eq(column.definition)
    end

    it 'differs for another model with a key of its own' do
      expect(described_class.new(model_encrypting(key: SecureRandom.hex(16)), :access_token).definition)
        .not_to eq(column.definition)
    end

    it 'differs for another model with a key of its own that has the same ID' do
      key = new_active_record_encryption_key
      first, second = [key, active_record_encryption_key_with_id_of(key)].map do |model_key|
        model = model_encrypting(key_provider: active_record_encryption_key_provider(model_key))
        described_class.new(model, :access_token).definition
      end

      expect(first).not_to eq(second)
    end

    it 'has no key digests for a previous key provider without fixed keys' do
      model = model_encrypting(previous: { key_provider: ActiveRecord::Encryption::EnvelopeEncryptionKeyProvider.new })

      expect(described_class.new(model, :access_token).definition.dig(:scheme, :previous_schemes))
        .to include(key_provider: 'ActiveRecord::Encryption::EnvelopeEncryptionKeyProvider', key_digests: nil,
          deterministic: false, previous_schemes: [])
    end

    it 'differs for another model with a previous scheme' do
      model = model_encrypting(previous: { key_provider: active_record_encryption_key_provider(old_key) })

      expect(described_class.new(model, :access_token).definition).not_to eq(column.definition)
    end
  end

  describe '#reencrypt' do
    where(:stored) { [nil, '', {}] }

    with_them do
      it 'skips an empty value' do
        expect(column.reencrypt('access_token' => stored)).to be_nil
      end
    end

    context 'when the value is the column default' do
      let(:model) { model_encrypting }

      # Built first, as it loads the schema the stub below changes
      subject!(:column) { described_class.new(model, :access_token) }

      it 'skips it, as the attribute type does not decrypt it' do
        credential = create_credential(old_key)
        stub_active_record_encryption_keys(old_key, new_key)
        stored = stored_values(credential)
        default = model.type_for_attribute(:access_token).cast_type.serialize(stored['access_token'])
        column_with_default = instance_double(ActiveRecord::ConnectionAdapters::Column, default: default)
        allow(model).to receive(:columns_hash).and_wrap_original do |method|
          method.call.merge('access_token' => column_with_default)
        end

        expect(column.reencrypt(stored)).to be_nil
      end
    end

    context 'when the current key encrypted the value' do
      it 'skips it' do
        credential = create_credential(new_key)
        stub_active_record_encryption_keys(old_key, new_key)

        expect(column.reencrypt(stored_values(credential))).to be_nil
      end
    end

    context 'when an older key encrypted the value' do
      let!(:credential) { create_credential(old_key) }

      before do
        stub_active_record_encryption_keys(old_key, new_key)
      end

      it 'returns the value encrypted with the current key', :aggregate_failures do
        new_values = reencrypt_and_write(credential)

        expect(new_values.keys).to eq(%w[access_token])
        expect(Gitlab::Json::SafeParser.parse(raw_ciphertext(credential)).dig('h', 'i'))
          .to eq(Base64.strict_encode64(new_key.id))
        expect(token_with_new_key_only(credential)).to eq(token)
      end

      it 'returns the value as the attribute type reads it without encryption' do
        expect(column.reencrypt(stored_values(credential))['access_token']).to be_a(Hash)
      end

      it 'skips it once re-encrypted' do
        reencrypt_and_write(credential)

        expect(column.reencrypt(stored_values(credential))).to be_nil
      end
    end

    context 'when an older key has the same ID as the current key' do
      let(:old_key) { active_record_encryption_key_with_id_of(new_key) }

      it 're-encrypts a value on the older key', :aggregate_failures do
        credential = create_credential(old_key)
        stub_active_record_encryption_keys(old_key, new_key)

        expect(reencrypt_and_write(credential)).to be_present
        expect(token_with_new_key_only(credential)).to eq(token)
      end

      it 'skips a value on the current key' do
        credential = create_credential(new_key)
        stub_active_record_encryption_keys(old_key, new_key)

        expect(column.reencrypt(stored_values(credential))).to be_nil
      end
    end

    context 'when the value has no key reference' do
      # Keys that were never used with key references, which they keep in their public tags
      let(:old_key) { new_active_record_encryption_key }

      def create_without_key_reference(key)
        allow(ActiveRecord::Encryption.config).to receive(:store_key_references).and_return(false)
        create_credential(key).tap do |credential|
          expect(Gitlab::Json::SafeParser.parse(raw_ciphertext(credential))['h']).not_to have_key('i')
        end
      ensure
        allow(ActiveRecord::Encryption.config).to receive(:store_key_references).and_call_original
      end

      it 're-encrypts a value on an older key', :aggregate_failures do
        credential = create_without_key_reference(old_key)
        stub_active_record_encryption_keys(old_key, new_key)

        expect(reencrypt_and_write(credential)).to be_present
        expect(token_with_new_key_only(credential)).to eq(token)
      end

      it 'skips a value on the current key' do
        credential = create_without_key_reference(new_key)
        stub_active_record_encryption_keys(old_key, new_key)

        expect(column.reencrypt(stored_values(credential))).to be_nil
      end
    end

    context 'when a previous scheme encrypted the value' do
      let(:legacy_provider) { active_record_encryption_key_provider(new_active_record_encryption_key) }

      subject(:column) do
        described_class.new(model_encrypting(previous: { key_provider: legacy_provider }), :access_token)
      end

      it 'returns the value encrypted with the current scheme', :aggregate_failures do
        credential = create_credential(new_key)
        write_ciphertext(credential, token.to_json, legacy_provider)
        stub_active_record_encryption_keys(new_key)

        expect(reencrypt_and_write(credential)).to be_present
        expect(token_with_new_key_only(credential)).to eq(token)
      end
    end

    context 'when the plaintext is serialized differently from how the attribute type would' do
      # A JSON round trip would turn the escape into `t`
      let(:plaintext) { '"gho_\u0074oken"' }

      it 'is not what a JSON round trip gives' do
        expect(Gitlab::Json.generate(Gitlab::Json::SafeParser.parse(plaintext))).not_to eq(plaintext)
      end

      it 're-encrypts its bytes as they are', :aggregate_failures do
        credential = create_credential(new_key)
        write_ciphertext(credential, plaintext, active_record_encryption_key_provider(old_key))
        stub_active_record_encryption_keys(old_key, new_key)

        reencrypt_and_write(credential)

        expect(raw_plaintext(credential, new_key)).to eq(plaintext)
        expect(token_with_new_key_only(credential)).to eq(token)
      end
    end

    context 'when no key decrypts the value' do
      it 'raises a decryption error' do
        credential = create_credential(new_active_record_encryption_key)
        stub_active_record_encryption_keys(old_key, new_key)

        expect { column.reencrypt(stored_values(credential)) }.to raise_error(
          Gitlab::Encryption::DbKeyBaseRotation::UndecryptableError,
          "Import::UserCredential#access_token doesn't decrypt with any key"
        )
      end
    end

    context 'when the new value does not decrypt with the current key' do
      it 'raises a round-trip error' do
        credential = create_credential(old_key)
        stub_active_record_encryption_keys(old_key, new_key)

        allow_next_instance_of(ActiveRecord::Encryption::Encryptor) do |encryptor|
          allow(encryptor).to receive(:encrypt).and_wrap_original do |method, plaintext, **options|
            method.call(plaintext, **options, key_provider: active_record_encryption_key_provider(old_key))
          end
        end

        expect { column.reencrypt(stored_values(credential)) }.to raise_error(
          Gitlab::Encryption::DbKeyBaseRotation::RoundTripError,
          "Import::UserCredential#access_token doesn't decrypt after re-encryption"
        )
      end
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Encryption::DbKeyBaseRotation::ActiveRecordEncryptedColumn, feature_category: :cell do
  include DbKeyBaseHelpers

  # Read before any example stubs the keys
  let!(:old_key) { ActiveRecord::Encryption.key_provider.encryption_key }
  let(:new_key) { new_active_record_encryption_key }

  def stored_values(model, attribute, record)
    value = ActiveRecord::Encryption.without_encryption { model.where(id: record.id).pick(attribute) }

    { attribute.to_s => value }
  end

  def write(model, record, values)
    ActiveRecord::Encryption.without_encryption { model.where(id: record.id).update_all(values) }
  end

  def raw_ciphertext(model, attribute, record)
    # Aliased, or the attribute type would decrypt it
    model.where(id: record.id).pick(Arel.sql("#{attribute}::text AS raw_#{attribute}"))
  end

  def decrypt(ciphertext, key)
    ActiveRecord::Encryption::Encryptor.new.decrypt(ciphertext,
      key_provider: active_record_encryption_key_provider(key))
  end

  describe '#reencrypt' do
    context 'with a JSON attribute' do
      subject(:column) { described_class.new(Ai::ActiveContext::Connection, :options) }

      let!(:connection) do
        create_with_active_record_encryption_key(old_key) do
          create(:ai_active_context_connection, options: { url: 'https://example.com', token: 'secret' })
        end
      end

      # Spaces and an escape that a JSON round trip would drop
      let(:plaintext) { '{"url": "https://example.com",  "token": "s\u0065cret"}' }

      before do
        ciphertext = ActiveRecord::Encryption::Encryptor.new.encrypt(plaintext,
          key_provider: active_record_encryption_key_provider(old_key))
        write(Ai::ActiveContext::Connection, connection, 'options' => Gitlab::Json::SafeParser.parse(ciphertext))
      end

      it 'is not what a JSON round trip gives' do
        expect(Gitlab::Json.generate(Gitlab::Json::SafeParser.parse(plaintext))).not_to eq(plaintext)
      end

      it 'keeps the serialized bytes', :aggregate_failures do
        stub_active_record_encryption_keys(old_key, new_key)

        write(Ai::ActiveContext::Connection, connection,
          column.reencrypt(stored_values(Ai::ActiveContext::Connection, :options, connection)))

        expect(decrypt(raw_ciphertext(Ai::ActiveContext::Connection, :options, connection), new_key)).to eq(plaintext)

        stub_active_record_encryption_keys(new_key)
        expect(Ai::ActiveContext::Connection.find(connection.id).options)
          .to include('url' => 'https://example.com', 'token' => 'secret')
      end
    end

    context 'with a value on the envelope encryption scheme that CloudConnector::Keys moved off' do
      subject(:column) { described_class.new(CloudConnector::Keys, :secret_key) }

      let(:pem) { OpenSSL::PKey::RSA.new(2048).to_pem }
      let!(:keys) { create(:cloud_connector_keys, secret_key: pem) }

      def header(keys)
        Gitlab::Json::SafeParser.parse(raw_ciphertext(CloudConnector::Keys, :secret_key, keys))['h']
      end

      before do
        envelope = CloudConnector::Keys.type_for_attribute(:secret_key).previous_schemes.map(&:key_provider)
          .find { |provider| provider.is_a?(ActiveRecord::Encryption::EnvelopeEncryptionKeyProvider) }
        ciphertext = ActiveRecord::Encryption::Encryptor.new.encrypt(pem.to_json, key_provider: envelope)
        write(CloudConnector::Keys, keys, 'secret_key' => Gitlab::Json::SafeParser.parse(ciphertext))
      end

      it 'moves it to the current scheme', :aggregate_failures do
        expect(header(keys)).to have_key('k')

        write(CloudConnector::Keys, keys,
          column.reencrypt(stored_values(CloudConnector::Keys, :secret_key, keys)))

        expect(header(keys)).not_to have_key('k')
        expect(CloudConnector::Keys.find(keys.id).secret_key).to eq(pem)
        expect(column.reencrypt(stored_values(CloudConnector::Keys, :secret_key, keys))).to be_nil
      end
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::GlobalAnonymousId, feature_category: :code_suggestions do
  let(:user) { build(:user, id: 1) }
  let(:uuid1) { 'abcDEF' }
  let(:uuid2) { 'abcXYZ' }

  describe '.instance_id' do
    it 'is stable for the same UUID' do
      expect(Gitlab::CurrentSettings).to receive(:uuid).twice.and_return(uuid1)

      instance_id_1 = described_class.instance_id
      instance_id_2 = described_class.instance_id

      expect(instance_id_1).to be_instance_of(String)
      expect(instance_id_2).to eq(instance_id_1)
    end

    it 'is different across different instance UUIDs' do
      expect(Gitlab::CurrentSettings).to receive(:uuid).ordered.and_return(uuid1)
      expect(Gitlab::CurrentSettings).to receive(:uuid).ordered.and_return(uuid2)

      instance_id_1 = described_class.instance_id
      instance_id_2 = described_class.instance_id

      expect(instance_id_1).to be_instance_of(String)
      expect(instance_id_2).to be_instance_of(String)
      expect(instance_id_2).not_to eq(instance_id_1)
    end

    it 'is uuid-not-set if instance UUID is not set' do
      expect(Gitlab::CurrentSettings).to receive(:uuid).at_least(:once).and_return(nil)

      instance_id = described_class.instance_id

      expect(instance_id).to eq('uuid-not-set')
    end

    it 'is uuid-not-set if instance UUID is blank' do
      expect(Gitlab::CurrentSettings).to receive(:uuid).at_least(:once).and_return('')

      instance_id = described_class.instance_id

      expect(instance_id).to eq('uuid-not-set')
    end
  end

  describe '.user_id' do
    it 'is stable for the same user and instance UUID' do
      expect(Gitlab::CurrentSettings).to receive(:uuid).twice.and_return(uuid1)

      user_id_1 = described_class.user_id(user)
      user_id_2 = described_class.user_id(user)

      expect(user_id_1).to be_instance_of(String)
      expect(user_id_2).to eq(user_id_1)
    end

    it 'is different for the same user but different instance UUIDs' do
      expect(Gitlab::CurrentSettings).to receive(:uuid).ordered.and_return(uuid1)
      expect(Gitlab::CurrentSettings).to receive(:uuid).ordered.and_return(uuid2)

      user_id_1 = described_class.user_id(user)
      user_id_2 = described_class.user_id(user)

      expect(user_id_1).to be_instance_of(String)
      expect(user_id_2).to be_instance_of(String)
      expect(user_id_2).not_to eq(user_id_1)
    end

    it 'is different for different users but same instance UUID' do
      expect(Gitlab::CurrentSettings).to receive(:uuid).twice.and_return(uuid1)

      user_id_1 = described_class.user_id(user)
      user_id_2 = described_class.user_id(build(:user, id: 2))

      expect(user_id_1).to be_instance_of(String)
      expect(user_id_2).to be_instance_of(String)
      expect(user_id_2).not_to eq(user_id_1)
    end

    it 'is different for different users and different instance UUIDs' do
      expect(Gitlab::CurrentSettings).to receive(:uuid).ordered.and_return(uuid1)
      expect(Gitlab::CurrentSettings).to receive(:uuid).ordered.and_return(uuid2)

      user_id_1 = described_class.user_id(user)
      user_id_2 = described_class.user_id(build(:user, id: 2))

      expect(user_id_1).to be_instance_of(String)
      expect(user_id_2).to be_instance_of(String)
      expect(user_id_2).not_to eq(user_id_1)
    end

    it 'is unknown if no user given' do
      user_id = described_class.user_id(nil)

      expect(user_id).to eq('unknown')
    end

    it 'raises an error if instance is not a user' do
      expect { described_class.user_id(build(:project, id: 1)) }.to raise_error(ArgumentError)
    end
  end

  describe '.instance_uuid' do
    include DbKeyBaseHelpers

    let(:original_key) { Settings.db_key_base_keys.last }
    let(:new_key) { SecureRandom.hex(64) }

    let!(:settings) { create(:application_setting) }

    def derived_with(key)
      Gitlab::UUID.v5(Digest::SHA256.base64digest("instance#{key[0..31]}"))
    end

    def stored_instance_uuid
      ApplicationSetting.find(settings.id).instance_uuid
    end

    def reset_settings_cache
      Gitlab::CurrentSettings.expire_current_application_settings
    end

    before do
      # The spec suite serves unsaved, in-memory settings by default.
      stub_env('IN_MEMORY_APPLICATION_SETTINGS', 'false')
      reset_settings_cache
    end

    context 'with a single db_key_base key' do
      it 'returns the value derived before the value was stored' do
        legacy_value = Gitlab::UUID.v5(Gitlab::CryptoHelper.sha256('instance'))

        expect(described_class.instance_uuid).to eq(legacy_value)
      end

      it 'stores the derived value, encrypted' do
        uuid = described_class.instance_uuid

        expect(stored_instance_uuid).to eq(uuid)
        expect(ApplicationSetting.connection.select_value(
          "SELECT instance_uuid FROM application_settings WHERE id = #{settings.id}"
        )).not_to include(uuid)
      end

      it 'expires the cached settings once the value is stored' do
        expect(Gitlab::CurrentSettings).to receive(:expire_current_application_settings).and_call_original

        described_class.instance_uuid
      end

      it 'returns the stored value' do
        stored_uuid = SecureRandom.uuid
        settings.update_column(:instance_uuid, stored_uuid)

        expect(described_class.instance_uuid).to eq(stored_uuid)
      end

      it 'is stable across calls' do
        first_value = described_class.instance_uuid
        reset_settings_cache

        expect(described_class.instance_uuid).to eq(first_value)
      end

      it 'does not query the database once the value is stored and the settings are loaded' do
        settings.update_column(:instance_uuid, SecureRandom.uuid)
        loaded_settings = ApplicationSetting.find(settings.id)
        allow(Gitlab::CurrentSettings).to receive(:current_application_settings).and_return(loaded_settings)

        recorder = ActiveRecord::QueryRecorder.new { 2.times { described_class.instance_uuid } }

        expect(recorder.count).to eq(0)
      end

      it 'stores the value under a row lock' do
        recorder = ActiveRecord::QueryRecorder.new { described_class.instance_uuid }

        expect(recorder.log).to include(a_string_matching(/FOR UPDATE/))
      end
    end

    context 'when another process stored a value after the settings were loaded' do
      let(:other_uuid) { SecureRandom.uuid }

      before do
        allow(Gitlab::CurrentSettings).to receive(:current_application_settings)
          .and_return(ApplicationSetting.find(settings.id))
        settings.update_column(:instance_uuid, other_uuid)
      end

      it 'returns the stored value and keeps it' do
        expect(described_class.instance_uuid).to eq(other_uuid)
        expect(stored_instance_uuid).to eq(other_uuid)
      end

      it 'does not lock the settings row' do
        recorder = ActiveRecord::QueryRecorder.new { described_class.instance_uuid }

        expect(recorder.log).not_to include(a_string_matching(/FOR UPDATE/))
      end
    end

    context 'when the value is not stored and a transaction is open' do
      it 'returns the derived value without locking the settings row' do
        recorder = ActiveRecord::QueryRecorder.new do
          ApplicationSetting.transaction { expect(described_class.instance_uuid).to eq(derived_with(original_key)) }
        end

        expect(recorder.log).not_to include(a_string_matching(/FOR UPDATE/))
        expect(stored_instance_uuid).to be_nil
      end
    end

    context 'with two db_key_base keys' do
      before do
        stub_db_key_base_keys(original_key, new_key)
      end

      it 'derives the value from the current key until it is stored' do
        legacy_value = Gitlab::UUID.v5(Gitlab::CryptoHelper.sha256('instance'))

        expect(legacy_value).to eq(derived_with(new_key))
        expect(described_class.instance_uuid).to eq(legacy_value)
        expect(stored_instance_uuid).to eq(legacy_value)
      end

      it 'keeps the stored value once the old key is removed' do
        uuid = described_class.instance_uuid

        stub_db_key_base_keys(new_key)
        reset_settings_cache

        expect(described_class.instance_uuid).to eq(uuid)
      end
    end

    context 'when the stored value was stored by the instance before a key swap' do
      it 'returns the same value before and after the swap' do
        uuid_before = described_class.instance_uuid

        stub_db_key_base_keys(original_key, new_key)
        reset_settings_cache
        uuid_during = described_class.instance_uuid

        stub_db_key_base_keys(new_key)
        reset_settings_cache
        uuid_after = described_class.instance_uuid

        expect([uuid_during, uuid_after]).to all(eq(uuid_before))
      end
    end

    context 'when the stored value cannot be decrypted' do
      let(:unknown_key_provider) { ActiveRecord::Encryption::DerivedSecretKeyProvider.new(SecureRandom.base64(32)) }

      before do
        ActiveRecord::Encryption.with_encryption_context(key_provider: unknown_key_provider) do
          settings.update_column(:instance_uuid, SecureRandom.uuid)
        end
        reset_settings_cache

        # Caching the record decrypts its attributes, so in production ApplicationSetting.current
        # falls back to the uncached record. The test environment re-raises instead.
        allow(Gitlab::CurrentSettings).to receive(:current_application_settings)
          .and_return(ApplicationSetting.find(settings.id))
      end

      it 'returns and stores a value derived from this instance\'s key' do
        expect(Gitlab::AppLogger).to receive(:warn).with(hash_including(
          Labkit::Fields::ERROR_TYPE => 'ActiveRecord::Encryption::Errors::Decryption'
        ))

        expect(described_class.instance_uuid).to eq(derived_with(original_key))
        expect(stored_instance_uuid).to eq(derived_with(original_key))
      end
    end

    context 'when the database is read-only' do
      before do
        allow(Gitlab::Database).to receive(:read_only?).and_return(true)
      end

      it 'returns the derived value without storing it' do
        expect(described_class.instance_uuid).to eq(derived_with(original_key))
        expect(stored_instance_uuid).to be_nil
      end
    end

    context 'when storing the value fails' do
      where(:error) do
        [
          ActiveRecord::StatementInvalid.new('boom'),
          ActiveRecord::Encryption::Errors::Encryption.new('boom')
        ]
      end

      with_them do
        it 'tracks the error and returns the derived value' do
          allow_next_found_instance_of(ApplicationSetting) do |setting|
            allow(setting).to receive(:with_lock).and_raise(error)
          end
          expect(Gitlab::ErrorTracking).to receive(:track_exception).with(error)

          expect(described_class.instance_uuid).to eq(derived_with(original_key))
          expect(stored_instance_uuid).to be_nil
        end
      end
    end

    context 'when the cached settings have unsaved changes' do
      let(:loaded_settings) { ApplicationSetting.find(settings.id) }

      before do
        loaded_settings.home_page_url = 'https://example.com'
        allow(Gitlab::CurrentSettings).to receive(:current_application_settings).and_return(loaded_settings)
      end

      it 'stores the value and leaves the cached settings alone' do
        expect(described_class.instance_uuid).to eq(derived_with(original_key))
        expect(stored_instance_uuid).to eq(derived_with(original_key))
        expect(loaded_settings.home_page_url).to eq('https://example.com')
      end
    end

    context 'when the cached settings were loaded without the instance_uuid column' do
      before do
        allow(Gitlab::CurrentSettings).to receive(:current_application_settings)
          .and_return(ApplicationSetting.select(:id).find(settings.id))
      end

      it 'returns the derived value without storing it' do
        expect(described_class.instance_uuid).to eq(derived_with(original_key))
        expect(stored_instance_uuid).to be_nil
      end
    end

    context 'when the table has no instance_uuid column yet' do
      before do
        loaded_settings = ApplicationSetting.find(settings.id)
        allow(Gitlab::CurrentSettings).to receive(:current_application_settings).and_return(loaded_settings)
        allow(ApplicationSetting).to receive(:columns_hash)
          .and_return(ApplicationSetting.columns_hash.except('instance_uuid'))
      end

      it 'returns the derived value without querying the database' do
        recorder = ActiveRecord::QueryRecorder.new do
          expect(described_class.instance_uuid).to eq(derived_with(original_key))
        end

        expect(recorder.count).to eq(0)
      end
    end

    context 'when the application settings are not stored in the database' do
      before do
        allow(Gitlab::CurrentSettings).to receive(:current_application_settings)
          .and_return(Gitlab::FakeApplicationSettings.new(ApplicationSetting.defaults))
      end

      it 'returns the derived value' do
        expect(described_class.instance_uuid).to eq(derived_with(original_key))
        expect(stored_instance_uuid).to be_nil
      end
    end
  end
end

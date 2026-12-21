# frozen_string_literal: true

require 'spec_helper'
require_migration!

RSpec.describe SeedApplicationSettingsInstanceUuid, migration: :gitlab_main_cell_setting,
  feature_category: :service_ping do
  include DbKeyBaseHelpers

  let(:application_settings) { table(:application_settings) }
  let(:original_key) { Settings.db_key_base_keys.last }
  let(:new_key) { SecureRandom.hex(64) }

  def derived_with(key)
    Gitlab::UUID.v5(Digest::SHA256.base64digest("instance#{key[0..31]}"))
  end

  def stored_instance_uuid(setting)
    described_class::ApplicationSetting.find(setting.id).instance_uuid
  end

  context 'with a single db_key_base key' do
    it 'stores the value that Gitlab::GlobalAnonymousId derived before' do
      setting = application_settings.create!
      legacy_value = Gitlab::UUID.v5(Gitlab::CryptoHelper.sha256('instance'))

      migrate!

      expect(stored_instance_uuid(setting)).to eq(legacy_value)
    end

    # Computed outside GitLab, so that a change to the derivation or to a copied namespace fails here.
    where(:rails_env, :expected_uuid) do
      [
        %w[test 9c9dbed8-c7d1-5345-8874-bb30390febb4],
        %w[production cf8dbb95-01bd-5f47-b62d-22a431e790fa]
      ]
    end

    with_them do
      it 'derives the known value for a fixed key' do
        stub_db_key_base_keys('a' * 128)
        stub_rails_env(rails_env)

        expect(described_class.new.send(:derived_instance_uuid)).to eq(expected_uuid)
      end
    end

    it 'stores the same value in every row' do
      settings = Array.new(2) { application_settings.create! }

      migrate!

      expect(settings.map { |setting| stored_instance_uuid(setting) }).to all(eq(derived_with(original_key)))
    end

    it 'encrypts the stored value' do
      setting = application_settings.create!

      migrate!

      raw_value = ApplicationRecord.connection.select_value(
        "SELECT instance_uuid FROM application_settings WHERE id = #{setting.id}"
      )
      expect(raw_value).to be_present
      expect(raw_value).not_to include(derived_with(original_key))
    end
  end

  context 'with two db_key_base keys' do
    before do
      stub_db_key_base_keys(original_key, new_key)
    end

    it 'stores the value that Gitlab::GlobalAnonymousId derived before, from the current key' do
      setting = application_settings.create!
      legacy_value = Gitlab::UUID.v5(Gitlab::CryptoHelper.sha256('instance'))

      migrate!

      expect(legacy_value).to eq(derived_with(new_key))
      expect(stored_instance_uuid(setting)).to eq(legacy_value)
    end
  end

  context 'when a value is already stored' do
    it 'keeps it' do
      setting = application_settings.create!
      stored_uuid = SecureRandom.uuid
      described_class::ApplicationSetting.find(setting.id).update_column(:instance_uuid, stored_uuid)

      migrate!

      expect(stored_instance_uuid(setting)).to eq(stored_uuid)
    end
  end

  context 'when there are no application settings' do
    it 'does nothing' do
      expect { migrate! }.not_to raise_error
    end
  end
end

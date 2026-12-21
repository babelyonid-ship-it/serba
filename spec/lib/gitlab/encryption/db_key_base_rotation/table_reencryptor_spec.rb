# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Encryption::DbKeyBaseRotation::TableReencryptor, feature_category: :cell do
  using RSpec::Parameterized::TableSyntax

  include DbKeyBaseHelpers

  let_it_be(:project) { create(:project) }

  # Read before any example stubs the keys
  let!(:old_key) { Settings.db_key_base_keys.last }
  let(:new_key) { SecureRandom.hex(64) }

  let(:url_column) { Gitlab::Encryption::DbKeyBaseRotation::AttrEncryptedColumn.new(WebHook, :url) }
  let(:token_column) { Gitlab::Encryption::DbKeyBaseRotation::AttrEncryptedColumn.new(WebHook, :token) }
  let(:table) { Gitlab::Encryption::DbKeyBaseRotation::Table.new('web_hooks', WebHook, [url_column, token_column]) }

  def create_hook(key, url: 'https://example.com/hook')
    create_with_key(key) { create(:project_hook, project: project, url: url, token: 'hook-token') }
  end

  def run(reencryptor, relation = table.scope)
    reencryptor.reencrypt(relation).to_h
  end

  def readable_with_new_key_only?(hook)
    stub_db_key_base_keys(new_key)
    reloaded = WebHook.find(hook.id)

    %i[url token].all? { |attribute| reloaded.attr_encrypted_encrypted_with(attribute) == :current }
  end

  describe '#reencrypt' do
    context 'with rows on the old key and on the current key' do
      let!(:old_hook) { create_hook(old_key) }
      let!(:new_hook) { create_hook(new_key) }

      before do
        stub_db_key_base_keys(old_key, new_key)
      end

      it 're-encrypts the old rows and skips the current ones', :aggregate_failures do
        expect(run(described_class.new(table))).to eq(reencrypted: 1, skipped: 1, conflict: 0, error: 0, rejected: 0)
        expect(readable_with_new_key_only?(old_hook)).to be(true)
        expect(WebHook.find(old_hook.id).url).to eq('https://example.com/hook')
      end

      it 'does not change the rows otherwise' do
        expect { run(described_class.new(table)) }.not_to change { old_hook.reload.updated_at }
      end

      it 'does not instantiate the model' do
        expect(WebHook).not_to receive(:instantiate)

        run(described_class.new(table))
      end

      it 'writes without a savepoint outside a transaction' do
        allow(WebHook.connection).to receive(:transaction_open?).and_return(false)

        expect(WebHook).not_to receive(:transaction)

        expect(run(described_class.new(table))).to eq(reencrypted: 1, skipped: 1, conflict: 0, error: 0, rejected: 0)
      end

      it 'only counts the rows in a dry run', :aggregate_failures do
        encrypted_url = WebHook.where(id: old_hook.id).pick(:encrypted_url)

        expect(run(described_class.new(table, dry_run: true)))
          .to eq(reencrypted: 1, skipped: 1, conflict: 0, error: 0, rejected: 0)
        expect(WebHook.where(id: old_hook.id).pick(:encrypted_url)).to eq(encrypted_url)
      end
    end

    context 'with a batch of the rows' do
      let!(:hooks) { Array.new(2) { create_hook(old_key) } }

      before do
        stub_db_key_base_keys(old_key, new_key)
      end

      it 'only re-encrypts the rows of the relation', :aggregate_failures do
        expect(run(described_class.new(table), WebHook.where(id: hooks.first.id)))
          .to eq(reencrypted: 1, skipped: 0, conflict: 0, error: 0, rejected: 0)
        expect(WebHook.find(hooks.second.id).attr_encrypted_encrypted_with(:url)).to eq(:previous)
      end

      it 'reads a relation of another model on the same table, like a background operation sub-batch' do
        sub_batch_model = Class.new(ApplicationRecord) { self.table_name = 'web_hooks' }

        expect(run(described_class.new(table), sub_batch_model.all))
          .to eq(reencrypted: 2, skipped: 0, conflict: 0, error: 0, rejected: 0)
      end
    end

    context 'when the row changes after it is read' do
      let!(:hook) { create_hook(old_key) }

      before do
        stub_db_key_base_keys(old_key, new_key)
      end

      it 'leaves the concurrent edit and counts a conflict', :aggregate_failures do
        allow(url_column).to receive(:reencrypt).and_wrap_original do |method, *args|
          method.call(*args).tap { WebHook.find(hook.id).update!(url: 'https://example.com/edited') }
        end

        expect(run(described_class.new(table))).to eq(reencrypted: 0, skipped: 0, conflict: 1, error: 0, rejected: 0)
        expect(WebHook.find(hook.id).url).to eq('https://example.com/edited')
      end

      where(:error_class) do
        [Gitlab::Encryption::DbKeyBaseRotation::UndecryptableError, Gitlab::Encryption::DbKeyBaseRotation::RoundTripError]
      end

      with_them do
        it 'counts the conflict when another column fails, so that another pass rotates the row' do
          allow(url_column).to receive(:reencrypt).and_wrap_original do |method, *args|
            method.call(*args).tap { WebHook.find(hook.id).update!(url: 'https://example.com/edited') }
          end
          allow(token_column).to receive(:reencrypt).and_raise(error_class)

          expect(run(described_class.new(table))).to eq(reencrypted: 0, skipped: 0, conflict: 1, error: 0, rejected: 0)
        end
      end
    end

    context 'when a column does not decrypt' do
      let!(:hook) { create_hook(old_key) }

      before do
        stub_db_key_base_keys(old_key, new_key)
        allow(token_column).to receive(:reencrypt).and_raise(Gitlab::Encryption::DbKeyBaseRotation::UndecryptableError)
      end

      it 'reports it and still re-encrypts the other columns', :aggregate_failures do
        expect(Gitlab::ErrorTracking).to receive(:track_exception)
          .with(
            an_instance_of(described_class::ColumnError)
              .and(having_attributes(message: "web_hooks couldn't re-encrypt encrypted_token (Gitlab::Encryption::DbKeyBaseRotation::UndecryptableError)")),
            table_name: 'web_hooks', record_id: hook.id, columns: token_column.columns
          )

        expect(run(described_class.new(table))).to eq(reencrypted: 1, skipped: 0, conflict: 0, error: 0, rejected: 0)
        expect(WebHook.find(hook.id).attr_encrypted_encrypted_with(:url)).to eq(:current)
      end

      it 'only reports the first failure of a column' do
        create_hook(old_key)
        allow(url_column).to receive(:reencrypt).and_return(nil)

        expect(Gitlab::ErrorTracking).to receive(:track_exception).once

        expect(run(described_class.new(table))[:error]).to eq(2)
      end

      it 'counts a row with nothing else to re-encrypt as an error' do
        allow(url_column).to receive(:reencrypt).and_return(nil)

        expect(run(described_class.new(table))).to eq(reencrypted: 0, skipped: 0, conflict: 0, error: 1, rejected: 0)
      end

      it 'counts the re-encrypted row in a dry run' do
        expect(run(described_class.new(table, dry_run: true)))
          .to eq(reencrypted: 1, skipped: 0, conflict: 0, error: 0, rejected: 0)
      end
    end

    context 'when a column fails with an error that may leave it on an older key' do
      let!(:hook) { create_hook(old_key) }

      where(:error_class) do
        [
          Gitlab::EncryptedAttribute::AmbiguousDecryptionError,
          Gitlab::Encryption::DbKeyBaseRotation::RoundTripError
        ]
      end

      with_them do
        before do
          stub_db_key_base_keys(old_key, new_key)
          allow(token_column).to receive(:reencrypt).and_raise(error_class)
        end

        it 'counts a rejected error and still re-encrypts the other columns', :aggregate_failures do
          message = "web_hooks couldn't re-encrypt encrypted_token (#{error_class.name})"
          expect(Gitlab::ErrorTracking).to receive(:track_exception)
            .with(
              an_instance_of(described_class::ColumnError).and(having_attributes(message: message)),
              table_name: 'web_hooks', record_id: hook.id, columns: token_column.columns
            )

          expect(run(described_class.new(table))).to eq(reencrypted: 0, skipped: 0, conflict: 0, error: 1, rejected: 1)
          expect(WebHook.find(hook.id).attr_encrypted_encrypted_with(:url)).to eq(:current)
        end

        it 'counts a rejected error in a dry run' do
          expect(run(described_class.new(table, dry_run: true)))
            .to eq(reencrypted: 0, skipped: 0, conflict: 0, error: 1, rejected: 1)
        end

        it 'counts a rejected error when another column does not decrypt' do
          allow(url_column).to receive(:reencrypt).and_raise(Gitlab::Encryption::DbKeyBaseRotation::UndecryptableError)

          expect(run(described_class.new(table))).to eq(reencrypted: 0, skipped: 0, conflict: 0, error: 1, rejected: 1)
        end

        it 'counts a rejected error when a later column does not decrypt' do
          allow(url_column).to receive(:reencrypt).and_raise(error_class)
          allow(token_column).to receive(:reencrypt).and_raise(Gitlab::Encryption::DbKeyBaseRotation::UndecryptableError)

          expect(run(described_class.new(table))).to eq(reencrypted: 0, skipped: 0, conflict: 0, error: 1, rejected: 1)
        end
      end
    end

    context 'when several keys decrypt an aes-256-cbc value' do
      let(:value_column) { Gitlab::Encryption::DbKeyBaseRotation::AttrEncryptedColumn.new(Ci::Variable, :value) }
      let(:table) { Gitlab::Encryption::DbKeyBaseRotation::Table.new('ci_variables', Ci::Variable, [value_column]) }

      before do
        create_with_key(old_key) { create(:ci_variable, project: project) }
        stub_db_key_base_keys(old_key, new_key)

        allow(Ci::Variable).to receive(:attr_encrypted_decrypt).and_wrap_original do |method, *args|
          args.last[:key] == new_key ? "\xFF".b.force_encoding(Encoding::UTF_8) : method.call(*args)
        end
        allow(Ci::Variable).to receive(:attr_encrypted_plausible_value?).and_return(true)
      end

      it 'counts a rejected error rather than a value that no key decrypts' do
        expect(run(described_class.new(table))).to eq(reencrypted: 0, skipped: 0, conflict: 0, error: 1, rejected: 1)
      end
    end

    context 'when a column does not deserialize' do
      let(:url_variables_column) do
        Gitlab::Encryption::DbKeyBaseRotation::AttrEncryptedColumn.new(WebHook, :url_variables)
      end

      let(:table) { Gitlab::Encryption::DbKeyBaseRotation::Table.new('web_hooks', WebHook, [url_variables_column]) }
      let!(:hook) { create_hook(old_key) }

      before do
        options = WebHook.attr_encrypted_encrypted_attributes[:url_variables]
        iv = SecureRandom.random_bytes(12)
        malformed = create_with_key(old_key) do
          key = Gitlab::Encryption::KeyProvider[options[:key]].encryption_key.secret
          WebHook.attr_encrypted_encrypt(:url_variables, '{"secret-value',
            options.merge(key: key, iv: iv, marshal: false))
        end
        WebHook.where(id: hook.id).update_all(encrypted_url_variables: malformed, encrypted_url_variables_iv: iv)
        stub_db_key_base_keys(old_key, new_key)
      end

      it 'reports it without the decrypted value, as a rejected error since the old key decrypts it' do
        expect(Gitlab::ErrorTracking).to receive(:track_exception)
          .with(
            an_instance_of(described_class::ColumnError)
              .and(having_attributes(message: "web_hooks couldn't re-encrypt encrypted_url_variables (JSON::ParserError)")),
            table_name: 'web_hooks', record_id: hook.id, columns: url_variables_column.columns
          )

        expect(run(described_class.new(table))).to eq(reencrypted: 0, skipped: 0, conflict: 0, error: 1, rejected: 1)
      end
    end

    context 'when the write violates a unique index' do
      let(:table) do
        Gitlab::Encryption::DbKeyBaseRotation::Table.new('ci_triggers', Ci::Trigger,
          [Gitlab::Encryption::DbKeyBaseRotation::TokenColumn.new(:token)])
      end

      let!(:duplicate) { create_with_key(old_key) { create(:ci_trigger, project: project) } }
      let!(:other) { create_with_key(old_key) { create(:ci_trigger, project: project) } }

      before do
        stub_db_key_base_keys(old_key, new_key)
        # Another row already holds the value the duplicate is re-encrypted to
        create(:ci_trigger, project: project).tap do |trigger|
          Ci::Trigger.where(id: trigger.id)
            .update_all(token_encrypted: Authn::TokenField::EncryptionHelper.encrypt_token(duplicate.token))
        end
      end

      it 'reports it and still re-encrypts the next rows', :aggregate_failures do
        expect(Gitlab::ErrorTracking).to receive(:track_exception)
          .with(
            an_instance_of(ActiveRecord::RecordNotUnique)
              .and(having_attributes(message: 'ci_triggers rejected the re-encrypted values (PG::UniqueViolation)')),
            table_name: 'ci_triggers', record_id: duplicate.id, columns: %w[token_encrypted]
          )

        expect(run(described_class.new(table))).to eq(reencrypted: 1, skipped: 1, conflict: 0, error: 1, rejected: 1)
        expect(Ci::Trigger.where(id: other.id).pick(:token_encrypted))
          .to eq(Authn::TokenField::EncryptionHelper.encrypt_token(other.token))
      end
    end

    # Other rejections are hard to cause with valid data, so the write is stubbed to raise.
    context 'when the database rejects the write' do
      let!(:hook) { create_hook(old_key) }

      def raise_on_write(error, cause: nil)
        allow(table).to receive(:scope).and_wrap_original do |method|
          method.call.extending(Module.new do
            define_method(:update_all) { |*| cause ? raise(error, cause: cause) : raise(error) }
          end)
        end
      end

      before do
        stub_db_key_base_keys(old_key, new_key)
      end

      where(:error_class, :cause_class, :database_message, :reported_class) do
        ActiveRecord::RecordNotUnique | nil | 'Key (encrypted_token)=(ciphertext) already exists' |
          'ActiveRecord::RecordNotUnique'
        ActiveRecord::ValueTooLong | nil | 'value too long for type character varying(255): ciphertext' |
          'ActiveRecord::ValueTooLong'
        ActiveRecord::StatementInvalid | PG::CheckViolation | 'Failing row contains (1, ciphertext)' |
          'PG::CheckViolation'
      end

      with_them do
        it 'reports it without the values and counts a rejected error', :aggregate_failures do
          raise_on_write(error_class.new(database_message), cause: cause_class&.new(database_message))

          expect(Gitlab::ErrorTracking).to receive(:track_exception)
            .with(
              an_instance_of(error_class)
                .and(having_attributes(message: "web_hooks rejected the re-encrypted values (#{reported_class})")),
              table_name: 'web_hooks', record_id: hook.id,
              columns: match_array(url_column.columns + token_column.columns)
            )

          expect(run(described_class.new(table))).to eq(reencrypted: 0, skipped: 0, conflict: 0, error: 1, rejected: 1)
          expect(WebHook.find(hook.id).attr_encrypted_encrypted_with(:url)).to eq(:previous)
        end
      end

      context 'when the write violates a NOT NULL or foreign key constraint' do
        where(:error_class, :cause_class) do
          ActiveRecord::NotNullViolation | PG::NotNullViolation
          ActiveRecord::InvalidForeignKey | PG::ForeignKeyViolation
        end

        with_them do
          it 'raises it without the values' do
            raise_on_write(error_class.new('Failing row contains (1, ciphertext)'),
              cause: cause_class.new('Failing row contains (1, ciphertext)'))

            expect { run(described_class.new(table)) }.to raise_error(error_class) { |error|
              expect(error).to have_attributes(message: "web_hooks rejected the re-encrypted values (#{cause_class})",
                cause: nil)
            }
          end
        end
      end

      context 'when the write times out' do
        it 'raises it as it is' do
          raise_on_write(ActiveRecord::QueryCanceled.new('canceling statement due to statement timeout'))

          expect { run(described_class.new(table)) }
            .to raise_error(ActiveRecord::QueryCanceled, 'canceling statement due to statement timeout')
        end
      end
    end

    context 'with Active Record Encryption columns' do
      # Read before any example stubs the keys
      let!(:old_ar_key) { ActiveRecord::Encryption.key_provider.encryption_key }
      let(:new_ar_key) { new_active_record_encryption_key }

      let(:access_token_column) do
        Gitlab::Encryption::DbKeyBaseRotation::ActiveRecordEncryptedColumn.new(Import::UserCredential, :access_token)
      end

      let(:refresh_token_column) do
        Gitlab::Encryption::DbKeyBaseRotation::ActiveRecordEncryptedColumn.new(Import::UserCredential, :refresh_token)
      end

      let(:table) do
        Gitlab::Encryption::DbKeyBaseRotation::Table.new('import_user_credentials', Import::UserCredential,
          [access_token_column, refresh_token_column])
      end

      def create_credential(key, refresh_token: 'ghr_refresh')
        create_with_active_record_encryption_key(key) do
          create(:import_user_credential, access_token: 'gho_access', refresh_token: refresh_token)
        end
      end

      def key_ids(credential)
        Import::UserCredential.where(id: credential.id)
          .pick(Arel.sql("access_token->'h'->>'i'"), Arel.sql("refresh_token->'h'->>'i'"))
      end

      def tokens_with_new_key_only(credential)
        stub_active_record_encryption_keys(new_ar_key)

        Import::UserCredential.find(credential.id).then { |reloaded| [reloaded.access_token, reloaded.refresh_token] }
      end

      context 'with rows on the old key and on the current key' do
        let!(:old_credential) { create_credential(old_ar_key) }
        let!(:new_credential) { create_credential(new_ar_key) }

        before do
          stub_active_record_encryption_keys(old_ar_key, new_ar_key)
        end

        it 're-encrypts the old rows and skips the current ones', :aggregate_failures do
          expect(run(described_class.new(table))).to eq(reencrypted: 1, skipped: 1, conflict: 0, error: 0, rejected: 0)
          expect(key_ids(old_credential)).to eq([Base64.strict_encode64(new_ar_key.id)] * 2)
          expect(tokens_with_new_key_only(old_credential)).to eq(%w[gho_access ghr_refresh])
        end

        it 'skips the rows once re-encrypted' do
          run(described_class.new(table))

          expect(run(described_class.new(table))).to eq(reencrypted: 0, skipped: 2, conflict: 0, error: 0, rejected: 0)
        end
      end

      context 'when the row changes after it is read' do
        let!(:credential) { create_credential(old_ar_key) }

        before do
          stub_active_record_encryption_keys(old_ar_key, new_ar_key)
        end

        it 'leaves the concurrent edit and counts a conflict', :aggregate_failures do
          allow(access_token_column).to receive(:reencrypt).and_wrap_original do |method, *args|
            method.call(*args).tap { Import::UserCredential.find(credential.id).update!(access_token: 'gho_edited') }
          end

          expect(run(described_class.new(table))).to eq(reencrypted: 0, skipped: 0, conflict: 1, error: 0, rejected: 0)
          expect(Import::UserCredential.find(credential.id).access_token).to eq('gho_edited')
        end
      end

      context 'when no key decrypts a column' do
        let!(:credentials) { Array.new(2) { create_credential(new_active_record_encryption_key, refresh_token: nil) } }

        before do
          stub_active_record_encryption_keys(old_ar_key, new_ar_key)
        end

        it 'reports it once without the value and counts an error for each row' do
          expect(Gitlab::ErrorTracking).to receive(:track_exception).once
            .with(
              an_instance_of(described_class::ColumnError).and(having_attributes(
                message: "import_user_credentials couldn't re-encrypt access_token " \
                  "(Gitlab::Encryption::DbKeyBaseRotation::UndecryptableError)"
              )),
              table_name: 'import_user_credentials', record_id: credentials.first.id, columns: %w[access_token]
            )

          expect(run(described_class.new(table))).to eq(reencrypted: 0, skipped: 0, conflict: 0, error: 2, rejected: 0)
        end
      end
    end

    context 'when a column to re-encrypt is stored as NULL' do
      let(:table) do
        Gitlab::Encryption::DbKeyBaseRotation::Table.new('application_settings', ApplicationSetting, [
          Gitlab::Encryption::DbKeyBaseRotation::AttrEncryptedColumn.new(ApplicationSetting, :asset_proxy_secret_key)
        ])
      end

      let!(:setting) do
        create(:application_setting).tap do |setting|
          options = ApplicationSetting.attr_encrypted_encrypted_attributes[:asset_proxy_secret_key]
          old_secret = create_with_key(old_key) { Gitlab::Encryption::KeyProvider[options[:key]].encryption_key.secret }
          encrypted = ApplicationSetting.attr_encrypted_encrypt(
            :asset_proxy_secret_key, 'secret', options.merge(key: old_secret))

          # Without an IV, as attr_encrypted reads it
          ApplicationSetting.where(id: setting.id)
            .update_all(encrypted_asset_proxy_secret_key: encrypted, encrypted_asset_proxy_secret_key_iv: nil)
        end
      end

      before do
        stub_db_key_base_keys(old_key, new_key)
      end

      it 'matches it with IS NULL in the compare-and-swap', :aggregate_failures do
        expect(run(described_class.new(table))).to eq(reencrypted: 1, skipped: 0, conflict: 0, error: 0, rejected: 0)
        expect(ApplicationSetting.where(id: setting.id).pick(:encrypted_asset_proxy_secret_key_iv)).to be_present

        stub_db_key_base_keys(new_key)

        expect(ApplicationSetting.find(setting.id).asset_proxy_secret_key).to eq('secret')
      end
    end

    context 'with an Active Record Encryption column that is also normalized' do
      let!(:old_ar_key) { ActiveRecord::Encryption.key_provider.encryption_key }
      let(:new_ar_key) { new_active_record_encryption_key }
      let(:model) { Notifications::MobileDevicePushSubscription }
      let(:device_token_column) do
        Gitlab::Encryption::DbKeyBaseRotation::ActiveRecordEncryptedColumn.new(model, :device_token)
      end

      let(:table) { Gitlab::Encryption::DbKeyBaseRotation::Table.new(model.table_name, model, [device_token_column]) }
      let(:device_token) { 'abcdef0123456789' }

      let!(:subscription) do
        create_with_active_record_encryption_key(old_ar_key) do
          create(:mobile_device_push_subscription, device_token: device_token)
        end
      end

      before do
        stub_active_record_encryption_keys(old_ar_key, new_ar_key)
      end

      it 're-encrypts the stored value without normalizing it', :aggregate_failures do
        expect(run(described_class.new(table))).to eq(reencrypted: 1, skipped: 0, conflict: 0, error: 0, rejected: 0)
        expect(model.where(id: subscription.id).pick(Arel.sql("device_token->'h'->>'i'")))
          .to eq(Base64.strict_encode64(new_ar_key.id))

        stub_active_record_encryption_keys(new_ar_key)

        expect(model.find(subscription.id).device_token).to eq(device_token)
      end

      it 'leaves a concurrent edit and counts a conflict', :aggregate_failures do
        allow(device_token_column).to receive(:reencrypt).and_wrap_original do |method, *args|
          method.call(*args).tap { model.find(subscription.id).update!(device_token: '0123456789abcdef') }
        end

        expect(run(described_class.new(table))).to eq(reencrypted: 0, skipped: 0, conflict: 1, error: 0, rejected: 0)
        expect(model.find(subscription.id).device_token).to eq('0123456789abcdef')
      end
    end

    context 'with attr_encrypted and Active Record Encryption columns in the same table' do
      let!(:old_ar_key) { ActiveRecord::Encryption.key_provider.encryption_key }
      let(:new_ar_key) { new_active_record_encryption_key }

      let(:table) do
        Gitlab::Encryption::DbKeyBaseRotation::Table.new('application_settings', ApplicationSetting, [
          Gitlab::Encryption::DbKeyBaseRotation::AttrEncryptedColumn.new(ApplicationSetting, :slack_app_secret),
          Gitlab::Encryption::DbKeyBaseRotation::ActiveRecordEncryptedColumn.new(ApplicationSetting,
            :o11y_provisioner_api_key)
        ])
      end

      let!(:setting) do
        create_with_key(old_key) do
          create_with_active_record_encryption_key(old_ar_key) do
            create(:application_setting, slack_app_secret: 'slack-secret', o11y_provisioner_api_key: 'o11y-key')
          end
        end
      end

      before do
        stub_db_key_base_keys(old_key, new_key)
        stub_active_record_encryption_keys(old_ar_key, new_ar_key)
      end

      it 're-encrypts both kinds of column in one write', :aggregate_failures do
        counts = nil
        recorder = ActiveRecord::QueryRecorder.new { counts = run(described_class.new(table)) }

        expect(counts).to eq(reencrypted: 1, skipped: 0, conflict: 0, error: 0, rejected: 0)
        updates = recorder.log.select { |query| query.start_with?('UPDATE') }
        expect(updates).to contain_exactly(
          a_string_including('"encrypted_slack_app_secret" =', '"o11y_provisioner_api_key" ='))
        expect(ApplicationSetting.where(id: setting.id).pick(Arel.sql("o11y_provisioner_api_key->'h'->>'i'")))
          .to eq(Base64.strict_encode64(new_ar_key.id))

        stub_db_key_base_keys(new_key)
        stub_active_record_encryption_keys(new_ar_key)
        reloaded = ApplicationSetting.find(setting.id)

        expect(reloaded.attr_encrypted_encrypted_with(:slack_app_secret)).to eq(:current)
        expect(reloaded.slack_app_secret).to eq('slack-secret')
        expect(reloaded.o11y_provisioner_api_key).to eq('o11y-key')
      end
    end
  end
end

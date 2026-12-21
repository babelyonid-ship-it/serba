# frozen_string_literal: true

RSpec.shared_examples 'a service for deleting a secret' do |resource_type|
  # Note: The including spec must define:
  # - service (the service instance)
  # - secrets_manager (the secrets manager instance)
  # - provision_secrets_manager (method to provision the secrets manager)
  # - create_initial_secret (method to create the initial secret for testing)
  # - name (secret name)
  # - result (the service execution result)
  # - user (the user performing the operation)

  describe '#execute' do
    context "when the #{resource_type} secrets manager is active" do
      before do
        provision_secrets_manager(secrets_manager, user)
      end

      context 'when the secret exists' do
        before do
          create_initial_secret
        end

        it_behaves_like "an operation requiring an exclusive #{resource_type} secret operation lease"

        it 'deletes the secret successfully' do
          expect(result).to be_success
          secret = result.payload[:secret]
          expect(secret).to be_present
          expect(secret.name).to eq(name)
        end

        it 'enqueues the namespace secret count refresh worker with the actor user id' do
          expect(SecretsManagement::ReconcileNamespaceSecretCountWorker)
            .to receive(:perform_async)
            .with(secrets_manager.namespace_id_for_secret_count, user.id)

          expect(result).to be_success
        end
      end

      context 'when the secret does not exist' do
        let(:name) { 'NONEXISTENT_SECRET' }

        it 'fails with not found error' do
          expect(result).to be_error
          expect(result.message).to include("#{resource_type.capitalize} secret does not exist")
          expect(result.reason).to eq(:not_found)
        end

        it 'does not enqueue the namespace secret count refresh worker' do
          expect(SecretsManagement::ReconcileNamespaceSecretCountWorker).not_to receive(:perform_async)

          expect(result).to be_error
        end
      end
    end

    context "when the active #{resource_type} secrets manager stores an old root namespace" do
      before do
        provision_secrets_manager(secrets_manager, user)
        create_initial_secret
      end

      include_context 'with an active secrets manager on an old root namespace'

      it 'fails with inactive error' do
        expect(result).to be_error
        expect(result.message).to eq('Secrets manager is not active')
      end
    end

    context "when the #{resource_type} secrets manager was read from a replica that has not replayed the activation" do
      before do
        provision_secrets_manager(secrets_manager, user)
        create_initial_secret
      end

      include_context 'with a secrets manager read from a replica that has not replayed the activation'

      it 'deletes the secret' do
        expect(result).to be_success
        expect(result.payload[:secret].name).to eq(name)
      end
    end

    context "when the #{resource_type} secrets manager is not active" do
      it 'fails with inactive error' do
        expect(result).to be_error
        expect(result.message).to eq('Secrets manager is not active')
      end

      it 'does not enqueue the namespace secret count refresh worker' do
        expect(SecretsManagement::ReconcileNamespaceSecretCountWorker).not_to receive(:perform_async)

        expect(result).to be_error
      end
    end
  end
end

RSpec.shared_examples 'a service deleting secret rotation information rows' do
  # Note: The including spec must define:
  # - service (the DeleteService instance)
  # - result (the service execution result)
  # - name (secret name)
  # - rotation_info_factory (e.g. :project_secret_rotation_info or :group_secret_rotation_info)
  # - parent_association (e.g. :project or :group)
  # - parent (the project or group instance)
  # - other_parent (another project or group instance for isolation test)

  context 'with rotation information rows' do
    let!(:version_one) { create(rotation_info_factory, parent_association => parent, secret_name: name) }
    let!(:version_three) do
      create(rotation_info_factory, parent_association => parent, secret_name: name, secret_metadata_version: 3)
    end

    let!(:other_secret_row) { create(rotation_info_factory, parent_association => parent, secret_name: 'OTHER') }
    let!(:other_parent_row) { create(rotation_info_factory, parent_association => other_parent, secret_name: name) }

    it 'deletes every rotation row for the secret and no others' do
      expect(result).to be_success

      expect(version_one.class.where(id: [version_one.id, version_three.id])).to be_empty
      expect(other_secret_row.reload).to be_persisted
      expect(other_parent_row.reload).to be_persisted
    end

    context 'when the OpenBao delete fails' do
      before do
        allow(service).to receive(:user_client).and_wrap_original do |orig|
          client = orig.call
          allow(client).to receive(:delete_kv_secret)
            .and_raise(SecretsManagement::SecretsManagerClient::ApiError, 'permission denied')
          client
        end
      end

      it 'keeps the rotation rows' do
        expect { result }.to raise_error(SecretsManagement::SecretsManagerClient::ApiError)

        expect(version_one.reload).to be_persisted
        expect(version_three.reload).to be_persisted
      end
    end

    context 'when the policy refresh fails' do
      before do
        allow(service).to receive(:refresh_secret_ci_policies)
          .and_raise(SecretsManagement::SecretsManagerClient::ApiError, 'policy write failed')
      end

      it 'keeps the rotation rows' do
        expect { result }.to raise_error(SecretsManagement::SecretsManagerClient::ApiError)

        expect(version_one.reload).to be_persisted
        expect(version_three.reload).to be_persisted
      end
    end
  end
end

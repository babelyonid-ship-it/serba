# frozen_string_literal: true

require 'spec_helper'

RSpec.describe JiraConnect::EventsController, :with_current_organization, feature_category: :integrations do
  shared_examples 'verifies asymmetric JWT token' do
    it 'verifies the token against the base URL from the payload' do
      expect(Atlassian::JiraConnect::Jwt::Asymmetric).to receive(:new)
        .with(anything, anything, base_url: params[:baseUrl])
        .and_return(instance_double(Atlassian::JiraConnect::Jwt::Asymmetric, valid?: false))

      send_request
    end

    context 'when token is valid' do
      include_context 'valid JWT token'

      it 'renders successful' do
        send_request

        expect(response).to have_gitlab_http_status(:success)
      end
    end

    context 'when token is invalid' do
      include_context 'invalid JWT token'

      it 'renders unauthorized' do
        send_request

        expect(response).to have_gitlab_http_status(:unauthorized)
      end

      context 'when JWT token is nil' do
        let(:jwt_token) { nil }

        it 'renders unauthorized' do
          send_request

          expect(response).to have_gitlab_http_status(:unauthorized)
        end
      end

      context 'when JWT token is empty' do
        let(:jwt_token) { '' }

        it 'renders unauthorized' do
          send_request

          expect(response).to have_gitlab_http_status(:unauthorized)
        end
      end

      context 'when JWT token exceeds size limit' do
        let(:jwt_token) { 'x' * 9.kilobytes }

        it 'renders unauthorized' do
          send_request

          expect(response).to have_gitlab_http_status(:unauthorized)
        end
      end
    end
  end

  shared_context 'valid JWT token' do
    before do
      allow_next_instance_of(Atlassian::JiraConnect::Jwt::Asymmetric) do |asymmetric_jwt|
        allow(asymmetric_jwt).to receive_messages(valid?: true, iss_claim: client_key)
      end
    end
  end

  shared_context 'invalid JWT token' do
    before do
      allow_next_instance_of(Atlassian::JiraConnect::Jwt::Asymmetric) do |asymmetric_jwt|
        allow(asymmetric_jwt).to receive(:valid?).and_return(false)
      end
    end
  end

  describe '#installed' do
    let_it_be(:client_key) { '1234' }
    let_it_be(:shared_secret) { 'secret' }
    let_it_be(:base_url) { 'https://test.atlassian.net' }
    let_it_be(:display_url) { 'https://custom.example.com' }
    let(:jwt_token) { Atlassian::Jwt.encode({ iss: client_key, qsh: 'test' }, shared_secret) }

    let(:params) do
      {
        clientKey: client_key,
        sharedSecret: shared_secret,
        baseUrl: base_url,
        displayUrl: display_url,
        jwt: jwt_token
      }
    end

    include_context 'valid JWT token'

    subject do
      post :installed, params: params
    end

    it_behaves_like 'verifies asymmetric JWT token' do
      let(:send_request) { subject }
    end

    context 'when the jira connect domain allowlist is configured' do
      shared_examples 'rejects the request' do
        it 'returns 422 and does not create an installation' do
          expect { subject }.not_to change { JiraConnectInstallation.count }
          expect(response).to have_gitlab_http_status(:unprocessable_entity)
        end
      end

      context 'when the base_url domain matches an allowlisted domain' do
        before do
          stub_application_setting(jira_connect_domain_allowlist: ['test.atlassian.net'])
        end

        it 'saves the jira installation data' do
          expect { subject }.to change { JiraConnectInstallation.count }.by(1)
          expect(response).to have_gitlab_http_status(:ok)
        end
      end

      context 'when the base_url domain is not allowlisted' do
        before do
          stub_application_setting(jira_connect_domain_allowlist: ['other.atlassian.net'])
        end

        it_behaves_like 'rejects the request'

        it 'logs the rejected lifecycle event' do
          allow(Gitlab::IntegrationsLogger).to receive(:info)

          subject

          expect(Gitlab::IntegrationsLogger).to have_received(:info).with(
            hash_including(
              jira_client_key: client_key,
              jira_errors: ['Jira domain is not allowlisted'],
              jira_event_action: :installed,
              message: 'JiraConnect lifecycle event rejected'
            )
          )
        end
      end

      context 'when an installation already exists and its host is not allowlisted' do
        let!(:existing_installation) do
          create(
            :jira_connect_installation,
            base_url: base_url,
            client_key: client_key,
            organization: current_organization,
            shared_secret: 'old-secret'
          )
        end

        before do
          stub_application_setting(jira_connect_domain_allowlist: ['other.atlassian.net'])
        end

        it 'returns 422 and leaves the installation unchanged' do
          expect { subject }.not_to change { JiraConnectInstallation.count }
          expect(response).to have_gitlab_http_status(:unprocessable_entity)
          expect(existing_installation.reload.shared_secret).to eq('old-secret')
        end
      end

      context 'when the allowlist contains only the parent domain' do
        let(:base_url) { 'https://company.atlassian.net' }

        before do
          stub_application_setting(jira_connect_domain_allowlist: ['atlassian.net'])
        end

        it_behaves_like 'rejects the request'
      end

      context 'when the base_url host case differs from the allowlisted domain' do
        let(:base_url) { 'https://TEST.Atlassian.net' }

        before do
          stub_application_setting(jira_connect_domain_allowlist: ['test.atlassian.net'])
        end

        it 'saves the jira installation data' do
          expect { subject }.to change { JiraConnectInstallation.count }.by(1)
          expect(response).to have_gitlab_http_status(:ok)
        end
      end

      context 'when base_url is blank' do
        let(:base_url) { '' }

        before do
          stub_application_setting(jira_connect_domain_allowlist: ['test.atlassian.net'])
        end

        it_behaves_like 'rejects the request'
      end

      context 'when base_url is not a valid URI' do
        let(:base_url) { 'not a url' }

        before do
          stub_application_setting(jira_connect_domain_allowlist: ['test.atlassian.net'])
        end

        it_behaves_like 'rejects the request'
      end
    end

    it 'saves the jira installation data' do
      expect { subject }.to change { JiraConnectInstallation.count }.by(1)
    end

    it 'saves the correct values' do
      subject

      installation = JiraConnectInstallation.find_by_client_key_and_organization_id(client_key, current_organization.id)

      expect(installation.shared_secret).to eq(shared_secret)
      expect(installation.base_url).to eq('https://test.atlassian.net')
      expect(installation.organization_id).to eq(current_organization.id)
      expect(installation.display_url).to eq('https://custom.example.com')
    end

    it 'persists the cloud_id from the lifecycle payload' do
      post :installed, params: params.merge(cloudId: 'jira-cloud-id-xyz')

      installation = JiraConnectInstallation.find_by_client_key_and_organization_id(client_key, current_organization.id)

      expect(installation.cloud_id).to eq('jira-cloud-id-xyz')
    end

    context 'with a Forge installation id in the payload' do
      let(:forge_installation_xid) { "ari:cloud:ecosystem::installation/#{SecureRandom.uuid}" }

      let(:installation) do
        JiraConnectInstallation.find_by_client_key_and_organization_id(client_key, current_organization.id)
      end

      it 'stores an installation ARI' do
        post :installed, params: params.merge(installationId: forge_installation_xid)

        expect(installation.forge_installation_xid).to eq(forge_installation_xid)
      end

      it 'ignores and logs a value that is not an installation ARI', :aggregate_failures do
        allow(Gitlab::IntegrationsLogger).to receive(:info)

        post :installed, params: params.merge(installationId: SecureRandom.uuid)

        expect(response).to have_gitlab_http_status(:ok)
        expect(installation.forge_installation_xid).to be_nil
        expect(Gitlab::IntegrationsLogger).to have_received(:info)
          .with(hash_including(message: 'JiraConnect skipped a Forge installation id that is not an installation ARI'))
      end

      it 'logs nothing for an event without a Forge installation id' do
        expect(Gitlab::IntegrationsLogger).not_to receive(:info)

        post :installed, params: params
      end

      it 'rejects an event without a client key', :aggregate_failures do
        post :installed, params: params.except(:clientKey).merge(installationId: forge_installation_xid, cloudId: 'site')

        expect(response).to have_gitlab_http_status(:unprocessable_entity)
        expect(JiraConnectInstallation.exists?(forge_installation_xid: forge_installation_xid)).to be(false)
      end

      it 'ignores an id that another installation holds', :aggregate_failures do
        create(:jira_connect_installation, :forge,
          cloud_id: 'other-site', organization: create(:organization), forge_installation_xid: forge_installation_xid)

        post :installed, params: params.merge(installationId: forge_installation_xid)

        expect(response).to have_gitlab_http_status(:ok)
        expect(installation.forge_installation_xid).to be_nil
      end

      context 'when another cell holds the Forge installation id' do
        let(:claim_service) { Gitlab::TopologyServiceClient::ClaimService.instance }

        let(:claimed_source_ids) { [] }

        before do
          stub_config_cell(enabled: true)
          allow(Current).to receive(:cells_claims_leases?).and_return(true)
          allow(claim_service).to receive(:commit_update)
          allow(claim_service).to receive(:begin_update) do |create_records:, **|
            raise GRPC::AlreadyExists if create_records.inspect.include?(forge_installation_xid)

            claimed_source_ids.concat(create_records.map { |record| record.dig(:source, :rails_primary_key_id) })
            Gitlab::Cells::TopologyService::Claims::V1::BeginUpdateResponse.new(
              lease_uuid: Gitlab::Cells::TopologyService::Types::V1::UUID.new(value: SecureRandom.uuid)
            )
          end
        end

        it 'creates the installation without the id', :aggregate_failures do
          expect(Gitlab::ErrorTracking).to receive(:track_exception)
            .with(instance_of(Cells::TransactionRecord::AlreadyClaimedError), hash_including(jira_client_key: client_key))

          post :installed, params: params.merge(installationId: forge_installation_xid)

          expect(response).to have_gitlab_http_status(:ok)
          expect(installation.forge_installation_xid).to be_nil
          expect(claimed_source_ids).to contain_exactly(Cells::Serialization.to_bytes(installation.id))
        end
      end

      it 'ignores it when the feature flag is disabled' do
        stub_feature_flags(jira_connect_accept_forge_invocation_tokens: false)

        post :installed, params: params.merge(installationId: forge_installation_xid)

        expect(installation.forge_installation_xid).to be_nil
      end
    end

    context 'when every claim fails on a new installation' do
      before do
        stub_config_cell(enabled: true)
        allow(Current).to receive(:cells_claims_leases?).and_return(true)
        allow(Cells::OutstandingLease).to receive(:create_from_request!).and_raise(GRPC::Unavailable)
      end

      it 'raises the claim error' do
        expect { post :installed, params: params }.to raise_error(Cells::TransactionRecord::Error)
      end

      it 'does not track it as a Forge installation id failure' do
        forge_installation_xid = "ari:cloud:ecosystem::installation/#{SecureRandom.uuid}"

        expect(Gitlab::ErrorTracking).not_to receive(:track_exception)

        expect { post :installed, params: params.merge(installationId: forge_installation_xid) }
          .to raise_error(Cells::TransactionRecord::Error)
      end
    end

    context 'when a native Forge installation exists for the same site' do
      let_it_be(:cloud_id) { 'jira-cloud-id-xyz' }

      let(:params) { super().merge(cloudId: cloud_id) }

      context 'in the current organization' do
        let_it_be(:native_installation) do
          create(:jira_connect_installation, :forge, cloud_id: cloud_id, organization: current_organization)
        end

        it 'adopts the native row instead of creating a second installation', :aggregate_failures do
          expect { subject }.not_to change { JiraConnectInstallation.count }

          expect(response).to have_gitlab_http_status(:ok)
          expect(native_installation.reload).to have_attributes(
            client_key: client_key, shared_secret: shared_secret, base_url: base_url, display_url: display_url
          )
          expect(native_installation.forge_installation_xid).to be_present
        end

        it 'keeps the Forge installation id of the native row when the event sends another one',
          :aggregate_failures do
          native_xid = native_installation.forge_installation_xid

          post :installed, params: params.merge(installationId: "ari:cloud:ecosystem::installation/#{SecureRandom.uuid}")

          expect(response).to have_gitlab_http_status(:ok)
          expect(native_installation.reload).to have_attributes(client_key: client_key, forge_installation_xid: native_xid)
        end

        it 'leaves the native row unchanged when adoption fails', :aggregate_failures do
          post :installed, params: params.except(:sharedSecret)

          expect(response).to have_gitlab_http_status(:unprocessable_entity)
          expect(native_installation.reload.client_key).to be_nil
        end

        it 'does not retry a client key claim failure when the event resends the id of the native row' do
          stub_config_cell(enabled: true)
          allow(Current).to receive(:cells_claims_leases?).and_return(true)
          lease_calls = 0
          allow(Cells::OutstandingLease).to receive(:create_from_request!)
            .and_wrap_original do |original, *args, **kwargs|
            lease_calls += 1
            raise GRPC::DeadlineExceeded if lease_calls == 1

            original.call(*args, **kwargs)
          end

          expect(Gitlab::ErrorTracking).not_to receive(:track_exception)

          expect { post :installed, params: params.merge(installationId: native_installation.forge_installation_xid) }
            .to raise_error(Cells::TransactionRecord::Error)
        end

        it 'raises a client key claim failure of the adoption without tracking it' do
          stub_config_cell(enabled: true)
          allow(Current).to receive(:cells_claims_leases?).and_return(true)
          allow(Cells::OutstandingLease).to receive(:create_from_request!).and_raise(GRPC::Unavailable)
          forge_installation_xid = "ari:cloud:ecosystem::installation/#{SecureRandom.uuid}"

          expect(Gitlab::ErrorTracking).not_to receive(:track_exception)

          expect { post :installed, params: params.merge(installationId: forge_installation_xid) }
            .to raise_error(Cells::TransactionRecord::Error)
        end
      end

      context 'in the current organization with an instance_url' do
        let_it_be(:native_installation) do
          create(:jira_connect_installation, :forge,
            cloud_id: cloud_id, organization: current_organization, instance_url: 'https://gitlab.example.com')
        end

        it 'forwards the installed event with the Connect credentials to the instance', :aggregate_failures do
          forward = stub_request(:post, 'https://gitlab.example.com/-/jira_connect/events/installed')
            .with(body: hash_including('clientKey' => client_key, 'sharedSecret' => shared_secret))

          subject

          expect(response).to have_gitlab_http_status(:ok)
          expect(forward).to have_been_requested
        end
      end

      context 'in another organization' do
        let_it_be(:native_installation) do
          create(:jira_connect_installation, :forge, cloud_id: cloud_id, organization: create(:organization))
        end

        it 'creates a new installation' do
          expect { subject }.to change { JiraConnectInstallation.count }.by(1)
        end
      end
    end

    context 'when the shared_secret param is missing' do
      let(:jwt_token) { Atlassian::Jwt.encode({ iss: client_key, qsh: 'test' }, 'some_secret') }

      let(:params) do
        {
          clientKey: client_key,
          baseUrl: base_url,
          displayUrl: display_url,
          jwt: jwt_token
        }
      end

      it 'returns 422 and logs the validation errors', :aggregate_failures do
        expect(Gitlab::IntegrationsLogger).to receive(:info).with(
          hash_including(
            integration: 'JiraConnect',
            message: 'JiraConnect lifecycle event rejected',
            jira_event_action: :create,
            jira_client_key: client_key,
            jira_errors: array_including(/Shared secret/)
          )
        )

        subject

        expect(response).to have_gitlab_http_status(:unprocessable_entity)
      end
    end

    context 'when an installation already exists' do
      let_it_be(:installation) do
        create(
          :jira_connect_installation,
          base_url: base_url,
          client_key: client_key,
          shared_secret: shared_secret,
          display_url: display_url,
          organization: current_organization
        )
      end

      it 'keeps the Forge installation id of the installation and logs another one', :aggregate_failures do
        held_xid = "ari:cloud:ecosystem::installation/#{SecureRandom.uuid}"
        JiraConnectInstallation.find(installation.id).update!(forge_installation_xid: held_xid)
        allow(Gitlab::IntegrationsLogger).to receive(:info)

        post :installed, params: params.merge(
          installationId: "ari:cloud:ecosystem::installation/#{SecureRandom.uuid}",
          displayUrl: 'https://new.example.com'
        )

        expect(response).to have_gitlab_http_status(:ok)
        expect(installation.reload).to have_attributes(forge_installation_xid: held_xid,
          display_url: 'https://new.example.com')
        expect(Gitlab::IntegrationsLogger).to have_received(:info)
          .with(hash_including(message: 'JiraConnect kept the Forge installation id of the installation'))
      end

      it 'updates the installation without an id that another installation holds', :aggregate_failures do
        other_xid = "ari:cloud:ecosystem::installation/#{SecureRandom.uuid}"
        create(:jira_connect_installation, :forge,
          cloud_id: 'other-site', organization: create(:organization), forge_installation_xid: other_xid)

        allow(Gitlab::IntegrationsLogger).to receive(:info)

        post :installed, params: params.merge(installationId: other_xid)

        expect(response).to have_gitlab_http_status(:ok)
        expect(installation.reload.forge_installation_xid).to be_nil
        expect(Gitlab::IntegrationsLogger).to have_received(:info)
          .with(hash_including(message: 'JiraConnect skipped the Forge installation id held by another installation'))
      end

      context 'when the Forge installation id cannot be claimed' do
        before do
          stub_config_cell(enabled: true)
          allow(Current).to receive(:cells_claims_leases?).and_return(true)
          allow(Cells::OutstandingLease).to receive(:create_from_request!).and_raise(GRPC::DeadlineExceeded)
        end

        it 'updates the installation without the id', :aggregate_failures do
          expect(Gitlab::ErrorTracking).to receive(:track_exception)
            .with(instance_of(Cells::TransactionRecord::Error), hash_including(jira_client_key: client_key))

          post :installed, params: params.merge(
            installationId: "ari:cloud:ecosystem::installation/#{SecureRandom.uuid}",
            displayUrl: 'https://new.example.com'
          )

          expect(response).to have_gitlab_http_status(:ok)
          expect(installation.reload).to have_attributes(forge_installation_xid: nil,
            display_url: 'https://new.example.com')
        end
      end

      it 'raises a claim error of an update without a Forge installation id' do
        allow(JiraConnectInstallations::UpdateService).to receive(:execute)
          .and_raise(Cells::TransactionRecord::Error)

        expect { post :installed, params: params }.to raise_error(Cells::TransactionRecord::Error)
      end

      it 'validates the JWT token in authorization header and returns 200 without creating a new installation', :aggregate_failures do
        expect { subject }.not_to change { JiraConnectInstallation.count }
        expect(response).to have_gitlab_http_status(:ok)
      end

      it 'uses the JiraConnectInstallations::UpdateService' do
        expect_next_instance_of(
          JiraConnectInstallations::UpdateService, installation, nil, anything, skip_jira_admin_check: true
        ) do |update_service|
          expect(update_service).to receive(:execute).and_call_original
        end

        subject
      end

      it 'passes current organization id to UpdateService' do
        expect(JiraConnectInstallations::UpdateService)
          .to receive(:execute)
          .with(
            installation,
            nil,
            ActionController::Parameters
              .new(shared_secret: shared_secret, organization_id: current_organization.id, base_url: base_url, display_url: display_url)
              .permit(:shared_secret, :base_url, :organization_id, :display_url),
            skip_jira_admin_check: true)
          .and_call_original

        subject
      end

      context 'when parameters include a new shared secret, base_url, and display_url' do
        let(:shared_secret) { 'new_secret' }
        let(:base_url) { 'https://new_test.atlassian.net' }
        let(:display_url) { 'https://new_custom.example.com' }

        it 'updates the installation', :aggregate_failures do
          subject

          expect(response).to have_gitlab_http_status(:ok)
          expect(installation.reload).to have_attributes(
            shared_secret: shared_secret,
            base_url: base_url,
            display_url: display_url
          )
        end
      end

      context 'when the new base_url is invalid' do
        let(:base_url) { 'invalid' }

        it 'renders 422 and logs the service error', :aggregate_failures do
          expect(Gitlab::IntegrationsLogger).to receive(:info).with(
            hash_including(
              integration: 'JiraConnect',
              message: 'JiraConnect lifecycle event rejected',
              jira_event_action: :update,
              jira_client_key: client_key,
              jira_errors: array_including(/Base url/)
            )
          )

          expect { subject }.not_to change { installation.reload.base_url }
          expect(response).to have_gitlab_http_status(:unprocessable_entity)
        end
      end
    end

    shared_examples 'generates JWT validation claims' do
      specify do
        expect_next_instance_of(Atlassian::JiraConnect::Jwt::Asymmetric, anything, expected_claims, anything) do |asymmetric_jwt|
          allow(asymmetric_jwt).to receive(:valid?).and_return(true)
        end

        subject
      end
    end

    context 'when additional_audience_url is not configured' do
      before do
        allow(Gitlab::CurrentSettings).to receive(:jira_connect_additional_audience_url)
          .and_return(nil)
      end

      context 'when enforce_jira_base_url_https is true' do
        before do
          allow(Gitlab.config.jira_connect).to receive(:enforce_jira_base_url_https).and_return(true)
        end

        let(:expected_claims) do
          {
            aud: ['https://test.host/-/jira_connect'],
            iss: anything,
            qsh: anything
          }
        end

        it_behaves_like 'generates JWT validation claims'
      end

      context 'when enforce_jira_base_url_https is false' do
        before do
          allow(Gitlab.config.jira_connect).to receive(:enforce_jira_base_url_https).and_return(false)
        end

        let(:expected_claims) do
          {
            aud: ['http://test.host/-/jira_connect'],
            iss: anything,
            qsh: anything
          }
        end

        it_behaves_like 'generates JWT validation claims'
      end
    end

    context 'when additional_audience_url is configured' do
      context 'when enforce_jira_base_url_https is true' do
        before do
          allow(Gitlab::CurrentSettings).to receive(:jira_connect_additional_audience_url).and_return('https://proxy.host')
          allow(Gitlab.config.jira_connect).to receive(:enforce_jira_base_url_https).and_return(true)
        end

        let(:expected_claims) do
          {
            aud: [
              'https://test.host/-/jira_connect',
              'https://proxy.host/-/jira_connect'
            ],
            iss: anything,
            qsh: anything
          }
        end

        it_behaves_like 'generates JWT validation claims'
      end

      context 'when enforce_jira_base_url_https is false' do
        before do
          allow(Gitlab::CurrentSettings).to receive(:jira_connect_additional_audience_url).and_return('https://proxy.host')
          allow(Gitlab.config.jira_connect).to receive(:enforce_jira_base_url_https).and_return(false)
        end

        let(:expected_claims) do
          {
            aud: [
              'http://test.host/-/jira_connect',
              'https://proxy.host/-/jira_connect'
            ],
            iss: anything,
            qsh: anything
          }
        end

        it_behaves_like 'generates JWT validation claims'
      end
    end
  end

  describe '#uninstalled' do
    let_it_be(:installation) { create(:jira_connect_installation, organization: current_organization) }

    let(:client_key) { installation.client_key }
    let(:jwt_token) { Atlassian::Jwt.encode({ iss: client_key, qsh: 'test' }, installation.shared_secret) }
    let(:params) do
      {
        clientKey: client_key,
        baseUrl: 'https://test.atlassian.net',
        jwt: jwt_token
      }
    end

    it_behaves_like 'verifies asymmetric JWT token' do
      let(:send_request) { post :uninstalled, params: params }
    end

    subject(:post_uninstalled) { post :uninstalled, params: params }

    context 'when JWT is invalid' do
      include_context 'invalid JWT token'

      it 'does not delete the installation' do
        expect { post_uninstalled }.not_to change { JiraConnectInstallation.count }
      end
    end

    context 'when JWT is valid' do
      include_context 'valid JWT token'

      let(:jira_base_path) { '/-/jira_connect' }
      let(:jira_event_path) { '/-/jira_connect/events/uninstalled' }

      it 'calls the DestroyService and returns ok in case of success' do
        expect_next_instance_of(JiraConnectInstallations::DestroyService, installation, jira_base_path, jira_event_path) do |destroy_service|
          expect(destroy_service).to receive(:execute).and_return(true)
        end

        post_uninstalled

        expect(response).to have_gitlab_http_status(:ok)
      end

      it 'calls the DestroyService and returns unprocessable_entity in case of failure' do
        expect_next_instance_of(JiraConnectInstallations::DestroyService, installation, jira_base_path, jira_event_path) do |destroy_service|
          expect(destroy_service).to receive(:execute).and_return(false)
        end

        expect(Gitlab::IntegrationsLogger).to receive(:info).with(
          hash_including(
            integration: 'JiraConnect',
            message: 'JiraConnect lifecycle event rejected',
            jira_event_action: :uninstall,
            jira_client_key: client_key
          )
        )

        post_uninstalled

        expect(response).to have_gitlab_http_status(:unprocessable_entity)
      end

      context 'when no installation matches the client key' do
        let(:client_key) { 'unknown-client-key' }

        it 'logs the event and returns ok without calling the DestroyService' do
          expect(JiraConnectInstallations::DestroyService).not_to receive(:execute)
          expect(Gitlab::IntegrationsLogger).to receive(:info).with(
            hash_including(
              jira_event_action: :uninstall, jira_client_key: client_key, jira_errors: ['Installation not found']
            )
          )

          post_uninstalled

          expect(response).to have_gitlab_http_status(:ok)
        end
      end
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'

RSpec.describe API::Internal::Shellhorse, feature_category: :source_code_management do
  include GitlabShellHelpers
  include APIInternalBaseHelpers
  include NamespaceStorageHelpers

  describe "POST /internal/shellhorse/git_audit_event", :clean_gitlab_redis_shared_state do
    using RSpec::Parameterized::TableSyntax

    let_it_be_with_reload(:user) { create(:user) }
    let_it_be(:group) { create(:group, :public) }
    let_it_be_with_reload(:project) { create(:project, :repository, :wiki_repo, namespace: group) }
    let(:allowed_ip) { '150.168.0.1' }
    let(:gl_repository) { "project-#{project.id}" }
    let(:key) { create(:key, user: user) }

    include_context 'workhorse headers'

    before do
      stub_licensed_features(external_audit_events: true)
      create(:audit_events_group_external_streaming_destination, group: group)
      create(:ip_restriction, group: group, range: allowed_ip)

      allow(::Gitlab::Audit::Auditor).to receive(:audit)
    end

    subject(:send_audit_event) do
      post api('/internal/shellhorse/git_audit_event'), params: valid_params, headers: header
    end

    context 'when resolving Current.organization' do
      let_it_be(:organization) { create(:organization) }
      let_it_be(:org_project) do
        create(:project, :repository, group: create(:group, organization: organization), organization: organization)
      end

      let(:header) { gitlab_shell_internal_api_request_header }
      let(:valid_params) do
        {
          protocol: 'ssh',
          action: 'git-upload-pack',
          username: key.user.username,
          gl_repository: "project-#{org_project.id}",
          changes: '_any'
        }
      end

      it 'derives the organization from the repository' do
        expect(::API::API::LOG_FORMATTER).to receive(:call) do |_severity, _datetime, _, data|
          expect(data.stringify_keys).to include('meta.organization_id' => organization.id)
        end

        post api('/internal/shellhorse/git_audit_event'), params: valid_params, headers: header

        expect(response).to have_gitlab_http_status(:ok)
      end
    end

    shared_examples 'break response in several invalid cases' do
      let(:action) { 'git-upload-pack' }
      let(:packfile_stats) { { wants: 0, haves: 0 } }

      context "with invalid action" do
        let(:action) { 'git_invalid_action' }

        it 'responds with bad request' do
          send_audit_event

          expect(response).to have_gitlab_http_status(:bad_request)
          expect(json_response['status']).to be(false)
          expect(json_response['message']).to eq('No valid action specified')
        end
      end

      context "when user does not exist" do
        before do
          valid_params.merge!({ username: 'none_user' })
        end

        it 'response with no audit event needed' do
          send_audit_event

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['status']).to be_falsey
          expect(json_response['message']).to eq('No git audit event needed')
        end
      end

      context "when project does not exist" do
        before do
          valid_params.merge!({ gl_repository: "project-#{non_existing_record_id}" })
        end

        it 'response with no audit event needed' do
          send_audit_event

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['status']).to be_falsey
          expect(json_response['message']).to eq('No git audit event needed')
        end
      end

      # The operation was already authorized, so the event is emitted even without
      # standalone project access (for example, CI job token operations).
      context "when actor lacks standalone repository access" do
        before do
          project.add_guest(user)
        end

        context "when git upload pack" do
          it 'logs the audit event' do
            expect(::Gitlab::Audit::Auditor).to receive(:audit)
              .with(a_hash_including(author: user, scope: project, target: project)).once

            send_audit_event

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response["status"]).to be_truthy
          end
        end

        context "when git receive pack" do
          let(:action) { 'git-receive-pack' }

          it 'logs the audit event' do
            expect(::Gitlab::Audit::Auditor).to receive(:audit)
              .with(a_hash_including(author: user, scope: project, target: project)).once

            send_audit_event

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response["status"]).to be_truthy
          end
        end
      end
    end

    # Gitlab Shell only serves SSH and Gitlab Workhorse only serves HTTP.
    { 'ssh' => 'Gitlab Shell', 'http' => 'Gitlab Workhorse' }.each do |protocol, caller|
      context "when #{caller} requests with #{protocol} protocol" do
        let(:header) { protocol == 'ssh' ? gitlab_shell_internal_api_request_header : workhorse_headers }
        let(:valid_params) do
          {
            protocol: protocol,
            action: action,
            username: key.user.username,
            gl_repository: gl_repository,
            packfile_stats: packfile_stats,
            check_ip: allowed_ip,
            changes: '_any',
            written_bytes: 1048576,
            received_bytes: 2048
          }
        end

        let(:expected_msg) do
          {
            protocol: protocol, action: action, verb: verb,
            written_bytes: 1048576, received_bytes: 2048,
            gl_key_type: 'key', gl_key_id: key.id
          }
        end

        context 'when the user is a developer' do
          let(:valid_params) { super().merge(key_id: key.id) }

          # The SSH client IP comes from `check_ip`, outside the message.
          let(:expected_audit) do
            audit_message = {
              name: 'repository_git_operation',
              stream_only: true,
              author: user,
              scope: project,
              target: project,
              message: expected_msg
            }

            if protocol == 'ssh'
              a_hash_including(audit_message.merge(ip_address: allowed_ip))
            else
              a_hash_including(audit_message).and(not_include(:ip_address))
            end
          end

          before do
            project.add_developer(user)
          end

          where(:action, :verb, :packfile_stats) do
            'git-receive-pack' | 'push'     | {}
            'git-upload-pack'  | 'clone'    | { wants: 2 }           #=> { wants: 2, haves: 0 }
            'git-upload-pack'  | 'pull'     | { wants: 2, haves: 2 } #=> { wants: 2, haves: 2 }
            'git-upload-pack'  | 'pull'     | { haves: 2 }           #=> { wants: 0, haves: 2 }
            'git-upload-pack'  | 'pull'     | {}                     #=> { wants: 0, haves: 0 }
          end

          with_them do
            it "logs git #{params[:verb]} streaming audit event for #{params[:action]}" do
              expect(::Gitlab::Audit::Auditor).to receive(:audit).with(expected_audit).once

              send_audit_event

              expect(response).to have_gitlab_http_status(:ok)
              expect(json_response["status"]).to be_truthy
              expect(json_response["message"]).to eq(expected_msg.stringify_keys)
            end

            context 'when no streaming destination would receive the event' do
              before do
                AuditEvents::Group::ExternalStreamingDestination.delete_all
              end

              it "does not log git #{params[:verb]} streaming audit event for #{params[:action]}" do
                expect(::Gitlab::Audit::Auditor).not_to receive(:audit)

                send_audit_event

                expect(response).to have_gitlab_http_status(:ok)
                expect(json_response["message"]).to eq('No git audit event needed')
              end
            end
          end
        end

        it_behaves_like 'break response in several invalid cases'
      end
    end

    # SSH requests from gitlab-shell may omit the data transfer size params.
    context 'when data transfer size params are absent' do
      let(:header) { gitlab_shell_internal_api_request_header }
      let(:action) { 'git-upload-pack' }
      let(:valid_params) do
        {
          protocol: 'ssh',
          action: action,
          username: key.user.username,
          gl_repository: gl_repository,
          packfile_stats: { wants: 2 },
          check_ip: allowed_ip,
          changes: '_any'
        }
      end

      before_all do
        project.add_developer(user)
      end

      it 'does not include written_bytes or received_bytes in the audit message or response' do
        expected_audit = a_hash_including(
          name: 'repository_git_operation',
          stream_only: true,
          author: user,
          scope: project,
          target: project,
          message: hash_excluding(:written_bytes, :received_bytes)
        )

        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(expected_audit).once

        post api('/internal/shellhorse/git_audit_event'), params: valid_params, headers: header

        expect(response).to have_gitlab_http_status(:ok)
        expect(json_response["status"]).to be_truthy
        expect(json_response["message"]).not_to have_key('written_bytes')
        expect(json_response["message"]).not_to have_key('received_bytes')
      end
    end

    context 'when Gitlab Shell sends SSH certificate provenance' do
      let(:header) { gitlab_shell_internal_api_request_header }
      let(:action) { 'git-upload-pack' }
      let(:packfile_stats) { { wants: 2 } }
      let(:ca_fingerprint) { 'SHA256:2bXp0Hk2X0yL8wN1aRk6vY0oZ3cQ4mT5sU7eF9gH1jI' }
      let(:certificate_identity) { 'Sidney.Jones@Example.com' }
      let(:certificate_trust_source) { 'group' }
      let(:certificate_params) do
        {
          ca_fingerprint: ca_fingerprint,
          certificate_identity: certificate_identity,
          certificate_trust_source: certificate_trust_source
        }
      end

      let(:valid_params) do
        {
          protocol: 'ssh',
          action: action,
          username: user.username,
          gl_repository: gl_repository,
          packfile_stats: packfile_stats,
          check_ip: allowed_ip,
          changes: '_any'
        }.merge(certificate_params)
      end

      subject(:send_audit_event) do
        post api('/internal/shellhorse/git_audit_event'), params: valid_params, headers: header
      end

      before_all do
        project.add_developer(user)
      end

      def expect_audit_message(message_matcher)
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(a_hash_including(
          name: 'repository_git_operation',
          stream_only: true,
          author: user,
          scope: project,
          target: project,
          message: message_matcher
        )).once
      end

      it 'includes the certificate provenance in the audit message and response', :aggregate_failures do
        expect_audit_message(a_hash_including(verb: 'clone', **certificate_params))

        send_audit_event

        expect(response).to have_gitlab_http_status(:ok)
        expect(json_response['message']).to include(certificate_params.stringify_keys)
      end

      it 'keeps the certificate identity separate from the resolved username and key details' do
        expect_audit_message(
          a_hash_including(certificate_identity: 'Sidney.Jones@Example.com')
            .and(exclude(:gl_key_type, :gl_key_id, :username))
        )

        send_audit_event

        expect(response).to have_gitlab_http_status(:ok)
      end

      context 'when the certificate identity is exactly 1024 characters' do
        let(:certificate_identity) { 'a' * 1_024 }

        it 'preserves the identity in the audit message and response', :aggregate_failures do
          expect_audit_message(a_hash_including(certificate_identity: certificate_identity))

          send_audit_event

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['message']['certificate_identity']).to eq(certificate_identity)
        end
      end

      context 'when the event is streamed with an oversized certificate identity' do
        let(:certificate_identity) { 'é' * 1_025 }
        let(:expected_certificate_params) { certificate_params.merge(certificate_identity: "#{'é' * 1_021}...") }

        before do
          stub_licensed_features(external_audit_events: true)
          allow(::Gitlab::Audit::Auditor).to receive(:audit).and_call_original
        end

        it 'serializes the certificate provenance under details.custom_message without saving an event',
          :aggregate_failures do
          streamed_payload = nil
          expect(::AuditEvents::AuditEventStreamingWorker).to receive(:perform_async)
            .with('repository_git_operation', nil, anything) do |_name, _id, json|
              streamed_payload = Gitlab::Json::SafeParser.parse(json)
            end

          expect { send_audit_event }.not_to change { AuditEvents::ProjectAuditEvent.count }

          expect(response).to have_gitlab_http_status(:ok)
          expect(streamed_payload.dig('details', 'custom_message'))
            .to include(expected_certificate_params.stringify_keys)
          expect(json_response['message']).to include(expected_certificate_params.stringify_keys)
        end
      end
    end

    shared_examples 'logs git streaming audit event' do
      it 'logs git streaming audit event' do
        expected_audit = a_hash_including(
          name: 'repository_git_operation',
          stream_only: true,
          author: expected_author,
          scope: project,
          target: project
        )

        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(expected_audit).once

        subject

        expect(response).to have_gitlab_http_status(:ok)
        expect(json_response['status']).to be_truthy
      end
    end

    # Deploy Key actor
    context 'when Gitlab Shell requests with ssh protocol for deploy keys' do
      let(:header) { gitlab_shell_internal_api_request_header }
      let(:base_params) do
        {
          action: 'git-upload-pack',
          gl_repository: gl_repository,
          packfile_stats: {},
          check_ip: allowed_ip,
          changes: '_any'
        }
      end

      context 'when actor is a deploy key with ghost user' do
        let(:deploy_key) { create(:deploy_key) }
        let(:expected_author) { deploy_key }
        let(:valid_params) { base_params.merge(protocol: 'ssh', key_id: deploy_key.id) }

        before do
          create(:deploy_keys_project, project: project, deploy_key: deploy_key)
        end

        it_behaves_like 'logs git streaming audit event'
      end

      context 'when actor is a deploy key with human user' do
        let(:deploy_key) { create(:deploy_key, user: user) }
        let(:expected_author) { deploy_key }
        let(:valid_params) { base_params.merge(protocol: 'ssh', key_id: deploy_key.id, packfile_stats: { wants: 2 }) }

        before do
          project.add_developer(user)
          create(:deploy_keys_project, project: project, deploy_key: deploy_key)
        end

        it_behaves_like 'logs git streaming audit event'

        it 'includes the deploy key details in the audit message' do
          expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
            a_hash_including(message: a_hash_including(gl_key_type: 'deploy_key', gl_key_id: deploy_key.id))
          ).once

          post api('/internal/shellhorse/git_audit_event'), params: valid_params, headers: header
        end
      end
    end

    # Deploy Token actor
    context 'when Gitlab Workhorse requests with http protocol for deploy tokens' do
      let(:header) { workhorse_headers }
      let(:deploy_token) { create(:deploy_token, :project, projects: [project]) }
      let(:valid_params) do
        {
          protocol: 'http',
          action: 'git-upload-pack',
          gl_repository: gl_repository,
          identifier: "deploy-token-#{deploy_token.id}",
          username: "unrelated-user",
          packfile_stats: {},
          changes: '_any'
        }
      end

      context 'when actor is a deploy token' do
        let(:expected_author) { deploy_token }

        it_behaves_like 'logs git streaming audit event'
      end

      context 'when deploy token does not have project access' do
        let_it_be(:other_project) { create(:project, :repository) }
        let(:deploy_token) { create(:deploy_token, :project, projects: [other_project]) }
        let(:expected_author) { deploy_token }

        it_behaves_like 'logs git streaming audit event'
      end
    end

    # A CI job token authorizes the operation upstream, so the user may have no project membership.
    context 'when Gitlab Workhorse requests with http protocol for CI job token users' do
      let_it_be(:private_group) { create(:group, :private) }
      let_it_be(:private_project) { create(:project, :repository, :private, group: private_group) }
      let(:header) { workhorse_headers }
      let(:gl_repository) { "project-#{private_project.id}" }
      let(:valid_params) do
        {
          protocol: 'http',
          action: 'git-upload-pack',
          gl_repository: gl_repository,
          identifier: "user-#{actor_user.id}",
          username: actor_user.username,
          packfile_stats: {},
          changes: '_any'
        }
      end

      before do
        create(:audit_events_group_external_streaming_destination, group: private_group)
      end

      shared_examples 'logs audit event for job token user' do
        it 'logs the audit event with the user as author' do
          expect(::Gitlab::Audit::Auditor).to receive(:audit)
            .with(a_hash_including(
              name: 'repository_git_operation',
              author: actor_user,
              scope: private_project,
              target: private_project
            )).once

          post api('/internal/shellhorse/git_audit_event'), params: valid_params, headers: header

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['status']).to be_truthy
        end
      end

      context 'when the user is a security policy bot without project membership' do
        let_it_be(:actor_user) { create(:user, :security_policy_bot) }

        it_behaves_like 'logs audit event for job token user'
      end

      context 'when the user is a human without project membership' do
        let_it_be(:actor_user) { create(:user) }

        it_behaves_like 'logs audit event for job token user'
      end
    end
  end
end

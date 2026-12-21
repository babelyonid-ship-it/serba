# frozen_string_literal: true

require 'spec_helper'
require 'gitlab/duo_workflow_service'

RSpec.describe API::Ai::DuoWorkflows::Workflows, :with_current_organization, feature_category: :runner_execution do # rubocop:disable RSpec/SpecFilePathFormat -- split from workflows_spec.rb by endpoint
  include_context 'with Duo Workflows API setup'

  shared_context 'with file attachments allowed for the instance' do
    before do
      ::Ai::Setting.for_organization(project.organization).update!(duo_workflow_file_attachments_enabled: true)
    end
  end

  shared_examples 'a session file endpoint gated on file attachments' do |success_status|
    context 'when the dap_web_chat_file_attachments flag is disabled' do
      before do
        stub_feature_flags(dap_web_chat_file_attachments: false)
      end

      it 'returns not found' do
        request

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'when file attachments are turned off for the instance' do
      before do
        ::Ai::Setting.for_organization(project.organization).update!(duo_workflow_file_attachments_enabled: false)
      end

      it 'returns not found' do
        request

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'on GitLab.com', :saas_gitlab_com_subscriptions do
      context 'when file attachments are allowed for the top-level group' do
        before do
          create(:namespace_ai_settings, namespace: group, duo_workflow_file_attachments_enabled: true)
          ::Ai::Setting.for_organization(project.organization).update!(duo_workflow_file_attachments_enabled: false)
        end

        it 'ignores the instance setting' do
          request

          expect(response).to have_gitlab_http_status(success_status)
        end
      end

      context 'when file attachments are not allowed for the top-level group' do
        before do
          create(:namespace_ai_settings, namespace: group, duo_workflow_file_attachments_enabled: false)
        end

        it 'returns not found even though the instance allows them' do
          request

          expect(response).to have_gitlab_http_status(:not_found)
        end
      end
    end
  end

  describe 'POST /ai/duo_workflows/workflows/:workflow_id/session_files/authorize' do
    include_context 'workhorse headers'

    let(:path) { "/ai/duo_workflows/workflows/#{workflow.id}/session_files/authorize" }

    subject(:request) { post api(path, user), headers: workhorse_headers }

    include_context 'with file attachments allowed for the instance'

    it 'authorizes the upload with the session file size limit', :aggregate_failures do
      request

      expect(response).to have_gitlab_http_status(:ok)
      expect(response.media_type.to_s).to eq(Gitlab::Workhorse::INTERNAL_API_CONTENT_TYPE)
      expect(json_response['TempPath']).to eq(Ai::DuoWorkflows::SessionFileUploader.workhorse_local_upload_path)
      expect(json_response['MaximumSize']).to eq(Ai::DuoWorkflows::SessionFile::MAX_SIZE)
    end

    it 'rejects requests that bypassed gitlab-workhorse', :verify_workhorse_jwt do
      workhorse_headers.delete(Gitlab::Workhorse::INTERNAL_API_REQUEST_HEADER)

      request

      expect(response).to have_gitlab_http_status(:forbidden)
    end

    context 'when direct upload is enabled' do
      before do
        stub_uploads_object_storage(Ai::DuoWorkflows::SessionFileUploader, enabled: true, direct_upload: true)
      end

      it 'responds with the remote object details', :aggregate_failures do
        request

        expect(response).to have_gitlab_http_status(:ok)
        expect(json_response).not_to have_key('TempPath')
        expect(json_response['RemoteObject']).to include('ID', 'GetURL', 'StoreURL', 'DeleteURL')
      end
    end

    context 'when the workflow belongs to another user' do
      let_it_be(:other_workflow) { create(:duo_workflows_workflow, project: project) }
      let(:path) { "/ai/duo_workflows/workflows/#{other_workflow.id}/session_files/authorize" }

      it 'returns not found' do
        request

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'when the duo_workflow_session_file_persistent_uploads flag is disabled' do
      before do
        stub_feature_flags(duo_workflow_session_file_persistent_uploads: false)
      end

      it 'returns not found' do
        request

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    it_behaves_like 'a session file endpoint gated on file attachments', :ok
  end

  describe 'POST /ai/duo_workflows/workflows/:workflow_id/session_files' do
    include WorkhorseHelpers
    include_context 'workhorse headers'

    let(:path) { "/ai/duo_workflows/workflows/#{workflow.id}/session_files" }
    let(:file) { fixture_file_upload('spec/fixtures/dk.png', 'image/png') }
    let(:url) { api(path, user) }
    let(:request_headers) { workhorse_headers }

    subject(:request) do
      workhorse_finalize(
        url,
        method: :post,
        file_key: :file,
        params: { file: file },
        headers: request_headers,
        send_rewritten_field: true
      )
    end

    include_context 'with file attachments allowed for the instance'

    it 'creates a session file for the workflow', :aggregate_failures do
      expect { request }.to change { workflow.session_files.count }.by(1)

      session_file = workflow.session_files.last

      expect(response).to have_gitlab_http_status(:created)
      expect(json_response).to include(
        'id' => session_file.id,
        'workflow_id' => workflow.id,
        'size' => file.size,
        'content_type' => 'image/png',
        'filename' => 'dk.png'
      )
      expect(session_file).to have_attributes(project_id: project.id, namespace_id: nil)
    end

    context 'when the file is not a supported image' do
      let(:file) { fixture_file_upload('spec/fixtures/sample.pdf', 'image/png') }

      it 'rejects the upload by its filename rather than the declared type', :aggregate_failures do
        expect { request }.not_to change { Ai::DuoWorkflows::SessionFile.count }

        expect(response).to have_gitlab_http_status(:bad_request)
        expect(json_response['message']).to include('Content type is not included in the list')
      end
    end

    context 'when the filename is too long' do
      before do
        allow(file).to receive(:original_filename).and_return("#{'a' * 256}.png")
      end

      it 'rejects the upload', :aggregate_failures do
        expect { request }.not_to change { Ai::DuoWorkflows::SessionFile.count }

        expect(response).to have_gitlab_http_status(:bad_request)
        expect(json_response['message']).to eq('400 Bad request - File name is too long')
      end
    end

    context 'when the user has reached their file count limit' do
      before do
        stub_const('Ai::DuoWorkflows::SessionFile::MAX_FILES_PER_USER', 1)
        create(:duo_workflows_session_file, workflow: workflow)
      end

      it 'rejects the upload', :aggregate_failures do
        expect { request }.not_to change { Ai::DuoWorkflows::SessionFile.count }

        expect(response).to have_gitlab_http_status(:forbidden)
        expect(json_response).to eq('message' => { 'error' => 'User has reached the limit of 1 files' })
      end

      context 'when the file also fails another validation' do
        let(:file) { fixture_file_upload('spec/fixtures/sample.pdf', 'image/png') }

        it 'returns only the limit error', :aggregate_failures do
          expect { request }.not_to change { Ai::DuoWorkflows::SessionFile.count }

          expect(response).to have_gitlab_http_status(:forbidden)
          expect(json_response).to eq('message' => { 'error' => 'User has reached the limit of 1 files' })
        end
      end
    end

    context 'when rate limited' do
      it 'throttles uploads, keyed by the caller', :aggregate_failures do
        expect(Gitlab::ApplicationRateLimiter).to receive(:throttled_request?)
          .with(anything, anything, :duo_workflow_session_file_upload, scope: { user: have_attributes(id: user.id) })
          .and_return(true)

        expect { request }.not_to change { Ai::DuoWorkflows::SessionFile.count }

        expect(response).to have_gitlab_http_status(:too_many_requests)
      end
    end

    context 'when the workflow belongs to another user' do
      let_it_be(:other_workflow) { create(:duo_workflows_workflow, project: project) }
      let(:path) { "/ai/duo_workflows/workflows/#{other_workflow.id}/session_files" }

      it 'returns not found' do
        expect { request }.not_to change { Ai::DuoWorkflows::SessionFile.count }

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'when the user is not authenticated' do
      let(:url) { api(path) }

      it 'returns unauthorized' do
        expect { request }.not_to change { Ai::DuoWorkflows::SessionFile.count }

        expect(response).to have_gitlab_http_status(:unauthorized)
      end
    end

    context 'when the token is invalid' do
      let(:url) { api(path) }
      let(:request_headers) { workhorse_headers.merge('PRIVATE-TOKEN' => 'invalid-token') }

      it 'returns unauthorized' do
        expect { request }.not_to change { Ai::DuoWorkflows::SessionFile.count }

        expect(response).to have_gitlab_http_status(:unauthorized)
      end
    end

    it_behaves_like 'authorizing granular token permissions', :update_duo_workflow,
      expected_success_status: :created do
      let(:boundary_object) { :user }
      let(:url) { api(path, personal_access_token: pat) }
    end

    context 'when the duo_workflow_session_file_persistent_uploads flag is disabled' do
      before do
        stub_feature_flags(duo_workflow_session_file_persistent_uploads: false)
      end

      it 'returns not found' do
        expect { request }.not_to change { Ai::DuoWorkflows::SessionFile.count }

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    it_behaves_like 'a session file endpoint gated on file attachments', :created
  end

  describe 'GET /ai/duo_workflows/workflows/:workflow_id/session_files/:file_id' do
    # Not let_it_be: stored files are removed after each example.
    let(:session_file) { create(:duo_workflows_session_file, workflow: workflow) }

    let(:path) { "/ai/duo_workflows/workflows/#{workflow.id}/session_files/#{session_file.id}" }

    subject(:request) { get api(path, user) }

    include_context 'with file attachments allowed for the instance'

    it 'returns the file with its contents base64 encoded', :aggregate_failures do
      get api(path, user)

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response).to include(
        'id' => session_file.id,
        'workflow_id' => workflow.id,
        'content_type' => 'image/png',
        'filename' => 'dk.png',
        'data' => Base64.strict_encode64(File.binread('spec/fixtures/dk.png'))
      )
    end

    it 'is reachable with an ai_workflows token' do
      get api(path, oauth_access_token: ai_workflows_oauth_token)

      expect(response).to have_gitlab_http_status(:ok)
    end

    context 'when the file belongs to another session' do
      let_it_be(:other_session_file) do
        create(:duo_workflows_session_file, workflow: create(:duo_workflows_workflow, user: user, project: project))
      end

      let(:path) { "/ai/duo_workflows/workflows/#{workflow.id}/session_files/#{other_session_file.id}" }

      it 'returns not found' do
        get api(path, user)

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'when the workflow belongs to another user' do
      let(:other_workflow) { create(:duo_workflows_workflow, project: project) }
      let(:session_file) { create(:duo_workflows_session_file, workflow: other_workflow) }
      let(:path) { "/ai/duo_workflows/workflows/#{other_workflow.id}/session_files/#{session_file.id}" }

      it 'returns not found' do
        get api(path, user)

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'when the user is not authenticated' do
      it 'returns unauthorized' do
        get api(path)

        expect(response).to have_gitlab_http_status(:unauthorized)
      end
    end

    context 'when the token is invalid' do
      it 'returns unauthorized' do
        get api(path), headers: { 'PRIVATE-TOKEN' => 'invalid-token' }

        expect(response).to have_gitlab_http_status(:unauthorized)
      end
    end

    context 'when the ai_workflows token belongs to a different user' do
      let_it_be(:other_user) { create(:user, maintainer_of: project) }
      let_it_be(:other_ai_workflows_token) { create(:oauth_access_token, user: other_user, scopes: [:ai_workflows]) }

      it 'returns not found' do
        get api(path, oauth_access_token: other_ai_workflows_token)

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    it_behaves_like 'authorizing granular token permissions', :read_duo_workflow do
      let(:boundary_object) { :user }
      let(:request) { get api(path, personal_access_token: pat) }
    end

    context 'when the duo_workflow_session_file_persistent_uploads flag is disabled' do
      before do
        stub_feature_flags(duo_workflow_session_file_persistent_uploads: false)
      end

      it 'returns not found' do
        get api(path, user)

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    it_behaves_like 'a session file endpoint gated on file attachments', :ok
  end

  describe 'GET /ai/duo_workflows/workflows/:workflow_id/session_files/:file_id/raw' do
    # Not let_it_be: stored files are removed after each example.
    let(:session_file) { create(:duo_workflows_session_file, workflow: workflow) }

    let(:path) { "/ai/duo_workflows/workflows/#{workflow.id}/session_files/#{session_file.id}/raw" }

    subject(:request) { get api(path, user) }

    it 'returns the raw file with its stored content type', :aggregate_failures do
      request

      expect(response).to have_gitlab_http_status(:ok)
      expect(response.media_type).to eq('image/png')
      expect(response.headers['Content-Disposition']).to include('attachment', 'dk.png')
      expect(response.headers['X-Sendfile']).to eq(session_file.file.path)
    end

    context 'when file attachments are turned off for the instance' do
      before do
        ::Ai::Setting.for_organization(project.organization).update!(duo_workflow_file_attachments_enabled: false)
      end

      it 'still returns the file' do
        request

        expect(response).to have_gitlab_http_status(:ok)
      end
    end

    context 'when the dap_web_chat_file_attachments flag is disabled' do
      before do
        stub_feature_flags(dap_web_chat_file_attachments: false)
      end

      it 'still returns the file' do
        request

        expect(response).to have_gitlab_http_status(:ok)
      end
    end

    context 'when the file is in object storage' do
      before do
        stub_uploads_object_storage(Ai::DuoWorkflows::SessionFileUploader)
        session_file.file.migrate!(ObjectStorage::Store::REMOTE)
      end

      it 'redirects to a URL that keeps the content type and attachment disposition', :aggregate_failures do
        request

        expect(response).to have_gitlab_http_status(:found)
        expect(response.location).to include(
          'response-content-type=image%2Fpng',
          'response-content-disposition=attachment'
        )
      end
    end

    it 'is not reachable with an ai_workflows token' do
      get api(path, oauth_access_token: ai_workflows_oauth_token)

      expect(response).to have_gitlab_http_status(:forbidden)
    end

    context 'when the file belongs to another session' do
      let_it_be(:other_session_file) do
        create(:duo_workflows_session_file, workflow: create(:duo_workflows_workflow, user: user, project: project))
      end

      let(:path) { "/ai/duo_workflows/workflows/#{workflow.id}/session_files/#{other_session_file.id}/raw" }

      it 'returns not found' do
        request

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'when the workflow belongs to another user' do
      let(:other_workflow) { create(:duo_workflows_workflow, project: project) }
      let(:session_file) { create(:duo_workflows_session_file, workflow: other_workflow) }
      let(:path) { "/ai/duo_workflows/workflows/#{other_workflow.id}/session_files/#{session_file.id}/raw" }

      it 'returns not found' do
        request

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'when the workflow owner has lost access to the project' do
      before do
        project.members.find_by(user: user).destroy!
        group.members.find_by(user: user).destroy!
      end

      it 'returns forbidden' do
        request

        expect(response).to have_gitlab_http_status(:forbidden)
      end
    end

    context 'when the user is not authenticated' do
      it 'returns unauthorized' do
        get api(path)

        expect(response).to have_gitlab_http_status(:unauthorized)
      end
    end

    it_behaves_like 'authorizing granular token permissions', :read_duo_workflow do
      let(:boundary_object) { :user }
      let(:request) { get api(path, personal_access_token: pat) }
    end

    context 'when the duo_workflow_session_file_persistent_uploads flag is disabled' do
      before do
        stub_feature_flags(duo_workflow_session_file_persistent_uploads: false)
      end

      it 'returns not found' do
        request

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end
  end
end

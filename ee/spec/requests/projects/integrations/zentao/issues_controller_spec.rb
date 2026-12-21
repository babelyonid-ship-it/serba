# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Projects::Integrations::Zentao::IssuesController, feature_category: :team_planning do
  let_it_be(:project) { create(:project) }
  let_it_be(:user) { create(:user, developer_of: project) }
  let_it_be(:zentao_integration) { create(:zentao_integration, project: project) }

  before do
    stub_licensed_features(zentao_issues_integration: true)
    sign_in(user)
  end

  describe 'GET /:namespace/:project/-/integrations/zentao/issues' do
    context 'when zentao_issues_integration licensed feature is not available' do
      before do
        stub_licensed_features(zentao_issues_integration: false)
      end

      it 'returns 404 status' do
        get project_integrations_zentao_issues_path(project)

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    it_behaves_like 'unauthorized when external service denies access' do
      subject { get project_integrations_zentao_issues_path(project) }
    end

    it 'renders the issues list page' do
      get project_integrations_zentao_issues_path(project)

      expect(response).to have_gitlab_http_status(:ok)
      expect(response.body).to have_css('.js-zentao-issues-list')
    end

    context 'with json request' do
      let(:zentao_issue) { [] }

      it 'returns a list of serialized zentao issues' do
        expect_next_instance_of(::Gitlab::Zentao::Query) do |query|
          expect(query).to receive(:issues).and_return(zentao_issue)
        end

        expect_next_instance_of(Integrations::ZentaoSerializers::IssueSerializer) do |serializer|
          expect(serializer).to receive(:represent).with(zentao_issue, project: project)
        end

        get project_integrations_zentao_issues_path(project, format: :json)
      end

      it 'renders bad request for Error' do
        expect_next_instance_of(::Gitlab::Zentao::Query) do |query|
          expect(query).to receive(:issues).and_raise(::Gitlab::Zentao::Client::Error)
        end
        expect(Gitlab::ErrorTracking).to receive(:track_exception)

        get project_integrations_zentao_issues_path(project, format: :json)

        expect(response).to have_gitlab_http_status(:bad_request)
        expect(json_response['errors'])
          .to match_array [s_('ZentaoIntegration|An error occurred while requesting data from the ZenTao service.')]
      end
    end
  end

  describe 'GET /:namespace/:project/-/integrations/zentao/issues/:id' do
    context 'when zentao_issues_integration licensed feature is not available' do
      before do
        stub_licensed_features(zentao_issues_integration: false)
      end

      it 'returns 404 status' do
        get project_integrations_zentao_issue_path(project, 1)

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'when zentao_issues_integration licensed feature is available' do
      let(:zentao_issue) { { 'from' => 'zentao' } }
      let(:issue_json) { { 'from' => 'backend', 'title' => 'ZenTao story' }.with_indifferent_access }

      before do
        stub_licensed_features(zentao_issues_integration: true)

        expect_next_instance_of(::Gitlab::Zentao::Query) do |query|
          allow(query).to receive(:issue).and_return(zentao_issue)
        end

        allow_next_instance_of(Integrations::ZentaoSerializers::IssueDetailSerializer) do |serializer|
          allow(serializer).to receive(:represent).with(zentao_issue, project: project).and_return(issue_json)
        end
      end

      context 'with valid request' do
        it 'renders the issue page successfully' do
          get project_integrations_zentao_issue_path(project, 'story-1')

          expect(response).to have_gitlab_http_status(:ok)
          expect(response.body).to have_css('.js-zentao-issues-show-app')
          expect(response.body).to have_title(/ZenTao story/)
        end

        it 'returns JSON response successfully' do
          get project_integrations_zentao_issue_path(project, 'story-1', format: :json)

          expect(json_response).to eq(issue_json)
        end
      end

      context 'with bad request' do
        before do
          allow_next_instance_of(Integrations::ZentaoSerializers::IssueDetailSerializer) do |serializer|
            allow(serializer).to receive(:represent).and_raise(::Gitlab::Zentao::Client::Error)
          end
        end

        it 'renders the issue page without issue data' do
          get project_integrations_zentao_issue_path(project, 'story-1')

          expect(response).to have_gitlab_http_status(:ok)
          expect(response.body).to have_css('.js-zentao-issues-show-app')
          expect(response.body).to have_no_title(/ZenTao story/)
        end

        it 'returns JSON response with error messages' do
          get project_integrations_zentao_issue_path(project, 'story-1', format: :json)

          expect(response).to have_gitlab_http_status(:bad_request)
          expect(json_response['errors']).to be_present
        end
      end

      context 'when the JSON fetched from ZenTao contains HTML' do
        let(:payload) { "<script>alert('XSS')</script>" }
        let(:issue_json) { { id: payload, title: payload, status: payload, labels: [payload] } }

        it 'escapes the HTML in issue' do
          get project_integrations_zentao_issue_path(project, 'story-1')

          expect(response).to have_gitlab_http_status(:ok)
          expect(response.body).not_to include(payload)
          expect(response.body).to include(html_escape(payload))
        end
      end
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Projects::DeploymentsController, feature_category: :deployment_management do
  let(:user) { create(:user) }
  let(:project) { create(:project, :small_repo, maintainers: user) }
  let(:environment) { create(:environment, name: 'production', project: project) }

  before do
    sign_in(user)
  end

  describe 'GET /:namespace/:project/-/environments/:environment_id/deployments' do
    it 'returns list of deployments from last 8 hours', :aggregate_failures do
      create(:deployment, :success, sha: project.repository.commit.sha, environment: environment,
        created_at: 9.hours.ago)
      create(:deployment, :success, sha: project.repository.commit.sha, environment: environment,
        created_at: 7.hours.ago)
      create(:deployment, :success, sha: project.repository.commit.sha, environment: environment)

      get project_environment_deployments_path(project, environment, after: 8.hours.ago)

      expect(response).to have_gitlab_http_status(:ok)

      expect(json_response['deployments'].count).to eq(2)
    end

    it 'returns a list with deployments information', :aggregate_failures do
      create(:deployment, :success, sha: project.repository.commit.sha, environment: environment)

      get project_environment_deployments_path(project, environment)

      expect(response).to have_gitlab_http_status(:ok)
      expect(response).to match_response_schema('deployments')
    end

    context 'when the user is not a project member' do
      let(:non_member) { create(:user) }

      before do
        sign_in(non_member)
      end

      context 'when project and metrics dashboard are public' do
        before do
          project.update!(
            visibility_level: Gitlab::VisibilityLevel::PUBLIC,
            project_feature_attributes: {
              metrics_dashboard_access_level: Gitlab::VisibilityLevel::PUBLIC
            }
          )
        end

        it 'returns a list with deployments information' do
          create(:deployment, :success, sha: project.repository.commit.sha, environment: environment)

          get project_environment_deployments_path(project, environment)

          expect(response).to have_gitlab_http_status(:ok)
        end
      end

      context 'when project and metrics dashboard are private' do
        before do
          project.update!(
            visibility_level: Gitlab::VisibilityLevel::PRIVATE,
            project_feature_attributes: {
              metrics_dashboard_access_level: Gitlab::VisibilityLevel::PRIVATE
            }
          )
        end

        it 'responds with not found' do
          create(:deployment, :success, sha: project.repository.commit.sha, environment: environment)

          get project_environment_deployments_path(project, environment)

          expect(response).to have_gitlab_http_status(:not_found)
        end
      end
    end
  end

  describe 'GET /:namespace/:project/-/environments/:environment_id/deployments/:id' do
    let(:deployment) { create(:deployment, :success, sha: project.repository.commit.sha, environment: environment) }

    subject(:send_request) do
      get project_environment_deployment_path(project, environment, deployment.iid)
    end

    context 'as maintainer' do
      it 'renders show with 200 status code', :aggregate_failures do
        send_request

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).to have_css('#js-deployment-details')
      end

      context 'when the deployment belongs to another environment' do
        let(:other_environment) { create(:environment, name: 'staging', project: project) }

        subject(:send_request) do
          get project_environment_deployment_path(project, other_environment, deployment.iid)
        end

        it 'redirects to the deployment under its own environment' do
          send_request

          expect(response).to redirect_to(project_environment_deployment_path(project, environment, deployment))
        end
      end

      context 'when the deployment does not exist' do
        subject(:send_request) do
          get project_environment_deployment_path(project, environment, non_existing_record_iid)
        end

        it 'renders a 404' do
          send_request

          expect(response).to have_gitlab_http_status(:not_found)
        end
      end
    end

    context 'when the user is not a project member' do
      let(:non_member) { create(:user) }

      before do
        sign_in(non_member)
      end

      it 'renders a 404' do
        send_request

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end
  end
end

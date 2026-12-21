# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Projects::Quality::TestCasesController, feature_category: :quality_management do
  let_it_be(:project) { create(:project) }
  let_it_be(:non_member) { create(:user) }
  let_it_be(:guest) { create(:project_member, :guest, project: project).user }
  let_it_be(:reporter) { create(:user, :with_namespace, reporter_of: project) }

  shared_examples_for 'test case action' do |selector|
    context 'with authorized user' do
      before do
        sign_in(authorized_user)
      end

      context 'when feature is available' do
        before do
          stub_licensed_features(quality_management: true)
        end

        it 'renders the page', :aggregate_failures do
          subject

          expect(response).to have_gitlab_http_status(:ok)
          expect(response.body).to have_css(selector)
        end
      end

      context 'when feature is not available' do
        before do
          stub_licensed_features(quality_management: false)
        end

        it 'returns 404' do
          subject

          expect(response).to have_gitlab_http_status(:not_found)
        end
      end
    end

    context 'with unauthorized user' do
      before do
        sign_in(unauthorized_user)
      end

      context 'when feature is available' do
        before do
          stub_licensed_features(quality_management: true)
        end

        it 'returns 404' do
          subject

          expect(response).to have_gitlab_http_status(:not_found)
        end
      end
    end

    context 'with anonymous user' do
      it 'returns 302', :aggregate_failures do
        subject

        expect(response).to have_gitlab_http_status(:found)
        expect(response).to redirect_to(new_user_session_path)
      end
    end
  end

  describe 'GET /:namespace/:project/-/quality/test_cases' do
    let_it_be(:authorized_user) { guest }
    let_it_be(:unauthorized_user) { non_member }

    subject(:perform_request) { get project_quality_test_cases_path(project) }

    it_behaves_like 'test case action', '#js-work-items'
  end

  describe 'GET /:namespace/:project/-/quality/test_cases/new' do
    let_it_be(:authorized_user) { reporter }
    let_it_be(:unauthorized_user) { guest }

    subject(:perform_request) { get new_project_quality_test_case_path(project) }

    context 'when the work_item_test_case_migration feature flag is disabled' do
      before do
        stub_feature_flags(work_item_test_case_migration: false)
      end

      it_behaves_like 'test case action', '#js-create-test-case'
    end

    context 'when the work_item_test_case_migration feature flag is enabled' do
      before do
        stub_licensed_features(quality_management: true)
        sign_in(authorized_user)
      end

      it 'redirects to the test cases list' do
        perform_request

        expect(response).to redirect_to(project_quality_test_cases_path(project))
      end

      it 'returns 404 for an unauthorized user' do
        sign_in(unauthorized_user)

        perform_request

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end
  end

  describe 'GET /:namespace/:project/-/quality/test_cases/:id' do
    let_it_be(:authorized_user) { guest }
    let_it_be(:unauthorized_user) { non_member }
    let_it_be(:test_case) { create(:quality_test_case, project: project) }

    subject(:perform_request) { get project_quality_test_case_path(project, test_case) }

    context 'when the work_item_test_case_migration feature flag is disabled' do
      before do
        stub_feature_flags(work_item_test_case_migration: false)
      end

      it_behaves_like 'test case action', '#js-issuable-app'
    end

    context 'when the work_item_test_case_migration feature flag is enabled' do
      before do
        stub_licensed_features(quality_management: true)
        sign_in(authorized_user)
      end

      it 'redirects to the work item page and keeps the query parameters' do
        get project_quality_test_case_path(project, test_case, foo: 'bar')

        expect(response).to redirect_to(project_work_item_path(project, test_case.iid, foo: 'bar'))
      end

      it 'returns 404 when the test case is not found' do
        get project_quality_test_case_path(project, non_existing_record_iid)

        expect(response).to have_gitlab_http_status(:not_found)
      end

      it 'returns 404 for an unauthorized user' do
        sign_in(unauthorized_user)

        perform_request

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'when feature is enabled and user has access' do
      before do
        stub_licensed_features(quality_management: true)
        stub_feature_flags(work_item_test_case_migration: false)
        sign_in(authorized_user)
      end

      it 'renders the test case app with the test case data', :aggregate_failures do
        perform_request

        expect(response.body).to have_css("#js-issuable-app[data-test-case-id='#{test_case.iid}']")
        expect(response.body).to have_css('#js-issuable-app[data-sidebar-options]')
      end

      context 'when test case is not found' do
        let(:test_case) { non_existing_record_id }

        it 'returns 404' do
          perform_request

          expect(response).to have_gitlab_http_status(:not_found)
        end
      end
    end
  end
end

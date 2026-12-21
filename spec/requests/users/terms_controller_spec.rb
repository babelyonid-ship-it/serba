# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Users::TermsController, feature_category: :system_access do
  include TermsHelper

  let_it_be_with_reload(:user) { create(:user) }

  let(:term) { create(:term) }

  before do
    sign_in user
  end

  describe 'GET /-/users/terms' do
    context 'when a user is signed in' do
      it 'redirects when no terms exist' do
        get terms_path

        expect(response).to redirect_to(root_path)
      end

      context 'when terms exist' do
        before do
          stub_env('IN_MEMORY_APPLICATION_SETTINGS', 'false')
          term
        end

        it 'shows terms when they exist' do
          get terms_path

          expect(response).to have_gitlab_http_status(:success)
        end

        it 'shows a message when the user already accepted the terms' do
          accept_terms(user)

          get terms_path

          expect(response.body).to include('You have already accepted the Terms of Service')
        end
      end
    end

    context 'when a user is not signed in' do
      before do
        sign_out user
      end

      context 'when terms exist' do
        before do
          stub_env('IN_MEMORY_APPLICATION_SETTINGS', 'false')
          term
        end

        it 'returns success response' do
          get terms_path

          expect(response).to have_gitlab_http_status(:success)
        end
      end

      context 'when no terms exist' do
        it 'redirects' do
          get terms_path

          expect(response).to redirect_to(root_path)
        end
      end
    end
  end

  describe 'POST /-/users/terms/:id/accept' do
    context 'when a user is signed in' do
      it 'saves that the user accepted the terms' do
        post accept_term_path(term)

        agreement = user.term_agreements.find_by(term: term)

        expect(agreement.accepted).to be(true)
      end

      it 'redirects to a path when specified' do
        post accept_term_path(term), params: { redirect: groups_path }

        expect(response).to redirect_to(groups_path)
      end

      it 'redirects to the referer when no redirect specified' do
        post accept_term_path(term), headers: { 'Referer' => "http://www.example.com#{groups_path}" }

        expect(response).to redirect_to(groups_path)
      end

      context 'when redirecting to another domain' do
        it 'is prevented when passing a redirect param' do
          post accept_term_path(term), params: { redirect: '//example.com/random/path' }

          expect(response).to redirect_to(root_path)
        end

        it 'is prevented when redirecting to the referer' do
          post accept_term_path(term), headers: { 'Referer' => 'http://example.com/and/a/path' }

          expect(response).to redirect_to(root_path)
        end
      end

      context 'when the terms are not the latest' do
        let(:older_term) { create(:term) }

        before do
          older_term
          term
        end

        it 'does not store the response and redirects to the terms page', :aggregate_failures do
          post accept_term_path(older_term, redirect: groups_path)

          expect(user.term_agreements).to be_empty
          expect(response).to redirect_to(terms_path(redirect: groups_path))
          expect(flash[:alert]).to eq(_('The Terms of Service have changed. Review the latest version.'))
        end
      end

      context 'when the terms do not exist' do
        before do
          term
        end

        it 'does not store the response and redirects to the terms page', :aggregate_failures do
          post accept_term_path(non_existing_record_id, redirect: groups_path)

          expect(user.term_agreements).to be_empty
          expect(response).to redirect_to(terms_path(redirect: groups_path))
        end
      end
    end

    context 'when a user is not signed in' do
      before do
        sign_out user
      end

      it 'redirects to login page' do
        post accept_term_path(term)

        expect(response).to redirect_to(new_user_session_path)
      end
    end
  end

  describe 'POST /-/users/terms/:id/decline' do
    context 'when a user is signed in' do
      it 'stores that the user declined the terms' do
        post decline_term_path(term)

        agreement = user.term_agreements.find_by(term: term)

        expect(agreement.accepted).to be(false)
      end

      it 'signs out the user', :aggregate_failures do
        post decline_term_path(term)

        expect(response).to redirect_to(root_path)

        get dashboard_projects_path

        expect(response).to redirect_to(new_user_session_path)
      end

      context 'when the terms are not the latest' do
        let(:older_term) { create(:term) }

        before do
          older_term
          term
        end

        it 'does not store the response or sign out the user', :aggregate_failures do
          post decline_term_path(older_term)

          expect(user.term_agreements).to be_empty
          expect(response).to redirect_to(terms_path(redirect: root_path))

          get dashboard_projects_path

          expect(response).to have_gitlab_http_status(:ok)
        end
      end
    end

    context 'when a user is not signed in' do
      before do
        sign_out user
      end

      it 'redirects to login page' do
        post decline_term_path(term)

        expect(response).to redirect_to(new_user_session_path)
      end
    end
  end
end

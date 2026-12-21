# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Terms of service enforcement', feature_category: :user_management do
  include TermsHelper

  let_it_be_with_reload(:user) { create(:user) }

  before do
    stub_feature_flags(enforce_acceptance_of_changed_terms: false)
    enforce_terms
    sign_in(user)
  end

  def respond_to_terms(accepted:)
    Users::RespondToTermsService.new(user, create(:term)).execute(accepted: accepted)
  end

  shared_examples 'the latest response decides' do
    context 'when the user declined the latest terms after accepting older ones' do
      before do
        accept_terms(user)
        travel_to(1.minute.from_now) { respond_to_terms(accepted: false) }
      end

      it 'redirects to the terms page' do
        get dashboard_projects_path

        expect(response).to redirect_to(terms_path(redirect: dashboard_projects_path))
      end
    end

    context 'when the user accepted the latest terms after declining older ones' do
      before do
        Users::RespondToTermsService.new(user, ApplicationSetting::Term.latest).execute(accepted: false)
        travel_to(1.minute.from_now) { respond_to_terms(accepted: true) }
      end

      it 'lets the user in' do
        get dashboard_projects_path

        expect(response).to have_gitlab_http_status(:ok)
      end
    end
  end

  it_behaves_like 'the latest response decides'

  context 'when read_terms_acceptance_from_term_agreements is disabled' do
    before do
      stub_feature_flags(read_terms_acceptance_from_term_agreements: false)
    end

    it_behaves_like 'the latest response decides'
  end
end

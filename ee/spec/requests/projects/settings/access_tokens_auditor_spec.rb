# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Project access tokens settings for an auditor', feature_category: :system_access do
  let_it_be(:auditor) { create(:user, :auditor) }
  let_it_be(:project) { create(:project, :in_user_namespace) }

  before do
    stub_licensed_features(auditor_user: true)
    sign_in(auditor)
  end

  # An auditor can read resource access tokens but not create them, and a
  # project in a personal namespace has no group.
  it 'renders the page without the group creation disabled alert on a project in a personal namespace',
    :aggregate_failures do
    get project_settings_access_tokens_path(project)

    expect(response).to have_gitlab_http_status(:ok)
    expect(response.body).not_to include(s_('AccessTokens|Project access token creation is disabled in this group'))
  end
end

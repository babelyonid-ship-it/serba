# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Duo automation account tokens on package registry endpoints', feature_category: :system_access do
  include HttpBasicAuthHelpers
  include_context 'with scheduled triggers available'

  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, :private, namespace: group) }
  let_it_be(:service_account) do
    create(:service_account, composite_identity_enforced: false, developer_of: project)
  end

  let_it_be(:personal_access_token) { create(:personal_access_token, user: service_account) }

  # Helm authenticates with `authenticate_with`, so the token is first validated outside the
  # finder's rescue, in `current_user`.
  subject(:download_index) do
    get api("/projects/#{project.id}/packages/helm/stable/index.yaml"),
      headers: basic_auth_header(service_account.username, personal_access_token.token)
  end

  it 'downloads with the token' do
    download_index

    expect(response).to have_gitlab_http_status(:ok)
  end

  context 'when the account backs an automation' do
    before do
      create(:ai_flow_trigger, :autonomous, project: project, autonomous_service_account: service_account)
    end

    it 'rejects the token with a 401' do
      download_index

      expect(response).to have_gitlab_http_status(:unauthorized)
    end
  end
end

# frozen_string_literal: true

# Group-scope (EE, epics-licensed) variant of a work item development-widget sub-endpoint. Group-level
# items have no project-scoped development data, so an empty array is expected, but authorization and
# the epics license are still enforced.
RSpec.shared_examples 'a group-level work item development feature endpoint returning empty' do
  it 'returns an empty array for the group-level work item', :aggregate_failures do
    get api(api_request_path, user)

    expect(response).to have_gitlab_http_status(:ok)
    expect(json_response).to eq([])
    # Cursor headers are only sent when there is a page to move to.
    expect(response.headers).not_to include('X-Total', 'X-Next-Cursor', 'X-Prev-Cursor')
  end

  it_behaves_like 'authorizing granular token permissions', :read_work_item do
    let(:boundary_object) { group }
    let(:request) do
      get api(api_request_path, personal_access_token: pat)
    end
  end

  context 'without the epics license' do
    before do
      stub_licensed_features(epics: false)
    end

    it 'returns 404 when the parent is not readable' do
      get api(api_request_path, user)

      expect(response).to have_gitlab_http_status(:not_found)
    end
  end
end

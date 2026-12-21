# frozen_string_literal: true

# @note search_paginator_params reads declared_params[:search], so whether an endpoint drops the
#   count depends on whether its route declares the param, not on the helper. Include this once
#   per endpoint that uses :collection_params.
RSpec.shared_examples 'omits total count headers for a search' do
  it 'omits them for a search' do
    get api(search_count_path, search_count_user), params: { search: search_count_term }

    expect(response).to have_gitlab_http_status(:ok)
    expect(response.headers['X-Total']).to be_nil
    expect(response.headers['X-Total-Pages']).to be_nil
    expect(response.headers['Link']).to include('rel="first"')
    expect(response.headers['Link']).not_to include('rel="last"')
  end

  it 'keeps them when the request carries no search term' do
    get api(search_count_path, search_count_user)

    expect(response).to have_gitlab_http_status(:ok)
    expect(response.headers['X-Total']).to be_present
  end

  context 'when projects_api_skip_search_count is disabled' do
    before do
      stub_feature_flags(projects_api_skip_search_count: false)
    end

    it 'keeps them for a search' do
      get api(search_count_path, search_count_user), params: { search: search_count_term }

      expect(response).to have_gitlab_http_status(:ok)
      expect(response.headers['X-Total']).to be_present
    end
  end
end

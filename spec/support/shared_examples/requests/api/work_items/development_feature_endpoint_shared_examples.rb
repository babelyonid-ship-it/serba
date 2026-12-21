# frozen_string_literal: true

# Invariant behaviour of the work item development-widget sub-endpoints (closing_merge_requests, ...).
# `api_request_path` must contain "/<work_item.iid>/" and `expected_total` must be at least 2.
# `n_plus_one_threshold` is 0 for light entities, 3 for heavy ones such as MergeRequestBasic.
RSpec.shared_examples 'a work item development feature endpoint' do
  it 'returns 404 when the work item does not exist' do
    get api(work_item_path_with_iid(api_request_path, from: work_item.iid), user)

    expect(response).to have_gitlab_http_status(:not_found)
  end

  it 'returns not_found when the work_item_rest_api feature flag is disabled' do
    stub_feature_flags(work_item_rest_api: false)

    get api(api_request_path, user)

    expect(response).to have_gitlab_http_status(:not_found)
  end

  # Not every development entity exposes `id`, so this walks by size rather than reusing
  # 'a work item endpoint paginated by cursor'.
  it 'pages by cursor and emits no offset headers', :aggregate_failures do
    page_size = expected_total - 1

    get api(api_request_path, user), params: { per_page: page_size }

    expect(response).to have_gitlab_http_status(:ok)
    expect(json_response.size).to eq(page_size)
    expect(response.headers['X-Next-Cursor']).to be_present
    expect(response.headers['Link']).to include(%(cursor=#{CGI.escape(response.headers['X-Next-Cursor'])}),
      'rel="next"')
    expect(response.headers).not_to include('X-Total', 'X-Total-Pages', 'X-Page', 'X-Next-Page', 'X-Prev-Page',
      'X-Per-Page')

    get api(api_request_path, user), params: { per_page: page_size, cursor: response.headers['X-Next-Cursor'] }

    expect(response).to have_gitlab_http_status(:ok)
    expect(json_response.size).to eq(1)
    expect(response.headers['X-Next-Cursor']).to be_nil
    expect(response.headers['X-Prev-Cursor']).to be_present
    expect(response.headers['Link']).to be_nil
  end

  it 'ignores the page parameter' do
    get api(api_request_path, user), params: { per_page: expected_total, page: 2 }

    expect(response).to have_gitlab_http_status(:ok)
    expect(json_response.size).to eq(expected_total)
  end

  it 'returns 400 when the cursor is past the paging limit' do
    get api(api_request_path, user), params: { cursor: Base64.urlsafe_encode64({ offset: 10_001 }.to_json) }

    expect(response).to have_gitlab_http_status(:bad_request)
    expect(json_response['error']).to eq('cursor is past the paging limit')
  end

  it_behaves_like 'a work item endpoint guarding cursor pagination params'

  # Mirrors spec/requests/api/merge_requests_spec.rb: :use_sql_query_cache collapses repeated
  # identical queries and the per-spec `n_plus_one_threshold` absorbs the entity's irreducible
  # per-record queries, so a real N+1 (linear growth) still trips the limit.
  it 'avoids N+1 queries as the collection grows', :request_store, :use_sql_query_cache, :aggregate_failures do
    # Warm up so first-request lazy writes (e.g. Users::ActivityService) do not skew the baseline.
    get api(api_request_path, user)

    control = ActiveRecord::QueryRecorder.new(skip_cached: false) do
      get api(api_request_path, user)
    end

    # The including spec's `add_development_feature_record` must create one more record that
    # `user` can see, so the next request returns a bigger collection.
    add_development_feature_record

    expect { get api(api_request_path, user) }
      .not_to exceed_query_limit(control).allow_skip_cache_inconsistency.with_threshold(n_plus_one_threshold)
    expect(response).to have_gitlab_http_status(:ok)
  end
end

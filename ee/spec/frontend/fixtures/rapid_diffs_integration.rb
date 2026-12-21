# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Rapid Diffs merge request Integration (fixtures)', type: :request, feature_category: :code_review_workflow do
  include JavaScriptFixturesHelpers

  let_it_be(:project) { create(:project, :repository) }
  let_it_be(:user) { create(:user, :with_namespace, maintainer_of: project) }
  # `improve/awesome...markdown` changes 7 files: the page renders the first 5, the stream the rest.
  let_it_be(:merge_request) { create(:merge_request, :rebased, source_project: project) }

  let(:app_data) do
    get diffs_project_merge_request_path(project, merge_request)

    Gitlab::Json::SafeParser.parse(Nokogiri::HTML(integration_session.response.body).at_css('[data-rapid-diffs]')['data-app-data'])
  end

  before do
    sign_in(user)
  end

  it 'rapid_diffs/integration/merge_request_diffs_page.html' do
    get diffs_project_merge_request_path(project, merge_request)

    expect(response).to have_gitlab_http_status(:ok)
    expect(response.body).to include('id="js-vue-mr-discussions"', 'data-stream-remaining-diffs')
    expect(response.body.scan('<diff-file ').size).to eq(5)
  end

  it 'rapid_diffs/integration/diff_files_metadata.json' do
    get app_data['diff_files_endpoint']

    expect(response).to have_gitlab_http_status(:ok)
    expect(json_response['diff_files'].size).to eq(7)
  end

  it 'rapid_diffs/integration/drafts.json' do
    get project_merge_request_drafts_path(project, merge_request, format: :json)

    expect(response).to have_gitlab_http_status(:ok)
  end

  # Recorded as is: the fixture helper reparses HTML responses, which would rewrite the stream.
  describe 'diffs stream' do
    let(:response) do
      get app_data['diffs_stream_url']

      integration_session.response.body
    end

    it 'rapid_diffs/integration/diffs_stream.html' do
      expect(response.scan('<diff-file ').size).to eq(2)
    end
  end
end

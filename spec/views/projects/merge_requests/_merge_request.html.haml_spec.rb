# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'projects/merge_requests/_merge_request.html.haml', feature_category: :code_review_workflow do
  let(:render_for) do
    ->(merge_request, user) do
      allow(view).to receive(:current_user).and_return(user)
      merge_requests = MergeRequest.id_in(merge_request.id).limit(1)
      assign(:issuable_meta_data, Gitlab::IssuableMetadata.new(user, merge_requests).data)

      render partial: 'projects/merge_requests/merge_request', locals: { merge_request: merge_request }

      rendered
    end
  end

  it_behaves_like 'renders the issuable milestone only when readable #security', :merge_request, :source_project
end

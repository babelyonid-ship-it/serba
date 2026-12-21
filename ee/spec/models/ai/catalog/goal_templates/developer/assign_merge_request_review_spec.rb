# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::GoalTemplates::Developer::AssignMergeRequestReview,
  feature_category: :duo_agent_platform do
  let(:merge_request) { build_stubbed(:merge_request) }

  let(:resource_url) { Gitlab::UrlBuilder.build(merge_request) }
  let(:params) { { triggered_by_username: 'alice' } }

  subject(:parts) do
    Ai::Catalog::GoalTemplates::Developer.parts(
      event_type: :assign_reviewer, resource: merge_request, user_input: merge_request.iid.to_s, params: params
    )
  end

  it 'has the request as the goal' do
    expect(parts[:goal]).to eq("@alice requested your review on a merge request: #{resource_url}")
  end

  it 'has the instructions as the client context' do
    expect(parts[:client_context]).to eq(<<~CONTEXT.strip)
      Fetch the merge request details and its diffs. Review the code changes thoroughly — check for correctness, potential bugs, readability, and adherence to the project's coding conventions. Read relevant existing code for context where needed.

      Leave your review as comments on the merge request, highlighting any issues found and suggesting improvements. Where appropriate, use GitLab suggestion blocks (```suggestion) in line comments so the author can apply fixes directly. If the changes look good, leave a comment summarizing your review — do not approve the merge request.

      When you have finished your review, @mention @alice in a comment to notify them that your review is complete.
    CONTEXT
  end

  it 'puts the instructions before the request for a session that reads one goal' do
    expect(Ai::Catalog::GoalTemplates::Base.collapse(**parts))
      .to eq("<context>\n#{parts[:client_context]}\n</context>\n\n#{parts[:goal]}")
  end
end

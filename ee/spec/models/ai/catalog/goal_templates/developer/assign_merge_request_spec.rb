# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::GoalTemplates::Developer::AssignMergeRequest, feature_category: :duo_agent_platform do
  let(:merge_request) { build_stubbed(:merge_request) }

  let(:resource_url) { Gitlab::UrlBuilder.build(merge_request) }
  let(:params) { { triggered_by_username: 'alice' } }

  subject(:parts) do
    Ai::Catalog::GoalTemplates::Developer.parts(
      event_type: :assign, resource: merge_request, user_input: merge_request.iid.to_s, params: params
    )
  end

  it 'has the request as the goal' do
    expect(parts[:goal]).to eq("@alice assigned you to a merge request: #{resource_url}")
  end

  it 'has the instructions as the client context' do
    expect(parts[:client_context]).to eq(<<~CONTEXT.strip)
      Fetch the merge request details, its diffs, pipeline status, and any review comments or discussions. Understand the current state of the merge request and determine what action is needed — this could be fixing failing pipelines, addressing review feedback, resolving discussions, or continuing implementation work.

      If the required action is not clear from the context, leave a comment asking for clarification on what is expected.

      When you have completed your work, @mention @alice in a comment to notify them.
    CONTEXT
  end

  it 'puts the instructions before the request for a session that reads one goal' do
    expect(Ai::Catalog::GoalTemplates::Base.collapse(**parts))
      .to eq("<context>\n#{parts[:client_context]}\n</context>\n\n#{parts[:goal]}")
  end
end

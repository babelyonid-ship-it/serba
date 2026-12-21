# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ::API::Entities::MergeRequestBasic, feature_category: :code_review_workflow do
  let_it_be(:user) { create(:user) }
  let_it_be_with_refind(:merge_request) { create(:merge_request) }
  let_it_be(:labels) { create_list(:label, 3, project: merge_request.target_project) }
  let_it_be(:merge_requests) do
    create_list(:labeled_merge_request, 10, :unique_branches,
      labels: labels, source_project: merge_request.target_project)
  end

  let(:entity) { described_class.new(merge_request) }

  # This mimics the behavior of the `Grape::Entity` serializer
  def present(obj)
    described_class.new(obj).presented
  end

  subject(:json) { entity.as_json }

  it 'includes expected fields' do
    expected_fields = %i[
      merged_by merge_user merged_at closed_by closed_at target_branch user_notes_count upvotes downvotes
      author assignees assignee reviewers source_project_id target_project_id labels draft work_in_progress
      milestone merge_when_pipeline_succeeds merge_status detailed_merge_status merge_after sha merge_commit_sha
      squash_commit_sha discussion_locked should_remove_source_branch force_remove_source_branch prepared_at
      reference references web_url time_stats squash task_completion_status has_conflicts blocking_discussions_resolved
      imported imported_from
    ]

    is_expected.to include(*expected_fields)
  end

  describe 'detailed_merge_status' do
    it 'does not let the checks read batched branch heads by default' do
      expect(MergeRequests::Mergeability::DetailedMergeStatusService).to receive(:new)
        .with(merge_request: merge_request, batched_branch_heads: nil).and_call_original

      json
    end

    it 'passes the batched_branch_heads option to the checks' do
      expect(MergeRequests::Mergeability::DetailedMergeStatusService).to receive(:new)
        .with(merge_request: merge_request, batched_branch_heads: true).and_call_original

      described_class.new(merge_request, batched_branch_heads: true).as_json
    end
  end

  context "with :with_api_entity_associations scope" do
    let(:scope) { MergeRequest.with_api_entity_associations }

    it "avoids N+1 queries", :clean_gitlab_redis_cache do
      query = scope.find(merge_request.id)

      control = ActiveRecord::QueryRecorder.new do
        present(query).to_json
      end

      # stub the `head_commit_sha` as it will trigger a
      # backward compatibility query that is out-of-scope
      # for this test whenever it is `nil`
      allow_next_found_instance_of(MergeRequestDiff) do |diff|
        allow(diff).to receive(:head_commit_sha).and_return(Gitlab::Git::SHA1_BLANK_SHA)
      end

      query = scope.all
      batch = ActiveRecord::QueryRecorder.new do
        entities = query.map { |record| present(record) }

        entities.to_json
      end

      expect(batch.count).to be <= control.count * query.count
    end
  end

  describe 'reviewers' do
    before do
      merge_request.reviewers = [user]
    end

    it 'includes assigned reviewers' do
      result = Gitlab::Json::SafeParser.parse(present(merge_request).to_json)

      expect(result['reviewers'][0]['username']).to eq user.username
    end
  end

  describe 'squash' do
    subject { json[:squash] }

    before do
      merge_request.target_project.project_setting.update!(squash_option: :never)
      merge_request.update!(squash: true)
    end

    it { is_expected.to be(true) }
  end

  describe 'squash_on_merge' do
    subject { json[:squash_on_merge] }

    before do
      merge_request.target_project.project_setting.update!(squash_option: :never)
      merge_request.update!(squash: true)
    end

    it { is_expected.to be(false) }
  end

  describe 'milestone' do
    let(:represent) { ->(merge_request, user) { described_class.new(merge_request, current_user: user).as_json } }

    it_behaves_like 'exposes the issuable milestone only when readable #security', :merge_request, :source_project
  end

  describe 'merged_at' do
    let!(:merged_merge_request) do
      create(:merge_request, :merged,
        source_project: merge_request.target_project,
        target_project: merge_request.target_project,
        author: user)
    end

    let!(:merged_event) do
      create(:event, :merged, created_at: 2.days.ago,
        project: merged_merge_request.target_project,
        target: merged_merge_request, author: user)
    end

    before do
      MergeRequest::Metrics.where(merge_request_id: merged_merge_request.id).delete_all
    end

    it 'is null by default' do
      expect(described_class.new(merged_merge_request).as_json[:merged_at]).to be_nil
    end

    context 'when the fallback is enabled' do
      subject(:merged_at) do
        described_class.new(merged_merge_request, include_merged_at_fallback: true).as_json[:merged_at]
      end

      it 'returns the merge event time' do
        expect(merged_at).to be_like_time(merged_event.created_at)
      end
    end
  end
end

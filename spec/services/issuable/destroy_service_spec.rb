# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Issuable::DestroyService, feature_category: :team_planning do
  let_it_be(:user, freeze: false) { create(:user) }
  let_it_be(:group, freeze: false) { create(:group, :public) }
  let_it_be(:project, freeze: false) { create(:project, :public, group: group) }

  subject(:service) { described_class.new(container: project, current_user: user) }

  describe '#execute' do
    context 'when issuable is a merge request' do
      let!(:merge_request) do
        create(:merge_request, :skip_diff_creation,
          target_project: project, source_project: project, author: user, assignees: [user])
      end

      it 'destroys the merge request' do
        expect { service.execute(merge_request) }.to change { project.merge_requests.count }.by(-1)
      end

      it 'updates open merge requests count cache' do
        expect_next_instance_of(Projects::OpenMergeRequestsCountService) do |count_service|
          expect(count_service).to receive(:delete_cache)
        end

        service.execute(merge_request)
      end

      it 'invalidates the merge request caches for the MR assignee' do
        expect(user).to receive(:invalidate_cache_counts).once
        service.execute(merge_request)
      end

      it_behaves_like 'service deleting todos' do
        let(:issuable) { merge_request }
      end

      it_behaves_like 'service deleting label links' do
        let(:issuable) { merge_request }
      end

      context 'when the merge request has associated pipelines' do
        let!(:pipeline) { create(:ci_pipeline, project: project, merge_request: merge_request) }

        it 'destroys the associated pipelines' do
          expect { service.execute(merge_request) }.to change { project.all_pipelines.count }.by(-1)
        end
      end

      context 'with externally stored merge request diffs' do
        let!(:regular_diff) { create(:merge_request_diff, :external, merge_request: merge_request) }
        let!(:merge_head_diff) { create(:merge_request_diff, :external, :merge_head, merge_request: merge_request) }

        it 'destroys the merge request and removes the external diff files', :sidekiq_inline, :aggregate_failures do
          expect(regular_diff.external_diff.file).to be_exists
          expect(merge_head_diff.external_diff.file).to be_exists

          service.execute(merge_request)

          expect(MergeRequest.exists?(merge_request.id)).to be(false)
          expect(regular_diff.external_diff.file).not_to be_exists
          expect(merge_head_diff.external_diff.file).not_to be_exists
        end

        it 'deletes the diff rows in bulk without destroying each diff' do
          recorder = ActiveRecord::QueryRecorder.new { service.execute(merge_request) }

          expect(recorder.log.grep(/DELETE FROM "merge_request_diffs"/)).to be_empty
        end

        context 'when destroy_external_diffs_on_delete is disabled' do
          before do
            stub_feature_flags(destroy_external_diffs_on_delete: false)
          end

          it 'keeps the external diff files', :sidekiq_inline, :aggregate_failures do
            service.execute(merge_request)

            expect(MergeRequest.exists?(merge_request.id)).to be(false)
            expect(regular_diff.external_diff.file).to be_exists
          end
        end

        context 'when the merge request cannot be destroyed' do
          before do
            allow(merge_request).to receive(:destroy).and_return(false)
          end

          it 'does not remove the external diff files' do
            expect(MergeRequests::DeleteExternalDiffFilesWorker).not_to receive(:bulk_perform_async)

            service.execute(merge_request)
          end
        end
      end

      context 'when the merge request is in a milestone', :use_clean_rails_memory_store_caching do
        let(:milestone) { create(:milestone, project: project) }
        let!(:merge_request) do
          create(:merge_request, :skip_diff_creation,
            target_project: project, source_project: project, author: user, milestone: milestone)
        end

        it 'refreshes the merge request count of the milestone', :aggregate_failures do
          expect(Milestones::MergeRequestsCountService.new(milestone).count).to eq(1)

          service.execute(merge_request.reload)

          expect(Milestones::MergeRequestsCountService.new(milestone).count).to eq(0)
        end
      end
    end
  end
end

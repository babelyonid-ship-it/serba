# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DuoWorkflows::CodeReview::ResetReviewService, feature_category: :dap_code_review do
  using RSpec::Parameterized::TableSyntax

  let_it_be(:duo_code_review_bot) { create(:user, :duo_code_review_bot) }
  let_it_be(:project) { create(:project) }
  let_it_be(:merge_request) { create(:merge_request, source_project: project, target_project: project) }

  let(:error_message) { ::Gitlab::Duo::CodeReview::Messages.timeout_error }
  let(:reviewer_state) { 'review_started' }

  subject(:execute) { described_class.execute(merge_request, error_message: error_message) }

  before do
    if reviewer_state
      merge_request.merge_request_reviewers.create!(reviewer: duo_code_review_bot, state: reviewer_state)
    end
  end

  describe '#execute' do
    it 'returns a success response' do
      expect(execute).to be_success
    end

    context 'when the review bot is not a reviewer' do
      let(:reviewer_state) { nil }

      it 'does not treat the review as submitted' do
        expect(execute).to be_success
      end
    end

    context 'when the review bot has already submitted its review' do
      where(:reviewer_state) { %w[reviewed approved requested_changes review_failed unapproved] }

      with_them do
        let!(:progress_note) do
          ::SystemNotes::MergeRequestsService.new(
            noteable: merge_request,
            container: project,
            author: duo_code_review_bot
          ).duo_code_review_started
        end

        it 'leaves the review alone and returns an error', :aggregate_failures do
          expect(MergeRequests::UpdateReviewerStateService).not_to receive(:new)
          expect(Notes::CreateService).not_to receive(:new)

          expect(execute).to be_error
          expect(execute.reason).to eq(:review_already_submitted)
          expect(Note.exists?(progress_note.id)).to be(true)
        end
      end
    end

    context 'when the review was canceled' do
      let(:reviewer_state) { 'unreviewed' }

      it 'leaves the review bot unreviewed and returns an error', :aggregate_failures do
        expect(Notes::CreateService).not_to receive(:new)

        expect(execute).to be_error
        expect(execute.reason).to eq(:review_not_in_progress)
        expect(merge_request.merge_request_reviewers.find_by(reviewer: duo_code_review_bot).state).to eq('unreviewed')
      end
    end

    context 'when the merge request has a progress note' do
      let!(:progress_note) do
        ::SystemNotes::MergeRequestsService.new(
          noteable: merge_request,
          container: project,
          author: duo_code_review_bot
        ).duo_code_review_started
      end

      it 'posts the error comment as the review bot', :aggregate_failures do
        execute

        error_note = merge_request.notes.non_diff_notes.find_by(system: false)
        expect(error_note.note).to eq(error_message)
        expect(error_note.author).to eq(duo_code_review_bot)
      end

      it 'creates a review submitted todo for the merge request author' do
        expect { execute }.to change {
          Todo.where(user: merge_request.author, target: merge_request, action: Todo::REVIEW_SUBMITTED).count
        }.by(1)
      end

      it 'sets the review bot state to review_failed' do
        expect { execute }
          .to change { merge_request.merge_request_reviewers.find_by(reviewer: duo_code_review_bot).state }
          .from('review_started').to('review_failed')
      end

      it 'deletes the progress note' do
        expect { execute }.to change { Note.exists?(progress_note.id) }.from(true).to(false)
      end

      it 'posts the error comment before it updates the state and deletes the progress note' do
        call_order = []

        allow(Notes::CreateService).to receive(:new).and_wrap_original do |method, *args, **kwargs|
          call_order << :post_error_comment
          method.call(*args, **kwargs)
        end

        allow_next_instance_of(MergeRequests::UpdateReviewerStateService) do |service|
          allow(service).to receive(:execute).and_wrap_original do |method, *args|
            call_order << :update_state
            method.call(*args)
          end
        end

        allow(merge_request).to receive(:duo_code_review_progress_note).and_return(progress_note)
        allow(progress_note).to receive(:destroy).and_wrap_original do |method|
          call_order << :delete_progress_note
          method.call
        end

        execute

        expect(call_order).to eq([:post_error_comment, :update_state, :delete_progress_note])
      end

      context 'when the review bot was requested again while the review ran' do
        let(:reviewer_state) { 'unreviewed' }

        it 'posts the error comment and sets the review bot state to review_failed', :aggregate_failures do
          expect { execute }.to change { merge_request.notes.non_diff_notes.where(system: false).count }.by(1)

          expect(execute).to be_success
          expect(merge_request.merge_request_reviewers.find_by(reviewer: duo_code_review_bot).state)
            .to eq('review_failed')
        end
      end
    end

    context 'when the merge request has no progress note' do
      it 'does not post an error comment' do
        expect(Notes::CreateService).not_to receive(:new)

        execute
      end

      it 'sets the review bot state to review_failed' do
        expect { execute }
          .to change { merge_request.merge_request_reviewers.find_by(reviewer: duo_code_review_bot).state }
          .from('review_started').to('review_failed')
      end
    end
  end
end

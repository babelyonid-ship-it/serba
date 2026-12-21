# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequest::Metrics, feature_category: :code_review_workflow do
  subject(:metrics) { described_class.new }

  describe '#review_start_at' do
    it 'is the earliest date from first_comment_at, first_approved_at or first_reassigned_at' do
      metrics.first_approved_at = 1.hour.ago
      metrics.first_comment_at = 1.day.ago
      metrics.first_reassigned_at = 1.week.ago

      expect(metrics.review_start_at).to be_like_time(1.week.ago)
    end

    context 'when all review start candidates are nil' do
      it 'is nil' do
        expect(metrics.review_start_at).to be_nil
      end
    end

    context 'when one of review start candidates is nil' do
      it 'is earliest date from non-nil values' do
        metrics.first_approved_at = 1.day.ago
        metrics.first_reassigned_at = 1.hour.ago

        expect(metrics.review_start_at).to be_like_time(1.day.ago)
      end
    end
  end

  describe '#review_end_at' do
    context 'when MR is merged' do
      before do
        metrics.merged_at = 1.day.ago
      end

      it 'is merged_at' do
        expect(metrics.review_end_at).to be_like_time(1.day.ago)
      end
    end

    context 'when MR is not merged' do
      it 'is Time.current' do
        expect(metrics.review_end_at).to be_like_time(Time.current)
      end
    end
  end

  describe '#review_time' do
    it 'is nil if there is no review_start_at' do
      expect(metrics.review_time).to be_nil
    end

    it 'is review_end_at - review_start_at' do
      metrics.merged_at = 1.day.ago
      metrics.first_comment_at = 1.week.ago

      expect(metrics.review_time).to be_like_time(6.days)
    end
  end
end

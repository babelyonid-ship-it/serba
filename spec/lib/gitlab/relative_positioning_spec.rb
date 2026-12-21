# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::RelativePositioning, feature_category: :team_planning do
  describe 'BUCKETS' do
    let(:buckets) { described_class::BUCKETS }

    it 'splits +/-(2**53 - 1) into three contiguous, equal buckets' do
      expect(buckets.first.begin).to eq(-((2**53) - 1))
      expect(buckets.last.end).to eq((2**53) - 1)
      expect(buckets.map(&:size).uniq).to eq([described_class::BUCKET_SIZE])
      expect(buckets.each_cons(2).map { |a, b| b.begin - a.end }).to eq([1, 1])
    end

    it 'uses the middle bucket, centred on zero, as the active one' do
      active = described_class::ACTIVE_BUCKET

      expect(active).to eq(buckets[1])
      expect(active.begin).to eq(-active.end)
    end
  end

  describe '.parse_move_between_ids' do
    using RSpec::Parameterized::TableSyntax

    where(:before_id, :after_id, :expected) do
      5    | 10   | [5, 10]
      5    | nil  | [5, nil]
      nil  | 10   | [nil, 10]
      '5'  | '10' | [5, 10]
      0    | 10   | [nil, 10]
      -1   | 10   | [nil, 10]
      nil  | nil  | nil
      0    | 0    | nil
    end

    with_them do
      it { expect(described_class.parse_move_between_ids(before_id, after_id)).to eq(expected) }
    end
  end
end

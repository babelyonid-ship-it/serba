# frozen_string_literal: true

require 'spec_helper'

# The unit spec covers arrays. This one uses a real paginated relation of the shape the
# call sites pass in (`Gitlab::SearchResults#objects` -> `.page(n).per(m).without_count`),
# because the query cost of `blank?` is the whole reason this module exists.
RSpec.describe Search::ZeroResultSignal, feature_category: :global_search do
  describe '.properties' do
    let_it_be(:projects) { create_list(:project, 2, :public) }

    let(:relation) { Project.public_only.page(1).per(20).without_count }

    it 'issues no COUNT query' do
      queries = ActiveRecord::QueryRecorder.new { described_class.properties(relation) }

      # Anchored on the function call: a plain SELECT of projects.* legitimately mentions
      # columns such as `star_count`, so a bare /count/i matches the query we do want.
      expect(queries.log.grep(/COUNT\(/i)).to be_empty
    end

    it 'costs one query on an unloaded relation - the page load the caller needs anyway' do
      queries = ActiveRecord::QueryRecorder.new { described_class.properties(relation) }

      expect(queries.count).to eq(1)
      expect(relation).to be_loaded
    end

    it 'costs nothing once the caller has already loaded the page' do
      relation.load

      queries = ActiveRecord::QueryRecorder.new { described_class.properties(relation) }

      expect(queries.count).to eq(0)
    end

    it 'adds no query beyond the page load the caller performs' do
      caller_only = ActiveRecord::QueryRecorder.new { relation.to_a }

      fresh = Project.public_only.page(1).per(20).without_count
      with_signal = ActiveRecord::QueryRecorder.new do
        described_class.properties(fresh)
        fresh.to_a
      end

      expect(with_signal.count).to eq(caller_only.count)
    end

    it 'reports a populated page as a non-zero-result search' do
      expect(described_class.properties(relation)).to eq({ zero_result: 0 })
    end

    it 'reports an empty page as a zero-result search' do
      empty = Project.where(id: non_existing_record_id).page(1).per(20).without_count

      expect(described_class.properties(empty)).to eq({ zero_result: 1 })
    end

    it 'omits the signal past the first page without loading anything' do
      queries = ActiveRecord::QueryRecorder.new do
        expect(described_class.properties(relation, page: 2)).to eq({})
      end

      expect(queries.count).to eq(0)
      expect(relation).not_to be_loaded
    end
  end
end

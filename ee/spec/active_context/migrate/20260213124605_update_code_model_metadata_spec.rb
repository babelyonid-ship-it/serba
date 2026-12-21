# frozen_string_literal: true

require 'spec_helper'
require File.expand_path('ee/active_context/migrate/20260213124605_update_code_model_metadata.rb')

RSpec.describe UpdateCodeModelMetadata, :aggregate_failures, feature_category: :semantic_code_search do
  let_it_be(:collection) { create(:ai_active_context_collection, :code_collection) }

  let(:expected_model_metadata) do
    { model_ref: 'text_embedding_005_vertex', field: 'embeddings_v1', model_type: 'gitlab_managed' }
  end

  subject(:migrate) { described_class.new.migrate! }

  it 'sets current_indexing_embedding_model on the collection' do
    expect { migrate }.to change {
      collection.reload.current_indexing_embedding_model
    }.from(nil).to(expected_model_metadata)
  end

  it 'sets search_embedding_model on the collection' do
    expect { migrate }.to change {
      collection.reload.search_embedding_model
    }.from(nil).to(expected_model_metadata)
  end

  describe '#skip?' do
    it 'checks the presence of the self-hosted AIGW url' do
      migration = described_class.new

      allow(::Gitlab::AiGateway).to receive(:has_self_hosted_ai_gateway?).and_return(false)
      expect(migration.skip?).to be(false)

      allow(::Gitlab::AiGateway).to receive(:has_self_hosted_ai_gateway?).and_return(true)
      expect(migration.skip?).to be(true)
    end
  end
end

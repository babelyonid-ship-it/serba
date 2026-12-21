# frozen_string_literal: true

require 'spec_helper'
require File.expand_path('ee/active_context/migrate/20261215000000_ensure_code_embedding_model_type.rb')

RSpec.describe EnsureCodeEmbeddingModelType, :aggregate_failures, feature_category: :semantic_code_search do
  let(:collection) { create(:ai_active_context_collection, :code_collection) }

  subject(:migrate) { described_class.new.migrate! }

  context 'when model_type is missing' do
    let(:model) { { model_ref: 'text_embedding_005_vertex', field: 'embeddings_v1' } }
    let(:expected_model) { model.merge(model_type: 'gitlab_managed').stringify_keys }

    before do
      collection.update_metadata!(
        current_indexing_embedding_model: model,
        next_indexing_embedding_model: model,
        search_embedding_model: model
      )
    end

    it 'sets model_type to gitlab_managed' do
      migrate

      collection.reload
      expect(collection.current_indexing_embedding_model).to eq(expected_model)
      expect(collection.next_indexing_embedding_model).to eq(expected_model)
      expect(collection.search_embedding_model).to eq(expected_model)
    end
  end

  context 'when model_type is already set' do
    let(:model) { { model_ref: '1', field: 'embeddings_v1', model_type: 'self_hosted' } }

    before do
      collection.update_metadata!(current_indexing_embedding_model: model, search_embedding_model: model)
    end

    it 'does not change the metadata' do
      expect { migrate }.not_to change { collection.reload.metadata }
    end
  end

  context 'when there is no embedding model metadata' do
    before do
      collection
    end

    it 'does not change the metadata' do
      expect { migrate }.not_to change { collection.reload.metadata }
    end
  end
end

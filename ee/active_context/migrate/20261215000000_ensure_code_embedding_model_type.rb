# frozen_string_literal: true

class EnsureCodeEmbeddingModelType < ActiveContext::Migration[1.0]
  milestone '19.8'

  EMBEDDING_MODEL_KEYS = %w[
    current_indexing_embedding_model
    next_indexing_embedding_model
    search_embedding_model
  ].freeze

  def migrate!
    collection_record = collection.collection_record

    updates = EMBEDDING_MODEL_KEYS.each_with_object({}) do |key, result|
      model = collection_record.public_send(key) # rubocop:disable GitlabSecurity/PublicSend -- fixed list of reader methods
      next if model.blank? || model[:model_type].present?

      result[key] = model.merge('model_type' => 'gitlab_managed')
    end

    return if updates.empty?

    collection_record.update_metadata!(updates)
  end

  def collection
    Ai::ActiveContext::Collections::Code
  end
end

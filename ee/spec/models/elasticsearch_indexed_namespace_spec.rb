# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ElasticsearchIndexedNamespace, :saas, feature_category: :global_search do
  before do
    stub_ee_application_setting(elasticsearch_indexing: true)
  end

  it_behaves_like 'an elasticsearch indexed container' do
    let_it_be(:namespace) { create(:namespace) }

    let(:container) { :elasticsearch_indexed_namespace }
    let(:container_attributes) { { namespace: namespace } }

    let(:required_attribute) { :namespace_id }

    def index_action
      expect(ElasticNamespaceIndexerWorker).to receive(:perform_async).with(subject.namespace_id, 'index')
    end

    def delete_action
      expect(ElasticNamespaceIndexerWorker).to receive(:perform_async).with(subject.namespace_id, 'delete')
    end
  end
end

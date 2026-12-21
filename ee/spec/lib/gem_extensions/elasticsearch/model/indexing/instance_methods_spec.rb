# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GemExtensions::Elasticsearch::Model::Indexing::InstanceMethods,
  feature_category: :global_search do
  describe '#index_document' do
    let_it_be(:project) { create(:project) }

    it 'overrides _id' do
      proxy = Elastic::Latest::ProjectInstanceProxy.new(project)

      expect(proxy.client).to receive(:index).with(
        {
          index: 'gitlab-test',
          id: "project_#{project.id}",
          body: proxy.as_indexed_json
        }
      )

      proxy.index_document
    end
  end

  describe '#update_document' do
    let_it_be(:project) { create(:project) }

    let(:proxy) { Elastic::Latest::ProjectInstanceProxy.new(project) }

    context 'when there are changed attributes' do
      it 'updates only the changed indexed attributes' do
        proxy.instance_variable_set(:@__changed_model_attributes, { 'name' => ['old', project.name] })

        expect(proxy.client).to receive(:update).with(
          {
            index: 'gitlab-test',
            id: "project_#{project.id}",
            body: { doc: { 'name' => project.name } },
            refresh: true
          }
        )

        proxy.update_document(refresh: true)
      end

      it 'does not update when none of the changed attributes are indexed' do
        proxy.instance_variable_set(:@__changed_model_attributes, { 'not_indexed' => %w[a b] })

        expect(proxy.client).not_to receive(:update)

        proxy.update_document
      end
    end

    context 'when there are no changed attributes' do
      it 'indexes the whole document' do
        expect(proxy.client).to receive(:index).with(
          {
            index: 'gitlab-test',
            id: "project_#{project.id}",
            body: proxy.as_indexed_json
          }
        )

        proxy.update_document
      end
    end
  end
end

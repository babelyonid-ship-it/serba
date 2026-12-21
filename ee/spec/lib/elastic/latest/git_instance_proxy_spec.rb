# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Elastic::Latest::GitInstanceProxy, feature_category: :global_search do
  let_it_be(:project) { create(:project, :small_repo) }
  let(:included_class) { Elastic::Latest::RepositoryInstanceProxy }

  subject(:proxy) { included_class.new(project.repository) }

  describe '.methods_for_all_write_targets' do
    it 'contains extra method' do
      expect(included_class.methods_for_all_write_targets).to contain_exactly(
        *Elastic::Latest::ApplicationInstanceProxy.methods_for_all_write_targets,
        :delete_index_for_commits_and_blobs
      )
    end
  end

  describe '#es_parent' do
    context 'for wiki is false' do
      it 'contains project id' do
        expect(included_class.new(project.repository).es_parent).to eq("project_#{project.id}")
      end
    end

    context 'for wiki is true' do
      it 'returns nil' do
        expect(included_class.new(project.wiki.repository).es_parent(true)).to be_nil
      end
    end
  end

  describe '#elastic_search' do
    let(:params) do
      {
        type: 'fake_type',
        page: 2,
        per: 30,
        options: { foo: :bar }
      }
    end

    it 'provides repository_id if not provided' do
      expected_params = params.deep_dup
      expected_params[:options][:repository_id] = project.id

      expect(proxy.class).to receive(:elastic_search).with('foo', expected_params)

      proxy.elastic_search('foo', **params)
    end

    it 'uses provided repository_id' do
      params[:options][:repository_id] = 42

      expect(proxy.class).to receive(:elastic_search).with('foo', params)

      proxy.elastic_search('foo', **params)
    end
  end

  describe '#elastic_search_as_found_blob' do
    let(:params) do
      {
        page: 2,
        per: 30,
        options: { foo: :bar },
        preload_method: nil
      }
    end

    it 'provides repository_id if not provided' do
      expected_params = params.deep_dup
      expected_params[:options][:repository_id] = project.id

      expect(proxy.class).to receive(:elastic_search_as_found_blob).with('foo', expected_params)

      proxy.elastic_search_as_found_blob('foo', **params)
    end

    it 'uses provided repository_id' do
      params[:options][:repository_id] = 42

      expect(proxy.class).to receive(:elastic_search_as_found_blob).with('foo', params)

      proxy.elastic_search_as_found_blob('foo', **params)
    end
  end

  describe '#blob_aggregations' do
    let(:options) do
      {
        project_ids: [project.id],
        public_and_internal_projects: false,
        order_by: nil,
        sort: nil
      }
    end

    it 'provides repository_id if not provided' do
      expected_params = options.deep_dup
      expected_params[:repository_id] = project.id

      expect(proxy.class).to receive(:blob_aggregations).with('foo', expected_params)

      proxy.blob_aggregations('foo', **options)
    end

    it 'uses provided repository_id' do
      options[:repository_id] = 42

      expect(proxy.class).to receive(:blob_aggregations).with('foo', options)

      proxy.blob_aggregations('foo', **options)
    end
  end

  describe '#delete_index_for_commits_and_blobs' do
    let(:write_targets) { [instance_double(Elastic::Latest::RepositoryInstanceProxy), instance_double(Elastic::Latest::RepositoryInstanceProxy)] }
    let(:read_target) { instance_double(Elastic::Latest::RepositoryInstanceProxy) }

    before do
      project.repository.__elasticsearch__.tap do |proxy|
        allow(proxy).to receive_messages(elastic_writing_targets: write_targets, elastic_reading_target: read_target)
      end
    end

    it 'is forwarded to all write targets' do
      expect(read_target).not_to receive(:delete_index_for_commits_and_blobs)
      expect(write_targets).to all(
        receive(:delete_index_for_commits_and_blobs).and_return({ '_shards' => {} })
      )

      project.repository.delete_index_for_commits_and_blobs
    end
  end
end

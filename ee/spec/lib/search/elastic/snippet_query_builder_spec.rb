# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ::Search::Elastic::SnippetQueryBuilder, :elastic_helpers, feature_category: :global_search do
  let_it_be(:user) { create(:user) }

  let(:query) { 'foo' }
  let(:base_options) { { current_user: user } }
  let(:options) { base_options }

  subject(:build) { described_class.build(query: query, options: options) }

  before do
    allow(::Elastic::DataMigrationService).to receive(:migration_has_finished?).and_call_original
    allow(::Elastic::DataMigrationService).to receive(:migration_has_finished?)
      .with(:backfill_project_access_on_snippets).and_return(true)
  end

  it 'contains all expected filters' do
    assert_names_in_query(build, with: %w[
      snippet:multi_match:and:search_terms
      snippet:multi_match_phrase:search_terms
      filters:doc:is_a:snippet
      filters:snippet:authorized
      filters:snippet:authorized:personal
      filters:snippet:authorized:authored
      filters:snippet:authorized:membership:id
      filters:snippet:authorized:visible_project
    ])
  end

  describe 'fields' do
    it 'defaults to title and description' do
      assert_fields_in_query(build, with: %w[title description])
    end
  end

  context 'when advanced query syntax is used' do
    let(:query) { 'foo -default' }

    it 'uses simple_query_string in query' do
      assert_names_in_query(build, with: %w[snippet:match:search_terms],
        without: %w[snippet:multi_match:and:search_terms snippet:multi_match_phrase:search_terms])
    end
  end

  where(:query) { ['', ' '] }

  with_them do
    it 'matches all snippets and still applies the type and access filters' do
      expect(build.dig(:query, :bool, :must)).to eq(match_all: {})
      assert_names_in_query(build, with: %w[filters:doc:is_a:snippet filters:snippet:authorized])
    end
  end

  context 'when the user is an admin' do
    let_it_be(:admin) { create(:admin) }
    let(:options) { base_options.merge(current_user: admin) }

    context 'when admin mode is enabled', :enable_admin_mode do
      it 'does not apply the access filter' do
        assert_names_in_query(build, with: %w[filters:doc:is_a:snippet], without: %w[filters:snippet:authorized])
      end
    end

    context 'when admin mode is disabled' do
      it 'applies the access filter' do
        assert_names_in_query(build, with: %w[filters:doc:is_a:snippet filters:snippet:authorized])
      end
    end
  end

  describe 'formats' do
    it_behaves_like 'a query formatted for size'
    it_behaves_like 'a query that sets source_fields'
  end
end

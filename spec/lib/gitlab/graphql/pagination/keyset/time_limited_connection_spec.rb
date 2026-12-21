# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Graphql::Pagination::Keyset::TimeLimitedConnection, feature_category: :api do
  include GraphqlHelpers

  let_it_be(:projects) { create_list(:project, 3) }

  let(:nodes) { Project.where(id: projects.map(&:id)).order(id: :asc) }
  let(:context) { GraphQL::Query::Context.new(query: query_double, values: nil) }

  subject(:connection) do
    described_class.new(nodes, error_message: 'Too slow.', error_code: 'search_too_broad', context: context,
      first: 2)
  end

  it 'loads the page under the fast read statement timeout' do
    expect(ApplicationRecord).to receive(:with_fast_read_statement_timeout).and_call_original

    expect(connection.nodes).to eq(projects.first(2))
    expect(connection.has_next_page).to be(true)
  end

  context 'when the page query times out' do
    before do
      allow(ApplicationRecord).to receive(:with_fast_read_statement_timeout).and_raise(ActiveRecord::QueryCanceled)
    end

    it 'raises an execution error with the code' do
      expect(Gitlab::ErrorTracking).to receive(:log_exception).with(instance_of(ActiveRecord::QueryCanceled))

      expect { connection.nodes }.to raise_error(GraphQL::ExecutionError, 'Too slow.') do |error|
        expect(error.extensions).to eq(code: 'search_too_broad')
      end
    end

    it 'runs the query once for every page field' do
      expect(ApplicationRecord).to receive(:with_fast_read_statement_timeout).once

      expect { connection.nodes }.to raise_error(GraphQL::ExecutionError)
      expect { connection.has_next_page }.to raise_error(GraphQL::ExecutionError)
      expect { connection.end_cursor }.to raise_error(GraphQL::ExecutionError)
    end

    it 'raises a new error each time, so each field gets its own path' do
      errors = Array.new(2) do
        connection.nodes
      rescue GraphQL::ExecutionError => e
        e
      end

      expect(errors.first).not_to equal(errors.last)
    end
  end
end

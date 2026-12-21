# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Graphql::Complexity::Evaluation, feature_category: :api do
  let(:root) { Pathname.new(Dir.mktmpdir) }
  let(:rule_sets) { [Gitlab::Graphql::Complexity::RuleSets::CURRENT, Gitlab::Graphql::Complexity::RuleSets::EXAMPLE] }
  let(:operations_csv) { root.join('operations.csv') }

  let(:operations) do
    {
      'madeUpUser' => 'query madeUpUser { currentUser { id } }',
      'madeUpProject' => 'query madeUpProject { project(fullPath: "a/b") { id name } }',
      'madeUpMergeRequests' => <<~GRAPHQL
        query madeUpMergeRequests($first: Int = 5) {
          project(fullPath: "a/b") { mergeRequests(first: $first) { nodes { id } } }
        }
      GRAPHQL
    }
  end

  let(:csv_rows) do
    [
      ['madeUpUser', 'madeUpUser.query.graphql', 1, 100, 80.0, 70.0, 85.0, 72.0, 3],
      ['madeUpProject', 'madeUpProject.query.graphql', 1, 30, 90.0, 75.0, 95.0, 78.0, 4],
      ['madeUpMergeRequests', 'madeUpMergeRequests.query.graphql', 1, 10, 10.0, 8.0, 12.0, 9.0, 50],
      ['madeUpMissing', 'missing.query.graphql', 1, 5, 1.0, 1.0, 1.0, 1.0, 1]
    ]
  end

  subject(:evaluation) { described_class.new(operations_csv, rule_sets: rule_sets, root: root) }

  before do
    operations.each { |name, text| File.write(root.join("#{name}.query.graphql"), text) }

    CSV.open(operations_csv, 'w') do |csv|
      csv << %w[operation file definitions requests median_duration_ms median_cpu_ms mean_duration_ms mean_cpu_ms
        median_complexity]
      csv_rows.each { |row| csv << row }
    end
  end

  after do
    FileUtils.remove_entry(root)
  end

  def row_for(operation)
    evaluation.rows.find { |row| row.operation == operation }
  end

  describe '#rows' do
    it 'scores each operation under each rule set, floored once', :aggregate_failures do
      row = row_for('madeUpUser')

      expect(row.score('current')).to eq(row.result.scores['current'].floor)
      expect(row.score('example')).to be_a(Integer)
      expect(row.requests).to eq(100)
    end

    it 'keeps an operation it cannot score, with the reason' do
      expect(row_for('madeUpMissing')).to have_attributes(scored?: false,
        error: 'No query file at missing.query.graphql')
    end

    context 'with a client-only and an invalid operation' do
      let(:operations) do
        {
          'madeUpClientOnly' => 'query madeUpClientOnly { isLoggedIn @client }',
          'madeUpInvalid' => 'query madeUpInvalid { noSuchField }'
        }
      end

      let(:csv_rows) { operations.keys.map { |name| [name, "#{name}.query.graphql", 1, 1, 1.0, 1.0, 1.0, 1.0, 1] } }

      it 'gives the reason for each', :aggregate_failures do
        expect(row_for('madeUpClientOnly')).to have_attributes(scored?: false, error: 'Client-only query')
        expect(row_for('madeUpInvalid')).to have_attributes(scored?: false, error: /noSuchField/)
      end
    end

    context 'when scoring raises an unexpected error' do
      before do
        allow(Gitlab::Graphql::Complexity::OperationScorer).to receive(:new).and_raise(ArgumentError, 'made-up failure')
      end

      it 'keeps the operation, with the error class' do
        expect(row_for('madeUpUser')).to have_attributes(scored?: false, error: 'ArgumentError: made-up failure')
      end
    end

    context 'when a column is missing' do
      before do
        File.write(operations_csv, "operation,file\nmadeUpUser,madeUpUser.query.graphql\n")
      end

      it 'raises' do
        expect { evaluation.rows }.to raise_error(ArgumentError, /lacks columns: requests/)
      end
    end
  end

  describe '#write_csv' do
    it 'writes one row per operation with a column per rule set', :aggregate_failures do
      output = root.join('scores.csv')

      evaluation.write_csv(output)
      written = CSV.read(output, headers: true)

      expect(written.headers).to eq(%w[operation file requests median_duration_ms median_cpu_ms logged_complexity
        current example assignments placeholders page_size_variables error])
      expect(written.pluck('operation')).to eq(%w[madeUpUser madeUpProject madeUpMergeRequests madeUpMissing])
      expect(written.find { |row| row['operation'] == 'madeUpMergeRequests' }['page_size_variables'])
        .to eq('first:default')
    end
  end

  describe '#summary' do
    it 'reports coverage, the check against the live analyzer, correlations and mispriced operations',
      :aggregate_failures do
      summary = evaluation.summary

      expect(summary).to include(
        'Scored 3 of 4 operations.',
        '`current` equals GraphQL::Analysis::QueryComplexity on 3 of 3 operations.',
        'Page size from a placeholder: 0 operations.',
        'Page size left unset, which can mean the maximum: 0 operations.',
        a_string_starting_with('| logged | | | | | '),
        a_string_starting_with('| current v1 | '),
        a_string_starting_with('| example v1 | '),
        a_string_starting_with('Most underpriced and overpriced under current v1'),
        a_string_matching(/Underpriced .* madeUp\w+: score \d+/)
      )
      expect(summary).to include(a_string_starting_with('  Not scored: madeUpMissing'))
    end

    it 'lists only positive gaps as underpriced and only negative gaps as overpriced', :aggregate_failures do
      summary = evaluation.summary

      expect(summary.grep(/\A  Underpriced/)).to all(match(/\A  Underpriced\s+\+\d/))
      expect(summary.grep(/\A  Overpriced/)).to all(match(/\A  Overpriced\s+-\d/))
      expect(summary).to include(a_string_matching(/\A  Overpriced\s+-\d.* madeUpMergeRequests:/))
    end

    context 'when page sizes come from a placeholder or are left unset' do
      let(:operations) do
        {
          'madeUpRequiredPage' =>
            'query madeUpRequiredPage($first: Int!) { project(fullPath: "a/b") { issues(first: $first) { count } } }',
          'madeUpUnsetPage' =>
            'query madeUpUnsetPage($first: Int) { project(fullPath: "a/b") { issues(first: $first) { count } } }',
          'madeUpBoundedPage' => <<~GRAPHQL
            query madeUpBoundedPage($first: Int = 20, $last: Int) {
              project(fullPath: "a/b") { issues(first: $first, last: $last) { count } }
            }
          GRAPHQL
        }
      end

      let(:csv_rows) { operations.keys.map { |name| [name, "#{name}.query.graphql", 1, 1, 1.0, 1.0, 1.0, 1.0, 1] } }

      it 'names the operations with a placeholder and counts those left unset' do
        expect(evaluation.summary).to include(
          'Page size from a placeholder: 1 operations (madeUpRequiredPage).',
          'Page size left unset, which can mean the maximum: 1 operations.'
        )
      end
    end

    context 'without the current rule set' do
      let(:rule_sets) { [Gitlab::Graphql::Complexity::RuleSets::EXAMPLE] }

      it 'leaves out the check against the live analyzer' do
        expect(evaluation.summary).not_to include(a_string_starting_with('`current` equals'))
      end
    end

    context 'when a rule set named current differs from the live analyzer' do
      let(:rule_sets) do
        [Gitlab::Graphql::Complexity::RuleSet.new(name: 'current', version: 0,
          field_costs: { 'Query.currentUser' => 10 })]
      end

      it 'names the operations that differ' do
        expect(evaluation.summary).to include('  Differs: madeUpUser')
      end
    end

    context 'when no operation can be scored' do
      let(:operations) { {} }

      it 'still says why' do
        expect(evaluation.summary).to include('Scored 0 of 4 operations.',
          a_string_starting_with('  Not scored: madeUpUser'))
      end
    end
  end
end

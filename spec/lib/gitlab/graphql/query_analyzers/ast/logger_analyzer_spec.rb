# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Graphql::QueryAnalyzers::AST::LoggerAnalyzer, feature_category: :api do
  let(:query) { GraphQL::Query.new(GitlabSchema, document: document, context: {}, variables: { body: 'some note' }) }
  let(:document) do
    GraphQL.parse <<-GRAPHQL
      mutation createNote($body: String!) {
        createNote(input: {noteableId: "gid://gitlab/Noteable/1", body: $body}) {
          note {
            id
          }
        }
      }
    GRAPHQL
  end

  describe '#result' do
    let(:monotonic_time_before) { 42 }
    let(:monotonic_time_after) { 500 }
    let(:monotonic_time_duration) { monotonic_time_after - monotonic_time_before }

    before do
      RequestStore.store[:graphql_logs] = nil

      allow(Gitlab::Metrics::System).to receive(:monotonic_time)
        .and_return(monotonic_time_before, monotonic_time_before, monotonic_time_after)
    end

    it 'returns the complexity, depth, duration, etc' do
      results = GraphQL::Analysis::AST.analyze_query(query, [described_class], multiplex_analyzers: [])
      result = results.first

      expect(result[:duration_s]).to eq monotonic_time_duration
      expect(result[:depth]).to eq 3
      expect(result[:complexity]).to eq 3
      expect(result[Labkit::Fields::GRAPHQL_COMPLEXITY_RAW]).to be_a(Float).and eq(3)
      expect(result[:used_fields]).to eq ['Note.id', 'CreateNotePayload.note', 'Mutation.createNote']
      expect(result[:used_deprecated_fields]).to eq []
      expect(result[:used_deprecated_arguments]).to eq []
      expect(result).to include(Labkit::Fields::GRAPHQL_ROOT_FIELD_FEATURE_CATEGORIES => nil)

      request = result.except(:duration_s).merge({
        operation_name: 'createNote',
        variables: { body: "[FILTERED]" }.to_s
      })

      expect(RequestStore.store[:graphql_logs]).to match([request])
    end

    context 'when a root field declares a feature category' do
      before do
        allow(Mutations::Notes::Create::Note).to receive(:feature_category).and_return('team_planning')
      end

      it 'logs the category in the results and the request log', :aggregate_failures do
        results = GraphQL::Analysis::AST.analyze_query(query, [described_class], multiplex_analyzers: [])

        expect(results.first[Labkit::Fields::GRAPHQL_ROOT_FIELD_FEATURE_CATEGORIES]).to eq('team_planning')
        expect(RequestStore.store[:graphql_logs].first)
          .to include(Labkit::Fields::GRAPHQL_ROOT_FIELD_FEATURE_CATEGORIES => 'team_planning')
      end
    end

    context 'when the complexity score is fractional' do
      let(:document) do
        # Query.currentUser has no resolver, so nothing truncates the 0.2 that __typename costs
        GraphQL.parse('{ currentUser { id __typename } }')
      end

      it 'logs the exact score and the score rounded down to an integer', :aggregate_failures do
        results = GraphQL::Analysis::AST.analyze_query(query, [described_class], multiplex_analyzers: [])

        # 1 for currentUser, 1 for id, 0.2 for __typename
        expect(results.first[Labkit::Fields::GRAPHQL_COMPLEXITY_RAW]).to eq 2.2
        expect(results.first[:complexity]).to eq 2
      end
    end

    context 'when variables contain pipeline schedule inputs' do
      let(:query) do
        GraphQL::Query.new(
          GitlabSchema,
          document: document,
          context: {},
          variables: { input: { inputs: [{ 'name' => 'deploy_strategy', 'value' => 'top-secret' }] } },
          operation_name: 'updatePipelineSchedule'
        )
      end

      it 'redacts the value field inside inputs arrays, preserving name', :aggregate_failures do
        GraphQL::Analysis::AST.analyze_query(query, [described_class], multiplex_analyzers: [])

        logged_variables = RequestStore.store[:graphql_logs].first[:variables]

        expect(logged_variables).not_to include('top-secret')
        expect(logged_variables).to include('[FILTERED]')
        expect(logged_variables).to include('deploy_strategy')
      end
    end

    context 'when variables carry a username and a URL under a client-chosen variable name' do
      let(:query) do
        GraphQL::Query.new(
          GitlabSchema,
          document: document,
          context: {},
          variables: { s: { url: 'https://robot:secret-pw@upstream.test', credentials: { username: 'robot-user' } } },
          operation_name: 'createNote'
        )
      end

      it 'redacts both leaf keys regardless of the path above them', :aggregate_failures do
        GraphQL::Analysis::AST.analyze_query(query, [described_class], multiplex_analyzers: [])

        logged_variables = RequestStore.store[:graphql_logs].first[:variables]

        expect(logged_variables).not_to include('secret-pw', 'robot-user')
        expect(logged_variables).to include('[FILTERED]')
      end
    end

    context 'when variables carry camelCase keys' do
      let(:query) do
        GraphQL::Query.new(
          GitlabSchema,
          document: document,
          context: {},
          variables: { 'input' => { 'apiKey' => 'a', 'privateKey' => 'b', 'clientKey' => 'c' } },
          operation_name: 'createNote'
        )
      end

      it 'redacts their values' do
        GraphQL::Analysis::AST.analyze_query(query, [described_class], multiplex_analyzers: [])

        expect(RequestStore.store[:graphql_logs].first[:variables]).to eq(
          { 'input' => { 'apiKey' => '[FILTERED]', 'privateKey' => '[FILTERED]', 'clientKey' => '[FILTERED]' } }.to_s
        )
      end
    end

    it 'does not crash when #analyze_query returns []' do
      stub_const('Gitlab::Graphql::QueryAnalyzers::AST::LoggerAnalyzer::ALL_ANALYZERS', [])
      results = GraphQL::Analysis::AST.analyze_query(query, [described_class], multiplex_analyzers: [])
      result = results.first

      expect(result[:duration_s]).to eq monotonic_time_duration
      expect(RequestStore.store[:graphql_logs]).to match([hash_including(operation_name: 'createNote')])
    end

    it 'gracefully handles analysis errors', :aggregate_failures do
      expect_next_instance_of(described_class::FIELD_USAGE_ANALYZER) do |instance|
        # pretend it times out on a nested analyzer
        expect(instance).to receive(:result).and_raise(GraphQL::Analysis::TimeoutError)
      end

      results = GraphQL::Analysis::AST.analyze_query(query, [described_class], multiplex_analyzers: [])
      result = results.first

      expect(result[:duration_s]).to eq monotonic_time_duration
      expect(RequestStore.store[:graphql_logs]).to match([hash_including(operation_name: 'createNote')])
      expect(result[:complexity]).to be_nil
      expect(result[Labkit::Fields::GRAPHQL_COMPLEXITY_RAW]).to be_nil
      expect(result[:analysis_error]).to eq "Timeout on validation of query"
      expect(result).not_to have_key(Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW_VERSION)
    end

    describe 'the shadow complexity score' do
      let(:shadow) { Gitlab::Graphql::Complexity::ShadowScore }
      let(:todays_fields) do
        {
          complexity: 3,
          Labkit::Fields::GRAPHQL_COMPLEXITY_RAW => 3.0,
          depth: 3,
          duration_s: monotonic_time_duration,
          used_fields: ['Note.id', 'CreateNotePayload.note', 'Mutation.createNote'],
          used_deprecated_fields: [],
          used_deprecated_arguments: [],
          Labkit::Fields::GRAPHQL_ROOT_FIELD_FEATURE_CATEGORIES => nil
        }
      end

      def analyze
        GraphQL::Analysis::AST.analyze_query(query, [described_class], multiplex_analyzers: []).first
      end

      it 'logs it next to today\'s score, in the results and the request log', :aggregate_failures do
        result = analyze

        expect(result).to include(
          todays_fields.merge(
            Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW => 3.0,
            Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW_VERSION => 'fractional.v1'
          )
        )
        expect(result).to have_key(Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW_DURATION_S)
        expect(RequestStore.store[:graphql_logs].first).to include(Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW => 3.0)
      end

      it 'leaves the shadow walk out of today\'s duration_s', :aggregate_failures do
        clock = 0
        slow_shadow = instance_double(shadow)
        allow(slow_shadow).to receive(:log_fields) do
          clock += 7
          {}
        end
        allow(Gitlab::Metrics::System).to receive(:monotonic_time) { clock }
        stub_const("#{described_class}::SHADOW_COMPLEXITY", slow_shadow)

        expect(analyze[:duration_s]).to eq(0)
        expect(slow_shadow).to have_received(:log_fields).once
      end

      context 'when the shadow rule set fails' do
        let(:rule_set) { instance_double(Gitlab::Graphql::Complexity::RuleSet, name: 'broken', version: 1) }
        let(:error) { ArgumentError.new('broken rule') }

        before do
          # Calculator#result asks the rule set for each field's cost, after the walk
          allow(rule_set).to receive(:field_cost).and_raise(error)
          stub_const("#{described_class}::SHADOW_COMPLEXITY", shadow.new(rule_set))
        end

        it 're-raises in development and test, as the analyzer does with its other errors' do
          expect { analyze }.to raise_error(error)
        end

        context 'when error tracking does not raise, as in production' do
          before do
            allow(Gitlab::ErrorTracking).to receive(:should_raise_for_dev?).and_return(false)
          end

          it 'tracks the error and still logs every one of today\'s fields', :aggregate_failures do
            expect(Gitlab::ErrorTracking).to receive(:track_and_raise_for_dev_exception).with(error).once
              .and_call_original

            result = analyze

            expect(result).to eq(todays_fields)
            expect(query.context[:gl_analysis]).to eq(todays_fields)
            expect(RequestStore.store[:graphql_logs]).to match(
              [hash_including(todays_fields.except(:duration_s).merge(operation_name: 'createNote'))]
            )
          end
        end
      end

      context 'when the shadow walk times out' do
        let(:rule_set) { instance_double(Gitlab::Graphql::Complexity::RuleSet, name: 'slow', version: 1) }

        before do
          allow(rule_set).to receive(:field_cost).and_raise(GraphQL::Analysis::TimeoutError)
          stub_const("#{described_class}::SHADOW_COMPLEXITY", shadow.new(rule_set))
        end

        it 'logs today\'s fields, no analysis error, and only the shadow version and duration', :aggregate_failures do
          result = analyze

          expect(result).to include(todays_fields)
          expect(result).to include(
            Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW_VERSION => 'slow.v1',
            Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW_DURATION_S => 0
          )
          expect(result).not_to have_key(:analysis_error)
          expect(result).not_to have_key(Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW)
        end
      end

      describe 'enforcement' do
        def execute(max_complexity:)
          GitlabSchema.execute('query { echo(text: "hi") }', context: {}, max_complexity: max_complexity)
        end

        before do
          stub_const("#{described_class}::SHADOW_COMPLEXITY", shadow.new(rule_set))
        end

        context 'when the shadow score is over the limit' do
          let(:rule_set) do
            Gitlab::Graphql::Complexity::RuleSet.new(
              name: 'dear', version: 1, field_costs: { 'Query.echo' => 1000 }
            )
          end

          it 'runs the query, and only logs that it would exceed the limit', :aggregate_failures do
            result = execute(max_complexity: 200)

            expect(result['errors']).to be_nil
            expect(result.query.context[:gl_analysis])
              .to include(complexity: 1, Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW_EXCEEDS_LIMIT => true)
          end
        end

        context 'when the shadow rule set fails' do
          let(:rule_set) { instance_double(Gitlab::Graphql::Complexity::RuleSet, name: 'broken', version: 1) }

          before do
            allow(rule_set).to receive(:field_cost).and_raise(ArgumentError)
            allow(Gitlab::ErrorTracking).to receive(:should_raise_for_dev?).and_return(false)
          end

          it 'still rejects a query over today\'s limit, and runs one under it', :aggregate_failures do
            expect(execute(max_complexity: 0)['errors'])
              .to contain_exactly(a_hash_including('message' => /exceeds max complexity of 0/))
            expect(execute(max_complexity: 200)['errors']).to be_nil
            expect(rule_set).to have_received(:field_cost).at_least(:once)
          end
        end

        context 'when the shadow walk times out' do
          let(:rule_set) { instance_double(Gitlab::Graphql::Complexity::RuleSet, name: 'slow', version: 1) }

          before do
            allow(rule_set).to receive(:field_cost).and_raise(GraphQL::Analysis::TimeoutError)
          end

          # Any analyzer result that is an AnalysisError rejects the query
          it 'still runs the query', :aggregate_failures do
            result = execute(max_complexity: 200)

            expect(result['errors']).to be_nil
            expect(result.query.context[:gl_analysis])
              .to include(Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW_VERSION => 'slow.v1')
            expect(result.query.context[:gl_analysis]).not_to have_key(Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW)
          end
        end
      end
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'
require_relative Rails.root.join('tooling/graphql/docs')

RSpec.describe 'gitlab:graphql docs rake tasks', :silence_stdout, feature_category: :api do
  include RakeHelpers

  before do
    Rake.application.rake_require 'tasks/gitlab/graphql'
    Rake.application.rake_require 'tasks/gitlab/graphql_introspection'
    Rake::Task.define_task(:environment)

    # These prerequisites redefine Gitlab.com? and Feature.enabled? with `def`, which leaks
    # into every later example in the process. Rake runs prerequisites through `execute`,
    # not `invoke`, so `execute` is the method to stub.
    allow(Rake::Task['gitlab:simulate_saas']).to receive(:execute)
    allow(Rake::Task['gitlab:enable_feature_flags']).to receive(:execute)
  end

  describe 'gitlab:graphql:docs:compile' do
    it 'compiles the documentation' do
      expect(Tooling::Graphql::Docs).to receive(:compile!)

      expect { run_rake_task('gitlab:graphql:docs:compile') }
        .to output(/GraphQL documentation compiled/).to_stdout
    end
  end

  describe 'gitlab:graphql:docs:check' do
    context 'when the documentation is up to date' do
      before do
        allow(Tooling::Graphql::Docs).to receive(:stale?).and_return(false)
      end

      it 'reports that the documentation is up to date' do
        expect { run_rake_task('gitlab:graphql:docs:check') }
          .to output(/GraphQL documentation is up to date/).to_stdout
      end
    end

    context 'when the documentation is stale' do
      before do
        allow(Tooling::Graphql::Docs).to receive(:stale?).and_return(true)
      end

      it 'aborts, naming the task that regenerates the documentation and how to check for drift from master' do
        expect { run_rake_task('gitlab:graphql:docs:check') }
          .to output(
            %r{
              Please\ update\ the\ documentation\ by\ running\ `bundle\ exec\ rake\ gitlab:graphql:docs:compile`
              .*
              git\ log\ --oneline\ HEAD\.\.origin/master\ --\ doc/api/graphql/reference/$
            }xm
          ).to_stdout.and raise_error(SystemExit)
      end
    end
  end

  describe 'gitlab:graphql:compile_docs (deprecated)' do
    it 'invokes gitlab:graphql:docs:compile' do
      expect(Rake::Task['gitlab:graphql:docs:compile']).to receive(:invoke)

      run_rake_task('gitlab:graphql:compile_docs')
    end
  end

  describe 'gitlab:graphql:check_docs (deprecated)' do
    it 'invokes gitlab:graphql:docs:check' do
      expect(Rake::Task['gitlab:graphql:docs:check']).to receive(:invoke)

      run_rake_task('gitlab:graphql:check_docs')
    end
  end

  describe 'gitlab:graphql:fields_without_feature_category:update' do
    it 'removes stale entries and reports how many', :aggregate_failures do
      expect(Gitlab::Graphql::FieldsWithoutFeatureCategory)
        .to receive(:remove_stale_entries!).and_return(%w[Item.a Item.b])

      expect { run_rake_task('gitlab:graphql:fields_without_feature_category:update') }
        .to output(/Removed 2 entries from/).to_stdout
    end
  end

  describe 'gitlab:graphql:fields_without_feature_category:check' do
    let(:checker) { Gitlab::Graphql::FieldsWithoutFeatureCategory }
    let(:new_fields) { [] }
    let(:stale_entries) { [] }

    before do
      allow(checker).to receive_messages(new_fields: new_fields, stale_entries: stale_entries)
    end

    context 'when the todo list matches the schema' do
      it 'reports that the check passed' do
        expect { run_rake_task('gitlab:graphql:fields_without_feature_category:check') }
          .to output(
            a_string_including('no new fields without a feature category, and no stale entries')
          ).to_stdout
      end
    end

    context 'when a field without a feature category is not in the todo list' do
      let(:new_fields) { ['Item.uncategorized'] }

      it 'aborts, naming the field' do
        expect { run_rake_task('gitlab:graphql:fields_without_feature_category:check') }
          .to output(/no feature category:\n\n- Item\.uncategorized/).to_stdout.and raise_error(SystemExit)
      end
    end

    context 'when the todo list has stale entries' do
      let(:stale_entries) { ['Item.removed'] }

      it 'aborts, naming the entry and the update task' do
        expect { run_rake_task('gitlab:graphql:fields_without_feature_category:check') }
          .to output(a_string_including('- Item.removed', checker::UPDATE_COMMAND)).to_stdout
          .and raise_error(SystemExit)
      end
    end
  end

  describe 'gitlab:graphql:evaluate_complexity' do
    let(:evaluation) { instance_double(Gitlab::Graphql::Complexity::Evaluation, summary: ['Made-up summary']) }
    let(:rule_sets) { Gitlab::Graphql::Complexity::RuleSets }

    before do
      allow(Rake::Task['gitlab:generous_gitlab_schema']).to receive(:execute)
      stub_env('OUTPUT', 'scores.csv')
    end

    it 'scores the operations under the named rule sets and prints the summary' do
      expect(Gitlab::Graphql::Complexity::Evaluation).to receive(:new)
        .with('operations.csv', rule_sets: [rule_sets::CURRENT, rule_sets::EXAMPLE]).and_return(evaluation)
      expect(evaluation).to receive(:write_csv).with('scores.csv')

      expect { run_rake_task('gitlab:graphql:evaluate_complexity', 'operations.csv', 'current', 'example') }
        .to output("Made-up summary\nScores per operation: scores.csv\n").to_stdout
    end

    it 'uses today\'s rules when no rule set is named' do
      expect(Gitlab::Graphql::Complexity::Evaluation).to receive(:new)
        .with('operations.csv', rule_sets: [rule_sets::CURRENT]).and_return(evaluation)
      allow(evaluation).to receive(:write_csv)

      run_rake_task('gitlab:graphql:evaluate_complexity', 'operations.csv')
    end

    it 'aborts without an operations CSV' do
      expect { run_rake_task('gitlab:graphql:evaluate_complexity') }
        .to output(/Usage: rake "gitlab:graphql:evaluate_complexity/).to_stderr.and raise_error(SystemExit)
    end

    it 'rejects an unknown rule set' do
      expect { run_rake_task('gitlab:graphql:evaluate_complexity', 'operations.csv', 'nope') }
        .to raise_error(rule_sets::UnknownRuleSetError)
    end
  end

  describe 'gitlab:graphql:update_all' do
    it 'compiles the documentation, dumps the schema, and generates the introspection schemas' do
      expect(Rake::Task['gitlab:graphql:update_all'].prerequisite_tasks.map(&:name)).to contain_exactly(
        'gitlab:graphql:docs:compile',
        'gitlab:graphql:schema:dump',
        'gitlab:graphql:generate_all_introspection_schemas'
      )
    end
  end
end

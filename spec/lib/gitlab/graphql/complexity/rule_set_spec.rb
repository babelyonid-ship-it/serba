# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Graphql::Complexity::RuleSet, feature_category: :api do
  let(:child_complexity) { 3.4 }

  def scope_for(text, parent_type, field_name)
    query = GraphQL::Query.new(GitlabSchema, text)
    node = query.selected_operation.selections.first.selections.first

    Gitlab::Graphql::Complexity::Calculator::Scope
      .new(nil, parent_type, parent_type.get_field(field_name), query, [])
      .tap { |scope| scope.nodes << node }
  end

  def rule_set(**options)
    described_class.new(name: 'test', version: 1, **options)
  end

  it 'is frozen' do
    expect(rule_set(field_costs: { 'Project.id' => 1 })).to be_frozen
  end

  describe '#field_cost' do
    context 'with a resolver field' do
      let(:scope) do
        scope_for('query { project(fullPath: "a/b") { mergeRequests(first: 10) { count } } }',
          Types::ProjectType, 'mergeRequests')
      end

      let(:today) { Gitlab::Graphql::Complexity::CurrentRuleSet.new.field_cost(scope, child_complexity) }

      it 'equals today\'s cost when it truncates as today\'s rules do' do
        expect(rule_set(truncate: true).field_cost(scope, child_complexity)).to eq(today)
      end

      it 'keeps the fraction today\'s rules drop', :aggregate_failures do
        cost = rule_set.field_cost(scope, child_complexity)

        expect(cost).to be > today
        expect(cost.to_i).to eq(today)
      end

      it 'replaces the field\'s own cost and still applies the connection multiplier' do
        cost = rule_set(field_costs: { 'Project.mergeRequests' => 10 }).field_cost(scope, child_complexity)

        expect(cost).to be_within(1e-9).of((child_complexity + 10) * (1 + (10 * 0.01)))
      end

      it 'costs only its children when its arguments fail to load, as today', :aggregate_failures do
        allow(scope.query).to receive(:arguments_for).and_return(GraphQL::ExecutionError.new('made-up failure'))

        expect(rule_set.field_cost(scope, child_complexity)).to eq(child_complexity)
        expect(today).to eq(child_complexity)
      end
    end

    context 'with a field of fixed complexity' do
      let(:scope) { scope_for('query { currentUser { username } }', Types::CurrentUserType, 'username') }
      let(:today) { Gitlab::Graphql::Complexity::CurrentRuleSet.new.field_cost(scope, 0) }

      it 'equals today\'s cost without an override' do
        expect(rule_set.field_cost(scope, 0)).to eq(today)
      end

      it 'replaces the field\'s own cost' do
        expect(rule_set(field_costs: { 'CurrentUser.username' => 4 }).field_cost(scope, 0)).to eq(4)
      end

      it 'keys overrides by the type the field is selected on, not the type that defines it', :aggregate_failures do
        owner = scope.field_definition.owner.graphql_name

        expect(owner).not_to eq('CurrentUser')
        expect(rule_set(field_costs: { "#{owner}.username" => 4 }).field_cost(scope, 0)).to eq(today)
      end
    end
  end
end

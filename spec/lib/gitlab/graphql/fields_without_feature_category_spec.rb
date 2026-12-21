# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Graphql::FieldsWithoutFeatureCategory, feature_category: :api do
  # Keys use the owner's Ruby class name, so the test types are named constants.
  let(:named_interface) do
    stub_const('TestFields::Named', Module.new do
      include Types::BaseInterface

      graphql_name 'Named'

      field :name, GraphQL::Types::String, null: true
    end)
  end

  let(:item_connection_type) do
    stub_const('TestFields::ItemConnectionType', Class.new(Types::CountableConnectionType) do
      field :total_weight, GraphQL::Types::Int, null: true
    end)
  end

  let(:item_type) do
    interface = named_interface
    connection = item_connection_type

    stub_const('TestFields::ItemType', Class.new(Types::BaseObject) do
      graphql_name 'Item'
      implements interface
      connection_type_class connection

      field :categorized, GraphQL::Types::String, null: true, feature_category: :team_planning
      field :uncategorized, GraphQL::Types::String, null: true
    end)
  end

  let(:other_item_type) do
    interface = named_interface

    stub_const('TestFields::OtherItemType', Class.new(Types::BaseObject) do
      graphql_name 'OtherItem'
      implements interface
    end)
  end

  let(:categorized_type) do
    stub_const('TestFields::CategorizedItemType', Class.new(Types::BaseObject) do
      graphql_name 'CategorizedItem'
      feature_category :team_planning

      field :inherited, GraphQL::Types::String, null: true
    end)
  end

  let(:types_inheriting_bases_named_base) do
    %w[Alerts Issues].map do |namespace|
      base = stub_const("TestFields::#{namespace}::Base", Class.new(Types::BaseObject) do
        field :issue, GraphQL::Types::String, null: true
      end)

      stub_const("TestFields::#{namespace}::ThingType", Class.new(base) { graphql_name "#{namespace}Thing" })
    end
  end

  # Built at runtime, so the class has no Ruby name.
  let(:runtime_type) do
    Class.new(Types::BaseObject) do
      graphql_name 'RuntimeThing'

      field :value, GraphQL::Types::String, null: true
    end
  end

  let(:resolver) do
    stub_const('TestFields::CategorizedResolver', Class.new(Resolvers::BaseResolver) do
      type GraphQL::Types::String, null: true
      feature_category :team_planning
    end)
  end

  let(:schema) do
    item = item_type
    other_item = other_item_type
    categorized = categorized_type
    alerts_thing, issues_thing = types_inheriting_bases_named_base
    runtime = runtime_type
    categorized_resolver = resolver

    query_type = stub_const('TestFields::QueryType', Class.new(Types::BaseObject) do
      graphql_name 'Query'

      field :item, item, null: true
      field :items, item.connection_type, null: true
      field :other_item, other_item, null: true
      field :categorized_item, categorized, null: true
      field :alerts_thing, alerts_thing, null: true
      field :issues_thing, issues_thing, null: true
      field :runtime_thing, runtime, null: true
      field :resolved, resolver: categorized_resolver
    end)

    Class.new(GraphQL::Schema) { query(query_type) }
  end

  let(:expected_keys) do
    %w[
      RuntimeThing.value
      TestFields::Alerts::Base.issue
      TestFields::Issues::Base.issue
      TestFields::ItemType.uncategorized
      TestFields::Named.name
      TestFields::QueryType.alertsThing
      TestFields::QueryType.categorizedItem
      TestFields::QueryType.issuesThing
      TestFields::QueryType.item
      TestFields::QueryType.items
      TestFields::QueryType.otherItem
      TestFields::QueryType.runtimeThing
    ]
  end

  before do
    stub_const('GitlabSchema', schema)
    # Results depend on the edition: stale entries are EE-only, and JH reports no new fields.
    allow(Gitlab).to receive_messages(ee?: true, jh?: false)
  end

  shared_context 'with a temporary to-do list' do
    let(:todo_path) { Pathname.new(Dir.mktmpdir).join('todo.yml') }

    before do
      allow(described_class).to receive(:todo_path).and_return(todo_path)
    end

    after do
      FileUtils.rm_rf(todo_path.dirname)
    end
  end

  describe '.current' do
    it 'returns the sorted, unique keys of fields without a feature category' do
      expect(described_class.current).to eq(expected_keys)
    end

    it 'keeps fields apart when their owners share a GraphQL name' do
      expect(described_class.current).to include('TestFields::Alerts::Base.issue', 'TestFields::Issues::Base.issue')
    end

    it 'skips fields of connection and edge types, including GitLab subclasses', :aggregate_failures do
      expect(TestFields::ItemConnectionType.own_fields).to include('totalWeight')
      expect(described_class.current).not_to include(a_string_matching(/ItemConnection|ItemEdge/))
    end

    it 'skips fields of types defined by graphql-ruby' do
      expect(described_class.current).not_to include(a_string_matching(/PageInfo/))
    end
  end

  describe '.todo' do
    include_context 'with a temporary to-do list'

    it 'returns the listed keys' do
      todo_path.write(%w[TestFields::ItemType.a TestFields::ItemType.b].to_yaml)

      expect(described_class.todo).to eq(%w[TestFields::ItemType.a TestFields::ItemType.b])
    end

    it 'returns an empty list when the file has no entries' do
      todo_path.write('')

      expect(described_class.todo).to eq([])
    end
  end

  describe '.new_fields' do
    before do
      allow(described_class).to receive(:todo).and_return(expected_keys - ['TestFields::ItemType.uncategorized'])
    end

    it 'returns uncategorized fields that are not in the todo list' do
      expect(described_class.new_fields).to eq(['TestFields::ItemType.uncategorized'])
    end

    context 'when the instance is JH' do
      before do
        allow(Gitlab).to receive(:jh?).and_return(true)
      end

      it 'returns nothing' do
        expect(described_class.new_fields).to be_empty
      end
    end
  end

  describe '.stale_entries' do
    before do
      allow(described_class).to receive(:todo).and_return(expected_keys + ['TestFields::ItemType.removed'])
    end

    it 'returns todo entries that no longer match an uncategorized field' do
      expect(described_class.stale_entries).to eq(['TestFields::ItemType.removed'])
    end

    context 'when the instance is not EE' do
      before do
        allow(Gitlab).to receive(:ee?).and_return(false)
      end

      it 'returns nothing' do
        expect(described_class.stale_entries).to be_empty
      end
    end
  end

  describe '.remove_stale_entries!' do
    include_context 'with a temporary to-do list'

    context 'when the to-do list misses a field and lists a removed one' do
      let(:todo_keys) do
        (expected_keys - ['TestFields::ItemType.uncategorized'] + ['TestFields::ItemType.removed']).sort
      end

      before do
        todo_path.write(todo_keys.to_yaml)
      end

      it 'removes stale entries without adding new fields, and returns the removed keys', :aggregate_failures do
        expect(described_class.remove_stale_entries!).to eq(['TestFields::ItemType.removed'])

        expect(todo_path.read).to start_with(described_class::TODO_HEADER)
        expect(described_class.todo).to eq(expected_keys - ['TestFields::ItemType.uncategorized'])
      end

      context 'when the instance is not EE' do
        before do
          allow(Gitlab).to receive(:ee?).and_return(false)
        end

        it 'leaves the entries unchanged', :aggregate_failures do
          expect(described_class.remove_stale_entries!).to be_empty

          expect(described_class.todo).to eq(todo_keys)
        end
      end
    end
  end

  describe '.new_fields_message' do
    it 'lists the fields and says how to categorize them' do
      expect(described_class.new_fields_message(%w[Item.a Item.b]))
        .to include(
          "- Item.a\n- Item.b", 'Add `feature_category`', 'On a type shared by many groups',
          'config/feature_categories.yml',
          'must be a `Types::BaseField`', described_class::DOCS_PATH
        )
    end
  end

  describe '.stale_entries_message' do
    it 'lists the entries and names the update task' do
      expect(described_class.stale_entries_message(['Item.removed']))
        .to include('- Item.removed', described_class::UPDATE_COMMAND)
    end
  end

  describe '.todo_path' do
    it 'points at a file in the repository' do
      expect(described_class.todo_path).to exist
    end
  end
end

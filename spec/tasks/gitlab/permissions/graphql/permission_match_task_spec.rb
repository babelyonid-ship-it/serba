# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Tasks::Gitlab::Permissions::Graphql::PermissionMatchTask, :silence_stdout,
  :unlimited_max_formatted_output_length, feature_category: :permissions do
  let(:task) { described_class.new }
  let(:todo_entries) { [] }

  let(:type_permissions) { { token: :read_thing, user: :read_thing } }
  let(:mutation_permissions) { { token: :update_thing, user: :update_thing } }
  let(:field_permissions) { { token: :read_secret, user: :read_secret } }
  let(:resolver_permissions) { { token: :read_note, user: :read_note } }

  let(:schema) do
    thing = thing_type(**type_permissions)
    query = query_type(thing, thing_resolver(**resolver_permissions), **field_permissions)
    mutation = root_mutation_type(thing_mutation(**mutation_permissions))

    Class.new(GraphQL::Schema) do
      query(query)
      mutation(mutation)
    end
  end

  def thing_type(token:, user:)
    Class.new(Types::BaseObject) do
      graphql_name 'Thing'

      authorize(*Array(user)) if user
      authorize_granular_token permissions: token, boundary: :itself, boundary_type: :project if token

      field :name, GraphQL::Types::String, null: true, description: 'Name.'
    end
  end

  def thing_resolver(token:, user:)
    Class.new(Resolvers::BaseResolver) do
      type GraphQL::Types::String, null: true

      authorize(*Array(user)) if user
      authorize_granular_token permissions: token, boundary_type: :instance if token
    end
  end

  def query_type(thing, resolver, token:, user:)
    Class.new(Types::BaseObject) do
      graphql_name 'Query'

      field :thing, thing, null: true, description: 'Thing.'
      field :note, resolver: resolver, description: 'Note.'
      field :secret, GraphQL::Types::String, null: true, description: 'Secret.',
        authorize: user,
        directives: token && granular_scope_directive(permissions: token, boundary_type: :instance)
    end
  end

  def thing_mutation(token:, user:)
    Class.new(Mutations::BaseMutation) do
      graphql_name 'ThingUpdate'

      authorize(*Array(user)) if user
      authorize_granular_token permissions: token, boundary_type: :project if token
    end
  end

  def root_mutation_type(mutation)
    Class.new(Types::BaseObject) do
      graphql_name 'Mutation'

      field :thing_update, mutation: mutation
      field :ping, GraphQL::Types::String, null: true, description: 'Not a mutation.'
    end
  end

  before do
    allow(GitlabSchema).to receive(:types).and_return(schema.types)
    allow(described_class::TODO_FILE).to receive_messages(
      exist?: true, readlines: todo_entries.map { |entry| "#{entry}\n" }
    )
  end

  describe '#run' do
    subject(:run) { task.run }

    context 'when every entry point checks the same permissions for tokens and users' do
      it 'succeeds' do
        expect { run }.to output(/GraphQL token and user permissions match/).to_stdout
      end
    end

    context 'when a type checks a different permission for users' do
      let(:type_permissions) { { token: :read_thing, user: :read_other_thing } }

      it 'reports the type' do
        expect { run }.to raise_error(SystemExit).and output(
          /\[type\] Thing.*Token permissions: read_thing\s.*User permissions: read_other_thing/m
        ).to_stdout
      end
    end

    context 'when a mutation checks the token permission and another permission for users' do
      let(:mutation_permissions) { { token: :update_thing, user: [:update_thing, :admin_thing] } }

      it 'reports the mutation' do
        expect { run }.to raise_error(SystemExit).and output(
          /\[mutation\] ThingUpdate.*Token permissions: update_thing\s.*User permissions: admin_thing, update_thing/m
        ).to_stdout
      end
    end

    context 'when a field checks a different permission for users' do
      let(:field_permissions) { { token: :read_secret, user: :admin_secret } }

      it 'reports the field' do
        expect { run }.to raise_error(SystemExit).and output(/\[field\] Query.secret/).to_stdout
      end
    end

    context "when a field's resolver checks a different permission for users" do
      let(:resolver_permissions) { { token: :read_note, user: :admin_project } }

      it 'reports the field' do
        expect { run }.to raise_error(SystemExit).and output(
          /\[field\] Query.note.*Token permissions: read_note\s.*User permissions: admin_project/m
        ).to_stdout
      end
    end

    context 'when permission names differ only in case' do
      let(:mutation_permissions) { { token: :UPDATE_THING, user: :update_thing } }

      it 'succeeds' do
        expect { run }.to output(/GraphQL token and user permissions match/).to_stdout
      end
    end

    context 'when an entry point has no user permissions declared' do
      let(:mutation_permissions) { { token: :update_thing, user: nil } }

      it 'succeeds' do
        expect { run }.to output(/GraphQL token and user permissions match/).to_stdout
      end
    end

    context 'when an entry point has no token permissions declared' do
      let(:field_permissions) { { token: nil, user: :read_secret } }

      it 'succeeds' do
        expect { run }.to output(/GraphQL token and user permissions match/).to_stdout
      end
    end

    context 'when a mismatch is in the todo file' do
      let(:type_permissions) { { token: :read_thing, user: :read_other_thing } }
      let(:todo_entries) { ['type:Thing'] }

      it 'succeeds' do
        expect { run }.to output(/GraphQL token and user permissions match/).to_stdout
      end
    end

    context 'when the todo file lists an entry point that no longer mismatches' do
      let(:todo_entries) { ['type:Thing'] }

      it 'removes the entry and aborts with a commit reminder' do
        expect(described_class::TODO_FILE).to receive(:write).with("\n")

        expect { run }.to raise_error(SystemExit)
          .and output(/had stale entries and has been updated.*type:Thing/m).to_stdout
      end
    end
  end
end

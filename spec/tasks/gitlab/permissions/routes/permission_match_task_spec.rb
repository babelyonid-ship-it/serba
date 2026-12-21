# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Tasks::Gitlab::Permissions::Routes::PermissionMatchTask, :silence_stdout,
  :unlimited_max_formatted_output_length, feature_category: :permissions do
  let(:task) { described_class.new }
  let(:todo_entries) { [] }
  let(:token_permissions) { :create_thing }
  let(:user_permissions) { Set[:create_thing] }
  let(:checks_found) { true }
  let(:file) { Rails.root.join('lib/api/things.rb').to_s }

  let(:route) do
    instance_double(
      Grape::Router::Route,
      settings: { authorization: { permissions: token_permissions, boundary_type: :project } },
      request_method: 'POST',
      origin: '/api/:version/projects/:id/things'
    )
  end

  let(:extractor) { instance_double(Tasks::Gitlab::Permissions::Routes::UserPermissionExtractor) }

  before do
    endpoint = instance_double(Grape::Endpoint, routes: [route],
      source: instance_double(Proc, source_location: [file, 42]))
    allow(API::API).to receive(:endpoints).and_return([endpoint])
    allow(Tasks::Gitlab::Permissions::Routes::UserPermissionExtractor).to receive(:new).and_return(extractor)
    allow(extractor).to receive(:checks_for).with(file, 42).and_return(
      Tasks::Gitlab::Permissions::Routes::UserPermissionExtractor::Checks.new(
        required: user_permissions, found: checks_found
      )
    )
    allow(described_class::TODO_FILE).to receive_messages(
      exist?: true, readlines: todo_entries.map { |entry| "#{entry}\n" }
    )
  end

  describe '#run' do
    subject(:run) { task.run }

    context 'when the endpoint checks the token permission for users' do
      it 'succeeds' do
        expect { run }.to output(/REST token and user permissions match/).to_stdout
      end
    end

    context 'when the endpoint also checks other permissions for users' do
      let(:user_permissions) { Set[:create_thing, :read_other_project] }

      it 'succeeds' do
        expect { run }.to output(/REST token and user permissions match/).to_stdout
      end
    end

    context 'when the endpoint checks a different permission for users' do
      let(:user_permissions) { Set[:admin_thing] }

      it 'reports the route' do
        expect { run }.to raise_error(SystemExit).and output(
          %r{POST\ /projects/:id/things\ \(lib/api/things.rb:42\)
            .*Token\ permissions:\ create_thing\s
            .*User\ permissions:\ admin_thing}mx
        ).to_stdout
      end
    end

    context 'when the route names several token permissions and users are checked for only one' do
      let(:token_permissions) { [:create_thing, :read_thing] }

      it 'reports the route' do
        expect { run }.to raise_error(SystemExit).and output(%r{POST /projects/:id/things}).to_stdout
      end
    end

    context 'when no user check is found' do
      let(:user_permissions) { Set.new }
      let(:checks_found) { false }

      it 'succeeds' do
        expect { run }.to output(/REST token and user permissions match/).to_stdout
      end
    end

    context 'when user checks are found but none is always required' do
      let(:user_permissions) { Set.new }

      it 'reports the route' do
        expect { run }.to raise_error(SystemExit).and output(/User permissions: none/).to_stdout
      end
    end

    context 'when two endpoints define the same route' do
      let(:user_permissions) { Set[:admin_thing] }
      let(:other_file) { Rails.root.join('ee/lib/api/things.rb').to_s }

      before do
        endpoints = [file, other_file].map do |source|
          instance_double(Grape::Endpoint, routes: [route],
            source: instance_double(Proc, source_location: [source, 42]))
        end
        allow(API::API).to receive(:endpoints).and_return(endpoints)
        allow(extractor).to receive(:checks_for).with(other_file, 42).and_return(
          Tasks::Gitlab::Permissions::Routes::UserPermissionExtractor::Checks.new(required: Set[:read_thing],
            found: true)
        )
      end

      it 'reports both sources' do
        expect { run }.to raise_error(SystemExit)
          .and output(%r{lib/api/things.rb:42.*ee/lib/api/things.rb:42}m).to_stdout
      end
    end

    context 'when endpoints are nested' do
      let(:user_permissions) { Set[:admin_thing] }

      before do
        inner = instance_double(Grape::Endpoint, routes: [route],
          source: instance_double(Proc, source_location: [file, 42]))
        allow(API::API).to receive(:endpoints).and_return([instance_double(Grape::Endpoint, endpoints: [inner])])
      end

      it 'checks the inner endpoints' do
        expect { run }.to raise_error(SystemExit).and output(%r{POST /projects/:id/things}).to_stdout
      end
    end

    context 'when the route has no token permissions' do
      let(:token_permissions) { nil }

      it 'succeeds' do
        expect { run }.to output(/REST token and user permissions match/).to_stdout
      end
    end

    context 'when a mismatch is in the todo file' do
      let(:user_permissions) { Set[:admin_thing] }
      let(:todo_entries) { ['POST /projects/:id/things'] }

      it 'succeeds' do
        expect { run }.to output(/REST token and user permissions match/).to_stdout
      end
    end

    context 'when the todo file lists a route that no longer mismatches' do
      let(:todo_entries) { ['POST /projects/:id/things'] }

      it 'removes the entry and aborts with a commit reminder' do
        expect(described_class::TODO_FILE).to receive(:write).with("\n")

        expect { run }.to raise_error(SystemExit)
          .and output(%r{had stale entries and has been updated.*POST /projects/:id/things}m).to_stdout
      end
    end
  end
end

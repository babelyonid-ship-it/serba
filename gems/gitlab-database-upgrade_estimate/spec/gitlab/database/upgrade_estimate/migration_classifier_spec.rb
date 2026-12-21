# frozen_string_literal: true

require "tmpdir"

RSpec.describe Gitlab::Database::UpgradeEstimate::MigrationClassifier do
  let(:root) { Dir.mktmpdir }
  let(:directory) { "post_migrate" }
  let(:path) { File.join(root, "db", directory, "20260101000001_add_index.rb") }

  before do
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, source)
  end

  after do
    FileUtils.remove_entry(root)
  end

  describe "#classify" do
    subject(:entry) { described_class.new(path).classify }

    context "with a post-deployment migration" do
      let(:source) do
        <<~RUBY
          class AddIndex < Gitlab::Database::Migration[2.3]
            milestone '19.8'
            restrict_gitlab_migration gitlab_schema: :gitlab_ci

            def up
              execute('SELECT 1')
              add_index :users, :name
              add_concurrent_partitioned_index :p_ci_builds, :user_id, name: 'p_ci_builds_user_id_idx'
              add_ci_builds_index
            end

            def down; end

            private

            def add_ci_builds_index
              add_concurrent_index :ci_builds, :project_id, name: 'index_ci_builds_on_project_id'
            end
          end
        RUBY
      end

      it "returns the entry of the migration" do
        expect(entry.except(:index_operations)).to eq(
          version: "20260101000001",
          name: "AddIndex",
          kind: "post_deploy",
          milestone: "19.8",
          gitlab_schema: "gitlab_ci"
        )
      end

      it "has one index operation for each call of an index helper" do
        expect(entry[:index_operations]).to eq([
          {
            helper: "add_index", table: "users", index_name: "index_users_on_name", columns: %w[name],
            expression: false, using: "btree", opclass: nil, unique: false, where: nil, include: [],
            resolved: true, conditional: false
          },
          {
            helper: "add_concurrent_partitioned_index", table: "p_ci_builds",
            index_name: "p_ci_builds_user_id_idx", columns: %w[user_id],
            expression: false, using: "btree", opclass: nil, unique: false, where: nil, include: [],
            resolved: true, conditional: false
          },
          {
            helper: "add_concurrent_index", table: "ci_builds", index_name: "index_ci_builds_on_project_id",
            columns: %w[project_id],
            expression: false, using: "btree", opclass: nil, unique: false, where: nil, include: [],
            resolved: true, conditional: false
          }
        ])
      end
    end

    context "with a regular migration without milestone and schema" do
      let(:directory) { "migrate" }
      let(:source) { "class AddIndex < Gitlab::Database::Migration[2.3]\nend\n" }

      it "has no milestone, no schema and no index operation" do
        expect(entry).to include(kind: "regular", milestone: nil, gitlab_schema: nil, index_operations: [])
      end
    end

    context "with a class in a namespace" do
      let(:source) { "class Namespace::AddIndex < Gitlab::Database::Migration[2.3]\nend\n" }

      it "has the full class name" do
        expect(entry).to include(name: "Namespace::AddIndex")
      end
    end

    context "with two classes" do
      let(:source) { "class AddIndex\n  milestone '19.8'\nend\n\nclass Other\n  milestone '19.9'\nend\n" }

      it "reads the first class" do
        expect(entry).to include(name: "AddIndex", milestone: "19.8")
      end
    end

    context "with a rescue in the class body" do
      let(:source) { "class AddIndex\n  milestone '19.8'\nrescue StandardError\n  nil\nend\n" }

      it "reads the class body" do
        expect(entry).to include(name: "AddIndex", milestone: "19.8")
      end
    end

    context "with a file name without a version" do
      let(:path) { File.join(root, "db", "migrate", "add_index_2.rb") }
      let(:source) { "class AddIndex\nend\n" }

      it "has no version" do
        expect(entry).to include(version: nil, kind: "regular")
      end
    end

    context "when the file is outside the migration directories" do
      let(:path) { File.join(root, "lib", "20260101000001_add_index.rb") }
      let(:source) { "class AddIndex\nend\n" }

      it "raises an error that names the file" do
        expect { entry }.to raise_error(an_instance_of(described_class::Error))
          .with_message("#{path}: not in a `migrate` or `post_migrate` directory")
      end
    end

    context "when the file is not valid Ruby" do
      let(:source) { "class AddIndex\n  TABLE = )\nend\n" }

      it "raises an error that names the file and the line" do
        expect { entry }.to raise_error(described_class::ParseError, /\A#{Regexp.escape(path)}:2: /)
      end

      it "raises an error that is a classifier error" do
        expect { entry }.to raise_error(described_class::Error)
      end
    end

    context "when the file has no class" do
      let(:source) { "add_index :users, :name\n" }

      it "raises an error that names the file" do
        expect { entry }.to raise_error(described_class::ParseError, "#{path}: no migration class found")
      end
    end

    context "when the file does not exist" do
      subject(:entry) { described_class.new(File.join(root, "missing.rb")).classify }

      let(:source) { "" }

      it "raises an error that names the file" do
        expect { entry }.to raise_error(an_instance_of(described_class::Error))
          .with_message(/No such file.*missing\.rb/)
      end
    end
  end
end

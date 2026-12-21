# frozen_string_literal: true

require "tmpdir"

RSpec.describe Gitlab::Database::UpgradeEstimate::MigrationClassifier::IndexOperation do
  let(:classifier) { Gitlab::Database::UpgradeEstimate::MigrationClassifier }
  let(:directory) { Dir.mktmpdir }
  let(:path) { File.join(directory, "20260101000001_add_index.rb") }
  let(:source) { classifier::Source.new(path) }

  let(:migration) do
    <<~'RUBY'
      class AddIndex < Gitlab::Database::Migration[2.3]
        TABLE = :ci_builds
        INDEX = "index_#{TABLE}_on_project_id_and_id"
        CONDITION = <<~SQL.squish
          project_id IS NOT NULL
            AND status = 2
        SQL
        OPTIONS = { unique: true, include: :color }.freeze
      end
    RUBY
  end

  before do
    File.write(path, migration)
  end

  after do
    FileUtils.remove_entry(directory)
  end

  def operation(code, conditional: false)
    call = classifier::CallWalker::HelperCall.new(Prism.parse(code).value.statements.body.first, conditional)

    described_class.new(source, call).to_h
  end

  def index_operation(**attributes)
    {
      helper: "add_concurrent_index", expression: false, using: "btree", opclass: nil, unique: false, where: nil,
      include: [], resolved: true, conditional: false
    }.merge(attributes)
  end

  describe "#to_h" do
    it "reads the table, the columns, the name and the condition from constants of the class" do
      expect(operation("add_concurrent_index TABLE, [:project_id, :id], name: INDEX, where: CONDITION")).to eq(
        index_operation(
          table: "ci_builds",
          index_name: "index_ci_builds_on_project_id_and_id",
          columns: %w[project_id id],
          where: "project_id IS NOT NULL AND status = 2"
        )
      )
    end

    it "gives an index without a name the default name of Rails" do
      expect(operation("add_concurrent_index :users, [:organization_id, :username], unique: true, name: nil")).to eq(
        index_operation(
          table: "users",
          index_name: "index_users_on_organization_id_and_username",
          columns: %w[organization_id username],
          unique: true
        )
      )
    end

    it "marks a column string that is not a column name as an expression" do
      expect(operation("add_index :topics, 'organization_id, lower(slug)'")).to eq(
        index_operation(
          helper: "add_index",
          table: "topics",
          index_name: "index_topics_on_organization_id_lower_slug",
          columns: ["organization_id, lower(slug)"],
          expression: true
        )
      )
    end

    it "marks only a string as an expression" do
      expect(
        [operation("add_index :users, 'name DESC'"), operation("add_index :users, ['lower(name)']")]
      ).to match([a_hash_including(expression: true), a_hash_including(expression: false)])
    end

    it "gives a partitioned index no default name" do
      expect(operation("add_concurrent_partitioned_index :p_ci_builds, :user_id")).to eq(
        index_operation(
          helper: "add_concurrent_partitioned_index", table: "p_ci_builds", index_name: nil, columns: %w[user_id]
        )
      )
    end

    it "reads the method and the operator class of an index that is not btree" do
      code = "add_concurrent_index :issues, :title, name: 'index_a', using: :gin, opclass: { title: :gin_trgm_ops }"

      expect(operation(code)).to eq(
        index_operation(
          table: "issues", index_name: "index_a", columns: %w[title], using: "gin",
          opclass: { "title" => "gin_trgm_ops" }
        )
      )
    end

    it "reads options from a constant passed with `**`" do
      expect(operation("add_concurrent_index :labels, :title, name: 'index_a', **OPTIONS")).to eq(
        index_operation(table: "labels", index_name: "index_a", columns: %w[title], unique: true, include: %w[color])
      )
    end

    it "reads the method in lower case, and btree for `nil`" do
      expect(
        [operation("add_index :users, :id, using: 'BTREE'"), operation("add_index :users, :id, using: nil")]
      ).to all(include(using: "btree", resolved: true))
    end

    it "strips the condition" do
      expect(operation("add_concurrent_index :users, :id, where: \" id > 1\n\"")).to include(where: "id > 1")
    end

    it "keeps the conditional mark of the call" do
      expect(operation("add_concurrent_index :users, :id", conditional: true)).to include(conditional: true)
    end

    it "is resolved without a name it can read" do
      expect(operation("add_concurrent_index :users, :id, name: index_name")).to eq(
        index_operation(table: "users", index_name: nil, columns: %w[id])
      )
    end

    it "is not resolved without a table it can read" do
      expect(operation("add_concurrent_index table_name, :id")).to eq(
        index_operation(table: nil, index_name: nil, columns: %w[id], resolved: false)
      )
    end

    it "is not resolved without columns it can read" do
      expect(operation("add_concurrent_index :users, columns, name: 'index_a'")).to eq(
        index_operation(table: "users", index_name: "index_a", columns: [], resolved: false)
      )
    end

    it "is not resolved without columns" do
      expect([operation("add_index :users"), operation("add_index :users, []")]).to all(
        eq(index_operation(helper: "add_index", table: "users", index_name: nil, columns: [], resolved: false))
      )
    end

    it "is not resolved with a table or a column that is not a name" do
      expect(
        [operation("add_index 1, :id"), operation("add_index :users, [:id, 1]")]
      ).to match([
        a_hash_including(table: nil, columns: %w[id], resolved: false),
        a_hash_including(table: "users", columns: [], resolved: false)
      ])
    end

    %w[using opclass unique where include].each do |option|
      it "is not resolved with a `#{option}` it cannot read" do
        expect(operation("add_concurrent_index :users, :id, name: 'index_a', #{option}: value")).to eq(
          index_operation(table: "users", index_name: "index_a", columns: %w[id], resolved: false)
        )
      end
    end

    it "is not resolved with options it cannot read" do
      expect(operation("add_concurrent_index :users, :id, **options")).to eq(
        index_operation(table: "users", index_name: nil, columns: %w[id], resolved: false)
      )
    end
  end
end

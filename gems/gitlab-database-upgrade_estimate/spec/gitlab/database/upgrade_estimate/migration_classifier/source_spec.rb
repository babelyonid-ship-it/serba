# frozen_string_literal: true

require "tmpdir"

RSpec.describe Gitlab::Database::UpgradeEstimate::MigrationClassifier::Source do
  subject(:source) { described_class.new(path) }

  let(:directory) { Dir.mktmpdir }
  let(:path) { File.join(directory, "20260101000001_add_index.rb") }
  let(:unresolved) { described_class::UNRESOLVED }

  let(:migration) do
    <<~'RUBY'
      class AddIndex < Gitlab::Database::Migration[2.3]
        milestone '19.8'
        self.milestone '19.9'
        Other.milestone '19.7'
        restrict_gitlab_migration gitlab_schema: :gitlab_ci
        disable_ddl_transaction!
        batch_size 500, unit: :rows
        tags :first, :second
        feature_flags(**flags)

        TABLE = :ci_builds
        COLUMNS = %i[project_id id].freeze
        INDEX = "index_#{TABLE}_on_project_id_and_id".freeze
        PARTITION = "#{TABLE}_#{100}"
        CONDITION = <<~SQL.squish
          project_id IS NOT NULL
            AND status = 2
        SQL
        OPTIONS = { unique: true, where: CONDITION }.freeze
        FIRST = SECOND
        SECOND = FIRST
        TWICE = :first
        TWICE = :second
        RUNTIME = "index_#{table_name}"
        RUNTIME_CONDITION = <<~SQL.squish
          project_id IS NOT NULL
            AND status = #{status}
        SQL
        LIST = "#{COLUMNS}"
        EMPTY = "index_#{}"

        def up; end

        def self.build; end

        protected def check; end

        public def report; end

        private

        def remove; end

        private def add
          add_index TABLE, COLUMNS
        end
      end
    RUBY
  end

  before do
    File.write(path, migration)
  end

  after do
    FileUtils.remove_entry(directory)
  end

  def node(code)
    Prism.parse(code).value.statements.body.first
  end

  def options_node(code)
    node("add_index :ci_builds, :id, #{code}").arguments.arguments.last
  end

  describe "#class_name" do
    it "is the name of the migration class" do
      expect(source.class_name).to eq("AddIndex")
    end
  end

  describe "#method?" do
    it "knows the methods of the class, also after and behind a visibility modifier" do
      expect(%i[up remove add check report].map { |name| source.method?(name) }).to all(be(true))
    end

    it "does not know a class method or a method that the class does not have" do
      expect(%i[build down].map { |name| source.method?(name) }).to all(be(false))
    end
  end

  describe "#method_body" do
    it "is the body of a method" do
      expect(source.method_body(:add).body.first.name).to eq(:add_index)
    end

    it "is nil for an empty method and for a method that the class does not have" do
      expect([source.method_body(:up), source.method_body(:down)]).to all(be_nil)
    end
  end

  describe "#class_call_value" do
    it "reads the last call without a receiver or on `self`" do
      expect(source.class_call_value(:milestone)).to eq("19.9")
    end

    it "reads the first argument" do
      expect(source.class_call_value(:tags)).to eq("first")
    end

    it "reads an option of the call" do
      expect(source.class_call_value(:restrict_gitlab_migration, option: "gitlab_schema")).to eq("gitlab_ci")
    end

    it "reads an option after other arguments" do
      expect(source.class_call_value(:batch_size, option: "unit")).to eq("rows")
    end

    it "is nil for an option that the call does not have" do
      expect(source.class_call_value(:restrict_gitlab_migration, option: "other")).to be_nil
    end

    it "is nil for a call without arguments" do
      expect(source.class_call_value(:disable_ddl_transaction!)).to be_nil
    end

    it "is nil for a call that the class does not make" do
      expect(source.class_call_value(:enable_lock_retries!)).to be_nil
    end

    it "is nil for a value that is not a string or a symbol" do
      expect(source.class_call_value(:batch_size)).to be_nil
    end

    it "is nil for an option of a call whose options it cannot read" do
      expect(source.class_call_value(:feature_flags, option: "name")).to be_nil
    end
  end

  describe "#resolve" do
    {
      ":ci_builds" => "ci_builds",
      "'ci_builds'" => "ci_builds",
      "true" => true,
      "false" => false,
      "nil" => nil,
      "100" => 100,
      "[:id, TABLE]" => %w[id ci_builds],
      "[TABLE, TABLE]" => %w[ci_builds ci_builds],
      "{ using: :gin }" => { "using" => "gin" },
      "[using: :gin]" => [{ "using" => "gin" }],
      "TWICE" => "second",
      "TABLE" => "ci_builds",
      "COLUMNS" => %w[project_id id],
      "INDEX" => "index_ci_builds_on_project_id_and_id",
      "PARTITION" => "ci_builds_100",
      "CONDITION" => "project_id IS NOT NULL AND status = 2",
      '"a\u00A0 b\u3000".squish' => "a b",
      "OPTIONS" => { "unique" => true, "where" => "project_id IS NOT NULL AND status = 2" }
    }.each do |code, value|
      it "reads `#{code}`" do
        expect(source.resolve(node(code))).to eq(value)
      end
    end

    [
      "table_name", "[:id, table_name]", "{ using: index_type }", "{ **options }", "RUNTIME", "RUNTIME_CONDITION",
      "LIST", "UNKNOWN", "FIRST", "Other::TABLE", "TABLE.to_s", "TABLE.freeze(1)", "freeze", "1.5", "EMPTY",
      '"a\xFF"', ':"a\xFF"'
    ].each do |code|
      it "does not read `#{code}`" do
        expect(source.resolve(node(code))).to be(unresolved)
      end
    end
  end

  describe "UNRESOLVED" do
    it "shows its name" do
      expect(unresolved.inspect).to eq("UNRESOLVED")
    end
  end

  describe "#resolve_options" do
    it "is empty without options" do
      expect(source.resolve_options(nil)).to eq({})
    end

    it "reads keyword options" do
      expect(source.resolve_options(options_node("name: INDEX, unique: true")))
        .to eq("name" => "index_ci_builds_on_project_id_and_id", "unique" => true)
    end

    it "reads a hash" do
      expect(source.resolve_options(options_node("{ 'name' => 'index_a' }"))).to eq("name" => "index_a")
    end

    it "merges a constant passed with `**` over the options before it" do
      expect(source.resolve_options(options_node("name: 'index_a', unique: false, **OPTIONS")))
        .to eq("name" => "index_a", "unique" => true, "where" => "project_id IS NOT NULL AND status = 2")
    end

    it "merges the options after `**` over the constant" do
      expect(source.resolve_options(options_node("**OPTIONS, unique: false"))).to include("unique" => false)
    end

    it "keeps the options it can read beside one it cannot" do
      expect(source.resolve_options(options_node("name: index_name, unique: true")))
        .to eq("name" => unresolved, "unique" => true)
    end

    it "does not read options passed with `**` from a value it cannot read" do
      expect(source.resolve_options(options_node("unique: true, **options"))).to be(unresolved)
    end

    it "does not read options with a key it cannot read" do
      expect(source.resolve_options(options_node("key => true"))).to be(unresolved)
    end

    it "does not read options that are not a hash" do
      expect(source.resolve_options(options_node("OPTIONS"))).to be(unresolved)
    end
  end
end

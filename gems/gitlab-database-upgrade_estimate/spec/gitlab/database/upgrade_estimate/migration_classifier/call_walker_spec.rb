# frozen_string_literal: true

require "tmpdir"

RSpec.describe Gitlab::Database::UpgradeEstimate::MigrationClassifier::CallWalker do
  subject(:calls) { walker.calls.map { |call| [call.name, call.conditional] } }

  let(:walker) { described_class.new(source) }

  let(:directory) { Dir.mktmpdir }
  let(:path) { File.join(directory, "20260101000001_add_index.rb") }
  let(:source) { Gitlab::Database::UpgradeEstimate::MigrationClassifier::Source.new(path) }

  before do
    File.write(path, migration)
  end

  after do
    FileUtils.remove_entry(directory)
  end

  context "with `up` and `down`" do
    let(:migration) do
      <<~RUBY
        class AddIndex < Gitlab::Database::Migration[2.3]
          def up
            helper_a
            with_lock_retries do
              helper_b :table
            end
          end

          def down
            helper_c
          end
        end
      RUBY
    end

    it "lists the calls of `up`, also those inside a block" do
      expect(calls).to eq([[:helper_a, false], [:helper_b, false], [:with_lock_retries, false]])
    end

    it "gives each call its arguments" do
      expect(walker.calls.map { |call| call.arguments.size }).to eq([0, 1, 0])
    end
  end

  context "with `up` and `change`" do
    let(:migration) do
      <<~RUBY
        class AddIndex < Gitlab::Database::Migration[2.3]
          def up
            helper_a
          end

          def change
            helper_b
          end
        end
      RUBY
    end

    it "lists the calls of `change`, as Rails runs it" do
      expect(calls).to eq([[:helper_b, false]])
    end
  end

  context "with an empty `up`" do
    let(:migration) { "class AddIndex\n  def up; end\nend\n" }

    it "lists no call" do
      expect(calls).to be_empty
    end
  end

  context "without `up` and `change`" do
    let(:migration) { "class AddIndex\n  def down\n    helper_a\n  end\nend\n" }

    it "lists no call" do
      expect(calls).to be_empty
    end
  end

  context "with calls to methods of the class" do
    let(:migration) do
      <<~RUBY
        class AddIndex < Gitlab::Database::Migration[2.3]
          def up
            first
            second
            third
          end

          def self.third
            helper_c
          end

          private

          def first
            helper_a
            second
          end

          private def second
            helper_b
            second
          end
        end
      RUBY
    end

    it "follows the methods, and a method that calls itself once" do
      expect(calls.map(&:first)).to eq(%i[helper_a helper_b helper_b third])
    end
  end

  context "with calls inside conditionals" do
    let(:migration) do
      <<~RUBY
        class AddIndex < Gitlab::Database::Migration[2.3]
          def up
            helper_a unless Gitlab.jh?
            Gitlab.dev_or_test_env? && helper_b
            Gitlab.jh? || helper_c

            case Gitlab.version_info.major
            when 19 then helper_d
            else conditional_method
            end

            case Gitlab.version_info
            in { major: 19 } then helper_f
            end

            helper_g if Gitlab.jh?
            helper_h
          end

          def conditional_method
            helper_e
          end
        end
      RUBY
    end

    it "marks each one, also in a method that a conditional calls" do
      expect(calls).to eq([
        [:helper_a, true], [:helper_b, true], [:helper_c, true], [:helper_d, true], [:helper_e, true],
        [:helper_f, true], [:helper_g, true], [:helper_h, false]
      ])
    end
  end

  context "with calls after an early `return`" do
    let(:migration) do
      <<~RUBY
        class AddIndex < Gitlab::Database::Migration[2.3]
          def up
            helper_a
            return if Gitlab.jh?

            helper_b
            with_lock_retries do
              helper_c
            end
            after_return
          end

          def after_return
            helper_d
          end
        end
      RUBY
    end

    it "marks each one, also inside a block and in a method of the class" do
      expect(calls).to eq([
        [:helper_a, false], [:helper_b, true], [:helper_c, true], [:with_lock_retries, true], [:helper_d, true]
      ])
    end
  end

  context "with a `return` inside a block and inside a method of the class" do
    let(:migration) do
      <<~RUBY
        class AddIndex < Gitlab::Database::Migration[2.3]
          def up
            with_return
            helper_b
            each_batch do
              return unless Gitlab.jh?

              helper_c
            end
            helper_d
          end

          def with_return
            return if Gitlab.jh?

            helper_a
          end
        end
      RUBY
    end

    it "marks the calls after it in the block and after the block, but not after the method" do
      expect(calls).to eq([
        [:helper_a, true], [:helper_b, false], [:helper_c, true], [:each_batch, false], [:helper_d, true]
      ])
    end
  end

  context "with calls that have a receiver" do
    let(:migration) do
      <<~RUBY
        class AddIndex < Gitlab::Database::Migration[2.3]
          def up
            self.helper_a
            Other.helper_b
            connection.execute(helper_c)
          end
        end
      RUBY
    end

    it "lists the calls on `self`, and the calls without a receiver around the others" do
      expect(calls.map(&:first)).to eq(%i[helper_a connection helper_c])
    end
  end

  context "with a method of the class that overrides an index helper" do
    let(:migration) do
      <<~RUBY
        class AddIndex < Gitlab::Database::Migration[2.3]
          def up
            add_concurrent_index :users, :name
          end

          def add_concurrent_index(*)
            super
          end
        end
      RUBY
    end

    it "lists the call of the helper" do
      expect(calls).to eq([[:add_concurrent_index, false]])
    end
  end
end

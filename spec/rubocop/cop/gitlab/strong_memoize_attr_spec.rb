# frozen_string_literal: true

require 'rubocop_spec_helper'
require_relative '../../../../rubocop/cop/gitlab/strong_memoize_attr'

RSpec.describe RuboCop::Cop::Gitlab::StrongMemoizeAttr, feature_category: :tooling do
  context 'when strong_memoize() is the entire body of a method' do
    context 'when the memoization name is the same as the method name' do
      it 'registers an offense and autocorrects' do
        expect_offense(<<~RUBY)
          class Foo
            include Gitlab::Utils::StrongMemoize

            def memoized_method
              strong_memoize(:memoized_method) do
              ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Use `strong_memoize_attr`, instead of using `strong_memoize` directly.
                'This is a memoized method'
              end
            end
          end
        RUBY

        expect_correction(<<~RUBY)
          class Foo
            include Gitlab::Utils::StrongMemoize

            def memoized_method
              'This is a memoized method'
            end
            strong_memoize_attr :memoized_method
          end
        RUBY
      end
    end

    context 'when the memoization name is different from the method name' do
      it 'registers an offense and does not autocorrect' do
        # `strong_memoize_attr :enabled?` would store the memo in another instance variable than `@enabled`
        expect_offense(<<~RUBY)
          class Foo
            include Gitlab::Utils::StrongMemoize

            def enabled?
              strong_memoize(:enabled) do
              ^^^^^^^^^^^^^^^^^^^^^^^^ Use `strong_memoize_attr`, instead of using `strong_memoize` directly.
                true
              end
            end
          end
        RUBY

        expect_no_corrections
      end
    end

    context 'when the block uses next' do
      it 'registers an offense and autocorrects only the nexts that exit the memoized block' do
        expect_offense(<<~RUBY)
          class Foo
            include Gitlab::Utils::StrongMemoize

            def memoized_method
              strong_memoize(:memoized_method) do
              ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Use `strong_memoize_attr`, instead of using `strong_memoize` directly.
                next unless enabled?
                next [] if empty?

                items.map { |item| next item if item }
                lambda { next 1 }
                while running? do next end
              end
            end
          end
        RUBY

        expect_correction(<<~RUBY)
          class Foo
            include Gitlab::Utils::StrongMemoize

            def memoized_method
              return unless enabled?
                return [] if empty?

                items.map { |item| next item if item }
                lambda { next 1 }
                while running? do next end
            end
            strong_memoize_attr :memoized_method
          end
        RUBY
      end
    end

    context 'when a break or return leaves the block' do
      it 'registers an offense and does not autocorrect a break' do
        expect_offense(<<~RUBY)
          class Foo
            include Gitlab::Utils::StrongMemoize

            def memoized_method
              strong_memoize(:memoized_method) do
              ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Use `strong_memoize_attr`, instead of using `strong_memoize` directly.
                break unless enabled?

                items.map { |item| next item if item }
              end
            end
          end
        RUBY

        expect_no_corrections
      end

      it 'registers an offense and does not autocorrect a return, even in a nested block' do
        expect_offense(<<~RUBY)
          class Foo
            include Gitlab::Utils::StrongMemoize

            def memoized_method
              strong_memoize(:memoized_method) do
              ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Use `strong_memoize_attr`, instead of using `strong_memoize` directly.
                items.each { |item| return item if item }
              end
            end
          end
        RUBY

        expect_no_corrections
      end

      it 'registers an offense and autocorrects a break in a loop and a return in a lambda' do
        expect_offense(<<~RUBY)
          class Foo
            include Gitlab::Utils::StrongMemoize

            def memoized_method
              strong_memoize(:memoized_method) do
              ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Use `strong_memoize_attr`, instead of using `strong_memoize` directly.
                items.each { |item| break item if item }
                lambda { return 1 }
              end
            end
          end
        RUBY

        expect_correction(<<~RUBY)
          class Foo
            include Gitlab::Utils::StrongMemoize

            def memoized_method
              items.each { |item| break item if item }
                lambda { return 1 }
            end
            strong_memoize_attr :memoized_method
          end
        RUBY
      end
    end

    context 'when the block has comments and ends with a heredoc' do
      it 'registers an offense and autocorrects keeping the comments and the heredoc' do
        expect_offense(<<~RUBY)
          class Foo
            include Gitlab::Utils::StrongMemoize

            def memoized_method
              strong_memoize(:memoized_method) do
              ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Use `strong_memoize_attr`, instead of using `strong_memoize` directly.
                # Leading comment
                execute(<<~SQL)
                  SELECT 1
                SQL
                # Trailing comment
              end
            end
          end
        RUBY

        expect_correction(<<~RUBY)
          class Foo
            include Gitlab::Utils::StrongMemoize

            def memoized_method
              # Leading comment
                execute(<<~SQL)
                  SELECT 1
                SQL
                # Trailing comment
            end
            strong_memoize_attr :memoized_method
          end
        RUBY
      end
    end

    context 'when the enclosing class or module does not include StrongMemoize itself' do
      it 'registers an offense and does not autocorrect a subclass' do
        expect_offense(<<~RUBY)
          class Foo < Bar
            def memoized_method
              strong_memoize(:memoized_method) do
              ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Use `strong_memoize_attr`, instead of using `strong_memoize` directly.
                'This is a memoized method'
              end
            end
          end
        RUBY

        expect_no_corrections
      end

      it 'registers an offense and does not autocorrect a concern' do
        expect_offense(<<~RUBY)
          module Foo
            extend ActiveSupport::Concern

            def memoized_method
              strong_memoize(:memoized_method) do
              ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Use `strong_memoize_attr`, instead of using `strong_memoize` directly.
                'This is a memoized method'
              end
            end
          end
        RUBY

        expect_no_corrections
      end

      it 'registers an offense and does not autocorrect a method defined in a block' do
        expect_offense(<<~RUBY)
          class Foo
            include Gitlab::Utils::StrongMemoize

            helpers do
              def memoized_method
                strong_memoize(:memoized_method) do
                ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Use `strong_memoize_attr`, instead of using `strong_memoize` directly.
                  'This is a memoized method'
                end
              end
            end
          end
        RUBY

        expect_no_corrections
      end

      it 'registers an offense and does not autocorrect a method in class << self' do
        expect_offense(<<~RUBY)
          class Foo
            include Gitlab::Utils::StrongMemoize

            class << self
              def memoized_method
                strong_memoize(:memoized_method) do
                ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Use `strong_memoize_attr`, instead of using `strong_memoize` directly.
                  'This is a memoized method'
                end
              end
            end
          end
        RUBY

        expect_no_corrections
      end

      it 'registers an offense and does not autocorrect a method outside any class or module' do
        expect_offense(<<~RUBY)
          def memoized_method
            strong_memoize(:memoized_method) do
            ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Use `strong_memoize_attr`, instead of using `strong_memoize` directly.
              'This is a memoized method'
            end
          end
        RUBY

        expect_no_corrections
      end
    end
  end

  context 'when strong_memoize() is not the entire body of the method' do
    it 'registers an offense and does not autocorrect' do
      expect_offense(<<~RUBY)
        class Foo
          def memoized_method
            msg = 'This is a memoized method'

            strong_memoize(:memoized_method) do
            ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Use `strong_memoize_attr`, instead of using `strong_memoize` directly.
              msg
            end
          end
        end
      RUBY

      expect_no_corrections
    end
  end

  context 'when strong_memoize() is used in a method with parameters' do
    it 'does not register an offense' do
      expect_no_offenses(<<~RUBY)
        class Foo
          def memoized_method(param)
            strong_memoize(:memoized_method) do
              param.to_s
            end
          end
        end
      RUBY
    end
  end

  context 'when strong_memoize() is used in a singleton method' do
    it 'does not register an offense' do
      expect_no_offenses(<<~RUBY)
        class Foo
          def self.memoized_method
            strong_memoize(:memoized_method) do
              'this is a memoized method'
            end
          end
        end
      RUBY
    end
  end

  context 'when strong_memoize_with() is called without parameters' do
    it 'registers an offense and autocorrects' do
      expect_offense(<<~RUBY)
        class Foo
          include Gitlab::Utils::StrongMemoize

          def memoized_method
            strong_memoize_with(:memoized_method) do
            ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Use `strong_memoize_attr`, instead of using `strong_memoize_with` without parameters.
              'This is a memoized method'
            end
          end
        end
      RUBY

      expect_correction(<<~RUBY)
        class Foo
          include Gitlab::Utils::StrongMemoize

          def memoized_method
            'This is a memoized method'
          end
          strong_memoize_attr :memoized_method
        end
      RUBY
    end
  end

  context 'when strong_memoize_with() is called with parameters' do
    it 'does not register an offense' do
      expect_no_offenses(<<~RUBY)
        class Foo
          def memoized_method(param)
            strong_memoize_with(:memoized_method, param) do
              param.to_s
            end
          end
        end
      RUBY
    end
  end

  context 'with numbered block parameters' do
    it 'does not register an offense' do
      expect_no_offenses(<<~RUBY)
        class Foo
          def memoized_method
            [1].map { _1 }
          end
        end
      RUBY
    end
  end
end

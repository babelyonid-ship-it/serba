# frozen_string_literal: true

require 'rubocop_spec_helper'
require_relative '../../../../rubocop/cop/database/avoid_factory_bot_in_seeds'

RSpec.describe RuboCop::Cop::Database::AvoidFactoryBotInSeeds, feature_category: :database do
  it 'registers an offense for FactoryBot.create' do
    expect_offense(<<~RUBY)
      FactoryBot.create(:project, namespace: group)
      ^^^^^^^^^^ Avoid FactoryBot in database seeds. [...]
    RUBY
  end

  it 'registers an offense for a top-level ::FactoryBot reference' do
    expect_offense(<<~RUBY)
      ::FactoryBot.create_list(:ci_runner, 6)
      ^^^^^^^^^^^^ Avoid FactoryBot in database seeds. [...]
    RUBY
  end

  it 'registers an offense for FactoryBot.build' do
    expect_offense(<<~RUBY)
      FactoryBot.build(:group, name: name)
      ^^^^^^^^^^ Avoid FactoryBot in database seeds. [...]
    RUBY
  end

  it 'registers an offense for nested FactoryBot constants' do
    expect_offense(<<~RUBY)
      FactoryBot::SyntaxRunner.class_eval do
      ^^^^^^^^^^ Avoid FactoryBot in database seeds. [...]
      end
    RUBY
  end

  it 'registers an offense when FactoryBot syntax methods are included' do
    expect_offense(<<~RUBY)
      include FactoryBot::Syntax::Methods
              ^^^^^^^^^^ Avoid FactoryBot in database seeds. [...]
    RUBY
  end

  it 'does not register an offense for direct model creation' do
    expect_no_offenses(<<~RUBY)
      ProjectLabel.create!(title: 'seed', project: project)
    RUBY
  end

  it 'does not register an offense for a namespaced FactoryBot constant' do
    expect_no_offenses(<<~RUBY)
      Foo::FactoryBot.create(:project)
    RUBY
  end
end

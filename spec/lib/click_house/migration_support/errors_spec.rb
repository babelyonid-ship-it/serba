# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe ClickHouse::MigrationSupport::Errors, feature_category: :database do
  describe described_class::Base do
    it 'surrounds the message with blank lines' do
      expect(described_class.new('Something failed').message).to eq("\n\nSomething failed\n\n")
    end

    it 'uses the class name when there is no message' do
      expect(described_class.new.message).to eq(described_class.name)
    end
  end

  shared_examples 'a migration error with an optional argument' do |argument:, with_argument:, without_argument:|
    it 'includes the argument in the message' do
      expect(described_class.new(argument).message).to eq("\n\n#{with_argument}\n\n")
    end

    it 'uses a default message without the argument' do
      expect(described_class.new.message).to eq("\n\n#{without_argument}\n\n")
    end
  end

  describe described_class::IllegalMigrationNameError do
    it_behaves_like 'a migration error with an optional argument',
      argument: 'Bad-Name',
      with_argument: "Illegal name for migration file: Bad-Name\n\t" \
        "(only lower case letters, numbers, and '_' allowed).",
      without_argument: 'Illegal name for migration.'
  end

  describe described_class::DuplicateMigrationVersionError do
    it_behaves_like 'a migration error with an optional argument',
      argument: 1,
      with_argument: 'Multiple migrations have the version number 1.',
      without_argument: 'Duplicate migration version error.'
  end

  describe described_class::DuplicateMigrationNameError do
    it_behaves_like 'a migration error with an optional argument',
      argument: 'create_events',
      with_argument: 'Multiple migrations have the name create_events.',
      without_argument: 'Duplicate migration name.'
  end

  describe described_class::UnknownMigrationVersionError do
    it_behaves_like 'a migration error with an optional argument',
      argument: 1,
      with_argument: 'No migration with version number 1.',
      without_argument: 'Unknown migration version.'
  end
end

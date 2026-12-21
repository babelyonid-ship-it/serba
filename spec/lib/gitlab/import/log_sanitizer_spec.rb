# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Import::LogSanitizer, feature_category: :importers do
  describe '.external_identifiers' do
    it 'keeps identifiers that are not free text' do
      identifiers = {
        object_type: 'issue', iid: 1, issuable_type: 'Issue', note_id: 2, noteable_type: 'MergeRequest',
        noteable_iid: 3, event: 'closed', oid: 'abc', size: 4
      }

      expect(described_class.external_identifiers(identifiers)).to eq(identifiers)
    end

    it 'drops free-text and personal identifiers #security' do
      identifiers = {
        iid: 1, title: 'Secret title', tag: 'v1.0', login: 'octocat', requested_reviewers: ['octocat'], other: 'x'
      }

      expect(described_class.external_identifiers(identifiers)).to eq(iid: 1)
    end

    it 'drops an id that is not an Integer #security' do
      expect(described_class.external_identifiers({ object_type: 'protected_branch', id: 'main' }))
        .to eq(object_type: 'protected_branch')
    end

    it 'keeps the type of the keys' do
      expect(described_class.external_identifiers({ 'db_id' => 1, 'tag' => 'v1.0' })).to eq('db_id' => 1)
    end

    it 'returns nil without identifiers' do
      expect(described_class.external_identifiers(nil)).to be_nil
    end
  end

  describe '.validation_errors' do
    it 'logs the attribute and error type of each error #security' do
      label = Label.new(title: 'Secret title')
      label.errors.add(:title, :too_long, count: 255)
      label.errors.add(:base, 'Secret title is already taken')

      expect(described_class.validation_errors(label.errors)).to match_array(['title: too_long', 'base: invalid'])
    end
  end

  describe '.exception_message' do
    it 'returns the sanitized validation errors of a RecordInvalid #security' do
      label = Label.new(title: 'Secret title')
      label.errors.add(:base, 'Secret title is already taken')

      expect(described_class.exception_message(ActiveRecord::RecordInvalid.new(label)))
        .to eq('Validation failed: base: invalid')
    end

    it 'returns the message of a RecordInvalid without a record' do
      expect(described_class.exception_message(ActiveRecord::RecordInvalid.new)).to eq('Record invalid')
    end

    it 'returns the message of other exceptions' do
      expect(described_class.exception_message(StandardError.new('some error'))).to eq('some error')
    end
  end
end

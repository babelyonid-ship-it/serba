# frozen_string_literal: true

require 'spec_helper'
require_migration!

RSpec.describe RemoveProjectsMarkedForDeletionByUserIdFk, feature_category: :database do
  let(:connection) { described_class.new.connection }

  def key_exists?
    connection.foreign_key_exists?(:projects, :users, column: :marked_for_deletion_by_user_id)
  end

  def add_key(name)
    return if key_exists?

    connection.execute(<<~SQL)
      ALTER TABLE projects ADD CONSTRAINT #{name}
        FOREIGN KEY (marked_for_deletion_by_user_id) REFERENCES users(id) ON DELETE SET NULL
    SQL
  end

  describe '#up' do
    context 'when the key fk_0a31cca0b8 is present' do
      before do
        add_key('fk_0a31cca0b8')
      end

      it 'removes the key and keeps the column and the index', :aggregate_failures do
        migrate!

        expect(key_exists?).to be(false)
        expect(connection.column_exists?(:projects, :marked_for_deletion_by_user_id)).to be(true)
        expect(connection.index_exists?(:projects, :marked_for_deletion_by_user_id,
          name: 'index_projects_on_marked_for_deletion_by_user_id')).to be(true)
      end
    end

    context 'when the key has another name' do
      before do
        add_key('fk_25d8780d11')
      end

      it 'removes the key' do
        migrate!

        expect(key_exists?).to be(false)
      end
    end

    context 'when there is no key on the column' do
      before do
        connection.remove_foreign_key(:projects, :users, column: :marked_for_deletion_by_user_id) if key_exists?
      end

      it 'does nothing', :aggregate_failures do
        expect { migrate! }.not_to raise_error

        expect(key_exists?).to be(false)
      end
    end
  end

  describe '#down' do
    it 'is a no-op and leaves no key on the column' do
      migrate!
      schema_migrate_down!

      expect(key_exists?).to be(false)
    end
  end
end

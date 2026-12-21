# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GroupWikiRepository, feature_category: :wiki do
  describe 'associations' do
    it { is_expected.to belong_to(:shard) }
    it { is_expected.to belong_to(:group) }
  end

  describe 'validations' do
    it { is_expected.to validate_presence_of(:shard) }
    it { is_expected.to validate_presence_of(:group) }
    it { is_expected.to validate_presence_of(:disk_path) }

    context 'with uniqueness' do
      subject { described_class.new(shard: build(:shard), group: build(:group), disk_path: 'path') }

      it { is_expected.to validate_uniqueness_of(:group) }
      it { is_expected.to validate_uniqueness_of(:disk_path) }
    end
  end

  describe 'Geo replication', feature_category: :geo_replication do
    describe 'associations' do
      it 'has one verification state table class' do
        is_expected
          .to have_one(:group_wiki_repository_state)
          .class_name('Geo::GroupWikiRepositoryState')
          .inverse_of(:group_wiki_repository)
          .autosave(false)
      end
    end

    include_examples 'a verifiable model for verification state' do
      let_it_be(:group) { create(:group) }

      let(:verifiable_model_record) { build(:group_wiki_repository, group: group) }
      let(:unverifiable_model_record) { nil }
    end

    describe 'replication/verification' do
      let_it_be(:group_1) { create(:group, organization: create(:organization)) }
      let_it_be(:group_2) { create(:group, organization: create(:organization)) }
      let_it_be(:nested_group_1) { create(:group, parent: group_1) }

      # Wiki for the root group
      let_it_be(:first_replicable_and_in_selective_sync) do
        create(:group_wiki_repository, group: group_1)
      end

      # Wiki for a subgroup
      let_it_be(:second_replicable_and_in_selective_sync) do
        create(:group_wiki_repository, group: nested_group_1)
      end

      # Wiki in a shard name that doesn't actually exist
      let_it_be(:last_replicable_and_not_in_selective_sync) do
        create(:group_wiki_repository, group: group_2, shard_name: 'broken')
      end

      include_examples 'Geo Framework selective sync behavior'
    end

    describe '.selective_sync_scope with namespace selection' do
      let_it_be_with_reload(:node) { create(:geo_node) }
      let_it_be(:selected_group) { create(:group) }
      let_it_be(:descendant_group) { create(:group, parent: create(:group, parent: selected_group)) }
      let_it_be(:selected_wiki) { create(:group_wiki_repository, group: selected_group) }
      let_it_be(:descendant_wiki) { create(:group_wiki_repository, group: descendant_group) }
      let_it_be(:outside_wiki) { create(:group_wiki_repository, group: create(:group)) }

      subject(:scope) { described_class.selective_sync_scope(node) }

      it 'includes wikis in selected and descendant groups and excludes others' do
        node.update!(selective_sync_type: 'namespaces', namespaces: [selected_group])

        aggregate_failures do
          expect(scope.to_sql).not_to match(/RECURSIVE/i)
          expect(scope).to contain_exactly(selected_wiki, descendant_wiki)
        end
      end

      it 'includes wikis from every selected tree' do
        other_selected_group = create(:group)
        other_selected_wiki = create(:group_wiki_repository, group: other_selected_group)
        node.update!(selective_sync_type: 'namespaces', namespaces: [selected_group, other_selected_group])

        expect(scope).to contain_exactly(selected_wiki, descendant_wiki, other_selected_wiki)
      end

      it 'returns nothing without querying wikis when no namespace is selected' do
        node.update!(selective_sync_type: 'namespaces', namespaces: [])

        recorder = ActiveRecord::QueryRecorder.new { expect(scope.to_a).to be_empty }

        expect(recorder.log.grep(/FROM "group_wiki_repositories"/)).to be_empty
      end

      it 'uses traversal_ids when exactly MAX_PLUCK namespaces are selected' do
        stub_const("#{described_class}::MAX_PLUCK", 1)
        node.update!(selective_sync_type: 'namespaces', namespaces: [selected_group])

        aggregate_failures do
          expect(scope.to_sql).not_to match(/RECURSIVE/i)
          expect(scope).to contain_exactly(selected_wiki, descendant_wiki)
        end
      end

      it 'falls back to the recursive CTE when more than MAX_PLUCK namespaces are selected' do
        stub_const("#{described_class}::MAX_PLUCK", 1)
        node.update!(selective_sync_type: 'namespaces', namespaces: [selected_group, create(:group)])

        aggregate_failures do
          expect(scope.to_sql).to match(/RECURSIVE/i)
          expect(scope).to contain_exactly(selected_wiki, descendant_wiki)
        end
      end
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Database::NamespaceProjectIdsEachBatch, feature_category: :database do
  let_it_be(:group) { create(:group) }

  let_it_be(:subgroup) { create(:group, parent: group) }

  let_it_be(:subsubgroup1) { create(:group, parent: subgroup) }
  let_it_be(:subsubgroup2) { create(:group, parent: subgroup) }
  let_it_be(:subsubgroup3) { create(:group, parent: subgroup) }

  let_it_be(:project1) { create(:project, namespace: group) }
  let_it_be(:project2) { create(:project, namespace: group) }
  let_it_be(:project3) { create(:project, namespace: subsubgroup2) }
  let_it_be(:project4) { create(:project, namespace: subsubgroup3) }
  let_it_be(:project5) { create(:project, namespace: subsubgroup3) }

  before do
    another_group = create(:group)
    create(:project, namespace: another_group) # This won't be returned
  end

  it 'returns the correct project IDs' do
    expect(
      described_class.new(group_id: group.id).execute
    ).to match_array([project1.id, project2.id, project3.id, project4.id, project5.id])
  end

  context 'when passed an optional resolver' do
    it 'returns the correct project IDs filtered by resolver' do
      resolver = ->(batch) {
        Project.where(id: batch).where(path: [project1.path, project2.path]).pluck_primary_key
      }
      expect(
        described_class.new(group_id: group.id, resolver: resolver).execute
      ).to match_array([project1.id, project2.id])
    end
  end

  describe '#each_batch' do
    let(:batches) { [] }

    it 'yields full batches that span subgroups', :aggregate_failures do
      described_class.new(group_id: group.id, batch_size: 2).each_batch { |project_ids| batches << project_ids }

      expect(batches.map(&:size)).to eq([2, 2, 1])
      expect(batches.flatten).to match_array([project1.id, project2.id, project3.id, project4.id, project5.id])
    end

    it 'yields only the project ids the resolver returns' do
      resolver = ->(batch) { Project.where(id: batch).where(path: [project1.path, project3.path]).pluck_primary_key }

      described_class.new(group_id: group.id, resolver: resolver, batch_size: 2)
        .each_batch { |project_ids| batches << project_ids }

      expect(batches).to contain_exactly(match_array([project1.id, project3.id]))
    end

    it 'queries the projects of one namespace at a time', :aggregate_failures do
      recorder = ActiveRecord::QueryRecorder.new { described_class.new(group_id: group.id).each_batch { |_ids| nil } }

      expect(recorder.log).to include(a_string_matching(/"projects"."namespace_id" = /))
      expect(recorder.log).not_to include(a_string_matching(/"projects"."namespace_id" IN \(/))
    end

    it 'yields nothing when the subgroups have no projects' do
      described_class.new(group_id: subsubgroup1.id).each_batch { |project_ids| batches << project_ids }

      expect(batches).to be_empty
    end

    it 'yields nothing without a group id' do
      described_class.new(group_id: nil).each_batch { |project_ids| batches << project_ids }

      expect(batches).to be_empty
    end
  end
end

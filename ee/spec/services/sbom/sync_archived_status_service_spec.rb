# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Sbom::SyncArchivedStatusService, feature_category: :dependency_management do
  let_it_be(:project) { create(:project, :archived) }
  let_it_be(:sbom_occurrence) { create(:sbom_occurrence, archived: false, project: project) }
  let_it_be(:sbom_occurrence_2) { create(:sbom_occurrence, archived: false, project: project) }

  let(:project_id) { project.id }

  subject(:sync) { described_class.new(project_id).execute }

  it 'updates sbom_occurrences.archived' do
    expect { sync }.to change { sbom_occurrence.reload.archived }.from(false).to(true)
      .and change { sbom_occurrence_2.reload.archived }.from(false).to(true)
  end

  context 'when project parent group is archived' do
    let_it_be(:archived_group) { create(:group, :archived) }
    let_it_be(:project) { create(:project, group: archived_group, archived: false) }
    let_it_be(:sbom_occurrence) { create(:sbom_occurrence, archived: false, project: project) }
    let_it_be(:sbom_occurrence_2) { create(:sbom_occurrence, archived: false, project: project) }

    it 'marks occurrences as archived due to ancestor' do
      expect { sync }.to change { sbom_occurrence.reload.archived }.from(false).to(true)
        .and change { sbom_occurrence_2.reload.archived }.from(false).to(true)
    end
  end

  context 'when project has multiple batches of sbom_occurrences' do
    before do
      stub_const("#{described_class}::BATCH_SIZE", 1)
    end

    it 'updates all sbom_occurrences in batches' do
      expect { sync }.to change { sbom_occurrence.reload.archived }.from(false).to(true)
        .and change { sbom_occurrence_2.reload.archived }.from(false).to(true)
    end
  end

  context 'when project is not archived' do
    let_it_be(:project) { create(:project) }
    let_it_be(:sbom_occurrence) { create(:sbom_occurrence, archived: true, project: project) }
    let_it_be(:sbom_occurrence_2) { create(:sbom_occurrence, archived: true, project: project) }

    it 'marks occurrences as unarchived' do
      expect { sync }.to change { sbom_occurrence.reload.archived }.from(true).to(false)
        .and change { sbom_occurrence_2.reload.archived }.from(true).to(false)
    end

    it 'only updates occurrences that are still archived' do
      expect(occurrence_updates).to be_present.and all(include('"sbom_occurrences"."archived" != FALSE'))
    end
  end

  it 'only updates occurrences that are not archived yet' do
    expect(occurrence_updates).to be_present.and all(include('"sbom_occurrences"."archived" != TRUE'))
  end

  context 'when no occurrence changes' do
    before do
      Sbom::Occurrence.id_in([sbom_occurrence, sbom_occurrence_2]).update_all(archived: true)
    end

    it 'does not update the occurrences' do
      expect(occurrence_updates).to be_empty
    end
  end

  describe 'Elasticsearch reindexing', :elastic_helpers do
    let_it_be(:occurrence_ref) { create(:sbom_occurrence_ref, project: project, occurrence: sbom_occurrence) }
    let(:reindex) { sync }

    it_behaves_like 'tracks sbom occurrence refs for reindexing'

    context 'when no occurrence changes' do
      before do
        stub_ee_application_setting(elasticsearch_indexing: true)
        set_elasticsearch_migration_to(:create_sbom_occurrence_refs_index)
        Sbom::Occurrence.id_in([sbom_occurrence, sbom_occurrence_2]).update_all(archived: true)
      end

      it 'does not track the occurrence refs' do
        expect(::Elastic::ProcessBookkeepingService).not_to receive(:track!)

        reindex
      end
    end

    context 'when some occurrences already have the archived status' do
      let_it_be(:archived_occurrence) { create(:sbom_occurrence, archived: true, project: project) }
      let_it_be(:archived_occurrence_ref) do
        create(:sbom_occurrence_ref, project: project, occurrence: archived_occurrence)
      end

      before do
        stub_ee_application_setting(elasticsearch_indexing: true)
        set_elasticsearch_migration_to(:create_sbom_occurrence_refs_index)
        stub_const("#{described_class}::BATCH_SIZE", 1)
      end

      it 'tracks only the refs of the occurrences that changed' do
        tracked = []
        allow(::Elastic::ProcessBookkeepingService).to receive(:track!) { |*refs| tracked.concat(refs) }

        reindex

        expect(tracked).to contain_exactly(occurrence_ref)
      end
    end
  end

  context 'when project does not exist with id' do
    let(:project_id) { non_existing_record_id }

    it 'does not raise' do
      expect { sync }.not_to raise_error
    end
  end

  context 'when lease is taken' do
    include ExclusiveLeaseHelpers

    let_it_be(:other_project) { create(:project) }

    let(:lease_key) { Sbom::Ingestion.project_lease_key(project_id) }

    before do
      # Speed up retries to avoid long-running tests
      stub_const("#{described_class}::LEASE_TRY_AFTER", 0.01)
      stub_exclusive_lease_taken(lease_key)
    end

    it 'does not permit parallel execution on the same project' do
      expect { sync }.to raise_error(Gitlab::ExclusiveLeaseHelpers::FailedToObtainLockError)
                          .and not_change { sbom_occurrence.reload.archived }
    end

    it 'allows parallel execution on different projects' do
      expect { described_class.new(other_project.id).execute }.not_to raise_error
    end
  end

  def occurrence_updates
    ActiveRecord::QueryRecorder.new { sync }.log.select { |sql| sql.start_with?('UPDATE "sbom_occurrences"') }
  end
end

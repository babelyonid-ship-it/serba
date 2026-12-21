# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Sbom::ProcessGroupArchivedEventsWorker, feature_category: :dependency_management, type: :job do
  let_it_be(:group) { create(:group) }
  let_it_be(:subgroup) { create(:group, parent: group) }
  let_it_be(:project_with_occurrences) { create(:project, group: group) }
  let_it_be(:project_without_occurrences) { create(:project, group: group) }
  let_it_be(:nested_project_with_occurrences) { create(:project, group: subgroup) }
  let_it_be(:project_outside_group) { create(:project) }

  let(:group_id) { group.id }
  let(:root_namespace_id) { group.id }
  let(:event) do
    ::Namespaces::Groups::GroupArchivedEvent.new(data: { group_id: group_id, root_namespace_id: root_namespace_id })
  end

  let(:scheduled) { { ids: [], contexts: [] } }

  subject(:use_event) { consume_event(subscriber: described_class, event: event) }

  before_all do
    [project_with_occurrences, nested_project_with_occurrences, project_outside_group].each do |project|
      create(:sbom_occurrence, project: project)
    end
  end

  before do
    allow(Sbom::SyncProjectArchivedStatusWorker)
      .to receive(:bulk_perform_async_with_contexts)
      .and_wrap_original do |method, projects, arguments_proc:, context_proc:|
        scheduled[:ids].concat(projects.map(&arguments_proc))
        scheduled[:contexts].concat(projects.map(&context_proc))

        method.call(projects, arguments_proc: arguments_proc, context_proc: context_proc)
      end
  end

  it_behaves_like 'worker with data consistency', described_class, data_consistency: :always
  it_behaves_like 'subscribes to event'

  shared_examples 'schedules a sync for each project with occurrences' do
    it 'schedules the project sync worker with project ids and contexts', :aggregate_failures do
      use_event

      expected_projects = [project_with_occurrences, nested_project_with_occurrences]

      expect(scheduled[:ids]).to match_array(expected_projects.map(&:id))
      expect(scheduled[:contexts]).to match_array(expected_projects.map { |project| { project: project } })
    end
  end

  shared_examples 'schedules no project syncs' do
    it 'does not schedule the project sync worker' do
      use_event

      expect(scheduled[:ids]).to be_empty
    end
  end

  it_behaves_like 'schedules a sync for each project with occurrences'

  it 'does not run the group sync service' do
    expect(Sbom::SyncGroupArchivedStatusService).not_to receive(:new)

    use_event
  end

  context 'when the projects span several batches' do
    before do
      stub_const("#{described_class}::BATCH_SIZE", 1)
    end

    it_behaves_like 'schedules a sync for each project with occurrences'
  end

  it 'keeps the number of queries constant as projects are added' do
    # Warm up caches so the control counts only the queries each event runs.
    consume_event(subscriber: described_class, event: event)
    control = ActiveRecord::QueryRecorder.new { consume_event(subscriber: described_class, event: event) }

    create(:sbom_occurrence, project: create(:project, group: group))
    create(:project, group: subgroup)

    expect { use_event }.not_to exceed_query_limit(control)
  end

  context 'when no project in the group has occurrences' do
    let_it_be(:group_without_occurrences) { create(:group) }
    let_it_be(:project_in_group_without_occurrences) { create(:project, group: group_without_occurrences) }

    let(:group_id) { group_without_occurrences.id }
    let(:root_namespace_id) { group_without_occurrences.id }

    it_behaves_like 'schedules no project syncs'
  end

  context 'when the group does not exist' do
    let(:group_id) { non_existing_record_id }
    let(:root_namespace_id) { non_existing_record_id }

    it_behaves_like 'schedules no project syncs'
  end

  context 'when the flag is enabled for another root namespace' do
    before do
      stub_feature_flags(sync_sbom_archived_status_per_project: create(:group))
    end

    it 'delegates to SyncGroupArchivedStatusService' do
      expect(Sbom::SyncGroupArchivedStatusService).to receive(:new).with(group.id).and_call_original

      use_event
    end
  end

  context 'when a subgroup is archived and the flag is enabled for its root namespace' do
    let(:group_id) { subgroup.id }

    before do
      stub_feature_flags(sync_sbom_archived_status_per_project: group)
    end

    it 'schedules a sync for each project with occurrences in the subgroup' do
      use_event

      expect(scheduled[:ids]).to contain_exactly(nested_project_with_occurrences.id)
    end
  end

  context 'when sync_sbom_archived_status_per_project is disabled' do
    before do
      stub_feature_flags(sync_sbom_archived_status_per_project: false)
    end

    it 'delegates to SyncGroupArchivedStatusService' do
      expect(Sbom::SyncGroupArchivedStatusService).to receive(:new).with(group.id).and_call_original

      use_event
    end

    it_behaves_like 'schedules no project syncs'

    context 'when the group does not exist' do
      let(:group_id) { non_existing_record_id }
      let(:root_namespace_id) { non_existing_record_id }

      it 'still calls SyncGroupArchivedStatusService' do
        expect(Sbom::SyncGroupArchivedStatusService).to receive(:new).with(non_existing_record_id).and_call_original

        use_event
      end
    end
  end
end

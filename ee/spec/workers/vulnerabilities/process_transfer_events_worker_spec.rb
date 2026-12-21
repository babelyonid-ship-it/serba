# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Vulnerabilities::ProcessTransferEventsWorker, feature_category: :vulnerability_management, type: :job do
  let_it_be(:old_group) { create(:group) }
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, :with_vulnerability, group: group) }
  let_it_be(:vulnerability_statistic) { create(:vulnerability_statistic, :grade_f, project: project) }
  let_it_be(:other_project) { create(:project, :with_vulnerability, group: group) }
  let_it_be(:other_vulnerability_statistic) { create(:vulnerability_statistic, :grade_f, project: other_project) }
  let_it_be(:project_without_vulnerabilities) { create(:project, group: group) }

  let(:project_event) do
    ::Projects::ProjectTransferedEvent.new(data: {
      project_id: project.id,
      old_namespace_id: old_group.id,
      old_root_namespace_id: old_group.id,
      new_namespace_id: group.id,
      new_root_namespace_id: group.id
    })
  end

  let(:group_event) do
    ::Groups::GroupTransferedEvent.new(data: {
      group_id: group.id,
      old_root_namespace_id: old_group.id,
      new_root_namespace_id: group.id
    })
  end

  it_behaves_like 'worker with data consistency', described_class, data_consistency: :always

  it 'has a concurrency limit' do
    expect(described_class.get_concurrency_limit).to eq(10)
  end

  subject(:use_event) { consume_event(subscriber: described_class, event: event) }

  context 'when the associated project has vulnerabilities' do
    context 'when a project transfered event is published', :sidekiq_inline do
      let(:event) { project_event }

      it_behaves_like 'subscribes to event'

      it 'enqueues a vulnerability reads and statistics traversal ids update job for the project id' do
        expect(Vulnerabilities::UpdateNamespaceIdsOfVulnerabilityReadsWorker).to receive(:bulk_perform_async).with(
          [[project.id]]
        )
        expect(Vulnerabilities::UpdateTraversalIdsOfVulnerabilityStatisticWorker).to receive(:bulk_perform_async).with(
          [[project.id]]
        )

        use_event
      end
    end

    context 'when a group transfered event is published', :sidekiq_inline do
      let(:event) { group_event }

      it_behaves_like 'subscribes to event'

      it 'enqueues a vulnerability reads namespace id update job for each project id belonging to the namespace id' do
        expect(Vulnerabilities::UpdateNamespaceIdsOfVulnerabilityReadsWorker).to receive(:bulk_perform_async).with(
          match_array([[project.id], [other_project.id]])
        )

        use_event
      end

      it 'enqueues a vulnerability stat traversal ids update job for each project id belonging in the group' do
        expect(Vulnerabilities::UpdateTraversalIdsOfVulnerabilityStatisticWorker).to receive(:bulk_perform_async).with(
          match_array([[project.id], [other_project.id]])
        )

        use_event
      end
    end
  end

  context 'when has_vulnerabilities is false for projects that have records' do
    let_it_be(:records_group) { create(:group) }
    let_it_be(:records_subgroup) { create(:group, parent: records_group) }

    let_it_be(:project_with_reads) do
      create(:project, group: records_group).tap do |project|
        create(:vulnerability_read, project: project)
        project.project_setting.update!(has_vulnerabilities: false)
      end
    end

    let_it_be(:subgroup_project_with_statistic) do
      create(:project, group: records_subgroup).tap do |project|
        create(:vulnerability_statistic, project: project)
        project.project_setting.update!(has_vulnerabilities: false)
      end
    end

    let_it_be(:project_without_records) { create(:project, group: records_group) }

    let(:reads_worker) { Vulnerabilities::UpdateNamespaceIdsOfVulnerabilityReadsWorker }
    let(:statistics_worker) { Vulnerabilities::UpdateTraversalIdsOfVulnerabilityStatisticWorker }
    let(:scheduled) { Hash.new { |hash, worker| hash[worker] = [] } }

    before do
      [reads_worker, statistics_worker].each do |worker|
        allow(worker).to receive(:bulk_perform_async) { |args| scheduled[worker] << args }
      end
    end

    context 'when a project transfered event is published for a project with reads only' do
      let(:event) do
        ::Projects::ProjectTransferedEvent.new(data: {
          project_id: project_with_reads.id,
          old_namespace_id: old_group.id,
          old_root_namespace_id: old_group.id,
          new_namespace_id: records_group.id,
          new_root_namespace_id: records_group.id
        })
      end

      it 'schedules the reads job and no statistics job', :aggregate_failures do
        use_event

        expect(scheduled[reads_worker]).to contain_exactly([[project_with_reads.id]])
        expect(statistics_worker).not_to have_received(:bulk_perform_async)
      end
    end

    context 'when a group transfered event is published' do
      let(:event) do
        ::Groups::GroupTransferedEvent.new(data: {
          group_id: records_group.id,
          old_root_namespace_id: old_group.id,
          new_root_namespace_id: records_group.id
        })
      end

      it 'schedules reads for projects with reads and statistics for subgroup projects with a statistics row',
        :aggregate_failures do
        use_event

        expect(scheduled[reads_worker].flatten).to contain_exactly(project_with_reads.id)
        expect(scheduled[statistics_worker].flatten).to contain_exactly(subgroup_project_with_statistic.id)
      end

      it 'keeps the number of queries constant as projects are added' do
        consume_event(subscriber: described_class, event: event)
        control = ActiveRecord::QueryRecorder.new { consume_event(subscriber: described_class, event: event) }

        create(:project, group: records_group).tap { |project| create(:vulnerability_read, project: project) }
        create(:project, group: records_subgroup).tap { |project| create(:vulnerability_statistic, project: project) }

        expect { use_event }.not_to exceed_query_limit(control)
      end

      it 'checks the projects of several subgroups in one batch' do
        allow(Vulnerabilities::ProjectIdsWithRecords).to receive(:for_project_ids).and_call_original

        use_event

        expect(Vulnerabilities::ProjectIdsWithRecords).to have_received(:for_project_ids).once
      end

      it 'queries the projects of one namespace at a time', :aggregate_failures do
        recorder = ActiveRecord::QueryRecorder.new { use_event }

        expect(recorder.log).to include(a_string_matching(/"projects"."namespace_id" = /))
        expect(recorder.log).not_to include(a_string_matching(/"projects"."namespace_id" IN \(/))
      end

      context 'when the projects span several batches' do
        before do
          stub_const("#{described_class}::BATCH_SIZE", 1)
        end

        it 'schedules each batch separately and skips batches without records', :aggregate_failures do
          use_event

          expect(scheduled[reads_worker]).to contain_exactly([[project_with_reads.id]])
          expect(scheduled[statistics_worker]).to contain_exactly([[subgroup_project_with_statistic.id]])
        end
      end
    end
  end

  context 'when a group transfered event queues jobs' do
    let(:event) { group_event }
    let(:workers) do
      [Vulnerabilities::UpdateNamespaceIdsOfVulnerabilityReadsWorker,
        Vulnerabilities::UpdateTraversalIdsOfVulnerabilityStatisticWorker]
    end

    it 'queues each job in the context of its project' do
      use_event

      workers.each do |worker|
        expect(worker.jobs).to contain_exactly(
          include('args' => [project.id], 'meta.project' => project.full_path),
          include('args' => [other_project.id], 'meta.project' => other_project.full_path)
        )
      end
    end

    it 'loads the project routes for the job contexts once per batch' do
      consume_event(subscriber: described_class, event: event)
      control = ActiveRecord::QueryRecorder.new { consume_event(subscriber: described_class, event: event) }

      create(:project, :with_vulnerability, group: group)

      expect { use_event }.not_to exceed_query_limit(control)
    end
  end

  context 'when the transferred group no longer exists', :sidekiq_inline do
    let(:event) do
      ::Groups::GroupTransferedEvent.new(data: {
        group_id: non_existing_record_id,
        old_root_namespace_id: old_group.id,
        new_root_namespace_id: group.id
      })
    end

    it 'does not enqueue any update job' do
      expect(Vulnerabilities::UpdateNamespaceIdsOfVulnerabilityReadsWorker).not_to receive(:bulk_perform_async)
      expect(Vulnerabilities::UpdateTraversalIdsOfVulnerabilityStatisticWorker).not_to receive(:bulk_perform_async)

      use_event
    end
  end

  context 'when the associated project does not have vulnerabilities' do
    let(:project) { project_without_vulnerabilities }

    context 'when a project transfered event is published', :sidekiq_inline do
      let(:event) { project_event }

      it 'does not enqueue jobs to update traversal ids in vulnerability reads and statistics' do
        expect(Vulnerabilities::UpdateNamespaceIdsOfVulnerabilityReadsWorker).not_to receive(:bulk_perform_async)
        expect(Vulnerabilities::UpdateTraversalIdsOfVulnerabilityStatisticWorker).not_to receive(:bulk_perform_async)

        use_event
      end
    end
  end
end

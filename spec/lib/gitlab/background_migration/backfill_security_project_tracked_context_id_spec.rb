# frozen_string_literal: true

require 'spec_helper'

# rubocop:disable RSpec/MultipleMemoizedHelpers -- one table helper per main and sec table the migration touches
RSpec.describe Gitlab::BackgroundMigration::BackfillSecurityProjectTrackedContextId,
  feature_category: :vulnerability_management do
  let(:organizations) { table(:organizations) }
  let(:namespaces) { table(:namespaces) }
  let(:projects) { table(:projects) }
  let(:routes) { table(:routes) }
  let(:users) { table(:users) }
  let(:tracked_contexts) { table(:security_project_tracked_contexts, database: :sec) }
  let(:scanners) { table(:vulnerability_scanners, database: :sec) }
  let(:identifiers) { table(:vulnerability_identifiers, primary_key: :id, database: :sec) }
  let(:occurrences) { table(:vulnerability_occurrences, database: :sec) }
  let(:vulnerabilities) { table(:vulnerabilities, database: :sec) }
  let(:reads) { table(:vulnerability_reads, database: :sec) }
  let(:statistics) { table(:vulnerability_statistics, database: :sec) }
  let(:historical_statistics) { table(:vulnerability_historical_statistics, database: :sec) }

  let!(:organization) { organizations.create!(name: 'organization', path: 'organization') }
  let!(:user) { users.create!(email: 'user@example.com', organization_id: organization.id, projects_limit: 10) }
  let!(:project) { create_project('project') }

  let(:root_refs) { {} }
  let(:sub_batch_size) { 100 }
  let(:start_id) { occurrences.minimum(:id) }
  let(:end_id) { occurrences.maximum(:id) }

  let(:migration) do
    described_class.new(
      start_cursor: [start_id],
      end_cursor: [end_id],
      batch_table: :vulnerability_occurrences,
      batch_column: :id,
      sub_batch_size: sub_batch_size,
      pause_ms: 0,
      connection: SecApplicationRecord.connection
    )
  end

  subject(:perform_migration) { migration.perform }

  before do
    allow(Gitlab::BackgroundMigration::Logger).to receive(:info)
    allow(Gitlab::BackgroundMigration::Logger).to receive(:warn)

    allow(described_class::Repository).to receive(:new).and_wrap_original do |original, full_path, container, **kwargs|
      original.call(full_path, container, **kwargs).tap do |repository|
        allow(repository).to receive(:root_ref) do
          root_ref = root_refs.fetch(container.id, 'main')
          root_ref.is_a?(Exception) ? raise(root_ref) : root_ref
        end
      end
    end
  end

  describe '.health_context_tables' do
    it 'checks every table the job writes to' do
      expect(described_class.health_context_tables).to contain_exactly(
        'vulnerability_occurrences', 'vulnerability_reads', 'security_project_tracked_contexts'
      )
    end
  end

  describe '#perform' do
    context 'when the project has a default context' do
      let!(:default_context) { create_tracked_context(project, 'main', is_default: true) }
      let!(:non_default_context) { create_tracked_context(project, 'feature', is_default: false) }
      let!(:finding) { create_finding(project) }
      let!(:other_finding) { create_finding(project) }

      it 'backfills occurrences and reads with the default context', :aggregate_failures do
        perform_migration

        [finding, other_finding].each do |occurrence, read|
          expect(occurrence.reload.security_project_tracked_context_id).to eq(default_context.id)
          expect(read.reload.security_project_tracked_context_id).to eq(default_context.id)
        end
      end

      it 'does not create contexts or call Gitaly', :aggregate_failures do
        expect(described_class::Repository).not_to receive(:new)

        expect { perform_migration }.not_to change { tracked_contexts.count }
      end

      it 'is idempotent', :aggregate_failures do
        perform_migration

        expect { migration.perform }
          .to not_change { occurrences.order(:id).pluck(:security_project_tracked_context_id) }
          .and not_change { reads.order(:id).pluck(:security_project_tracked_context_id) }
      end

      it 'reads the sub-batch in a materialized CTE' do
        recorder = ActiveRecord::QueryRecorder.new { perform_migration }

        expect(recorder.log).to include(a_string_matching(/WITH "sub_batch" AS MATERIALIZED/))
      end

      it 'updates occurrences and reads with one statement each per sub-batch', :aggregate_failures do
        recorder = ActiveRecord::QueryRecorder.new { perform_migration }

        expect(recorder.log.grep(/\AUPDATE vulnerability_occurrences\b/).size).to eq(1)
        expect(recorder.log.grep(/\AUPDATE vulnerability_reads\b/).size).to eq(1)
      end

      context 'when a sub-batch has more rows than VALUES_SLICE_SIZE' do
        before do
          stub_const("#{described_class}::VALUES_SLICE_SIZE", 1)
        end

        it 'updates occurrences and reads with one statement each per slice', :aggregate_failures do
          recorder = ActiveRecord::QueryRecorder.new { perform_migration }

          expect(recorder.log.grep(/\AUPDATE vulnerability_occurrences\b/).size).to eq(2)
          expect(recorder.log.grep(/\AUPDATE vulnerability_reads\b/).size).to eq(2)
          [finding, other_finding].each do |occurrence, read|
            expect(occurrence.reload.security_project_tracked_context_id).to eq(default_context.id)
            expect(read.reload.security_project_tracked_context_id).to eq(default_context.id)
          end
        end
      end

      it 'keeps the number of queries per sub-batch constant with more projects', :aggregate_failures do
        control_migration = migration
        control = ActiveRecord::QueryRecorder.new(skip_cached: false) { control_migration.perform }

        occurrences.update_all(security_project_tracked_context_id: nil)
        reads.update_all(security_project_tracked_context_id: nil)

        other_projects = Array.new(3) { |index| create_project("other-project-#{index}") }
        other_projects.each do |other_project|
          create_tracked_context(other_project, 'main', is_default: true)
          create_finding(other_project)
        end

        full_range_migration = described_class.new(
          start_cursor: [occurrences.minimum(:id)],
          end_cursor: [occurrences.maximum(:id)],
          batch_table: :vulnerability_occurrences,
          batch_column: :id,
          sub_batch_size: sub_batch_size,
          pause_ms: 0,
          connection: SecApplicationRecord.connection
        )

        expect { full_range_migration.perform }.to issue_same_number_of_queries_as(control)
        expect(occurrences.where(security_project_tracked_context_id: nil)).to be_empty
        expect(reads.where(security_project_tracked_context_id: nil)).to be_empty
      end

      context 'when a read already points at a context' do
        let!(:read_assigned_finding) { create_finding(project, read_context_id: non_default_context.id) }

        it 'backfills the occurrence and leaves the read untouched', :aggregate_failures do
          perform_migration

          occurrence, read = read_assigned_finding

          expect(occurrence.reload.security_project_tracked_context_id).to eq(default_context.id)
          expect(read.reload.security_project_tracked_context_id).to eq(non_default_context.id)
        end
      end

      context 'when only the occurrence already points at a context' do
        let!(:occurrence_assigned_finding) do
          create_finding(project, context_id: non_default_context.id, read_context_id: nil)
        end

        it "backfills the read with the occurrence's context", :aggregate_failures do
          perform_migration

          occurrence, read = occurrence_assigned_finding

          expect(occurrence.reload.security_project_tracked_context_id).to eq(non_default_context.id)
          expect(read.reload.security_project_tracked_context_id).to eq(non_default_context.id)
        end
      end

      context 'when an occurrence has no vulnerability' do
        let!(:orphan_occurrence) { create_occurrence(project) }

        it 'backfills the occurrence', :aggregate_failures do
          perform_migration

          expect(orphan_occurrence.reload.security_project_tracked_context_id).to eq(default_context.id)
          expect(finding.last.reload.security_project_tracked_context_id).to eq(default_context.id)
        end
      end

      context 'when a vulnerability has several occurrences in the sub-batch' do
        let(:vulnerability_id) { finding.last.vulnerability_id }

        context 'when one of them gets the default context' do
          let!(:finding) { create_finding(project, context_id: non_default_context.id, read_context_id: nil) }
          let!(:other_occurrence) { create_occurrence(project, vulnerability_id: vulnerability_id) }

          it 'backfills the read with the default context', :aggregate_failures do
            perform_migration

            expect(other_occurrence.reload.security_project_tracked_context_id).to eq(default_context.id)
            expect(finding.last.reload.security_project_tracked_context_id).to eq(default_context.id)
            expect(Gitlab::BackgroundMigration::Logger).to have_received(:warn).with(
              hash_including(
                message: 'Found vulnerabilities with occurrences in different tracked contexts',
                vulnerability_ids_count: 1,
                vulnerability_ids: [vulnerability_id]
              )
            )
          end
        end

        context 'when a later one already has the default context' do
          let!(:finding) { create_finding(project, context_id: non_default_context.id, read_context_id: nil) }
          let!(:other_occurrence) do
            create_occurrence(project, context_id: default_context.id, vulnerability_id: vulnerability_id)
          end

          it 'backfills the read with the default context' do
            perform_migration

            expect(finding.last.reload.security_project_tracked_context_id).to eq(default_context.id)
          end
        end

        context 'when none of them has the default context' do
          let!(:other_non_default_context) { create_tracked_context(project, 'other', is_default: false) }
          let!(:finding) { create_finding(project, context_id: other_non_default_context.id, read_context_id: nil) }
          let!(:other_occurrence) do
            create_occurrence(project, context_id: non_default_context.id, vulnerability_id: vulnerability_id)
          end

          it 'backfills the read with the context of the lowest occurrence id' do
            perform_migration

            expect(finding.last.reload.security_project_tracked_context_id).to eq(other_non_default_context.id)
          end
        end

        context 'when they have the same context' do
          let!(:other_occurrence) { create_occurrence(project, vulnerability_id: vulnerability_id) }

          it 'does not log a conflict', :aggregate_failures do
            perform_migration

            expect(finding.last.reload.security_project_tracked_context_id).to eq(default_context.id)
            expect(Gitlab::BackgroundMigration::Logger).not_to have_received(:warn)
              .with(hash_including(message: 'Found vulnerabilities with occurrences in different tracked contexts'))
          end
        end
      end

      context 'with statistics rows' do
        let!(:statistic) { create_statistic(project) }
        let!(:historical_statistic) { create_historical_statistic(project, Date.current) }

        it 'does not touch them', :aggregate_failures do
          perform_migration

          expect(statistic.reload.security_project_tracked_context_id).to be_nil
          expect(historical_statistic.reload.security_project_tracked_context_id).to be_nil
        end
      end

      context 'when some rows already point at a context' do
        let!(:assigned_finding) { create_finding(project, context_id: non_default_context.id) }

        it 'leaves them untouched', :aggregate_failures do
          perform_migration

          occurrence, read = assigned_finding

          expect(occurrence.reload.security_project_tracked_context_id).to eq(non_default_context.id)
          expect(read.reload.security_project_tracked_context_id).to eq(non_default_context.id)
          expect(finding.first.reload.security_project_tracked_context_id).to eq(default_context.id)
        end
      end

      context 'when a read has no vulnerability_occurrence_id' do
        let!(:orphan_read) do
          finding.last.tap { |read| read.update!(vulnerability_occurrence_id: nil) }
        end

        it 'backfills the read through vulnerability_id', :aggregate_failures do
          perform_migration

          expect(orphan_read.reload.security_project_tracked_context_id).to eq(default_context.id)
          expect(finding.first.reload.security_project_tracked_context_id).to eq(default_context.id)
          expect(other_finding.last.reload.security_project_tracked_context_id).to eq(default_context.id)
        end
      end

      context 'when the batch covers only part of the rows' do
        let!(:before_finding) { create_finding(project) }
        let!(:inside_finding) { create_finding(project) }
        let!(:after_finding) { create_finding(project) }

        let(:start_id) { inside_finding.first.id }
        let(:end_id) { inside_finding.first.id }

        it 'only backfills rows in the batch range', :aggregate_failures do
          perform_migration

          expect(inside_finding.first.reload.security_project_tracked_context_id).to eq(default_context.id)
          expect(inside_finding.last.reload.security_project_tracked_context_id).to eq(default_context.id)

          [finding, other_finding, before_finding, after_finding].each do |occurrence, read|
            expect(occurrence.reload.security_project_tracked_context_id).to be_nil
            expect(read.reload.security_project_tracked_context_id).to be_nil
          end
        end
      end

      context 'with several sub-batches' do
        let(:sub_batch_size) { 1 }

        it 'backfills every row' do
          perform_migration

          expect(occurrences.where(security_project_tracked_context_id: nil)).to be_empty
          expect(reads.where(security_project_tracked_context_id: nil)).to be_empty
        end
      end
    end

    context 'when the project has multiple default contexts' do
      let!(:first_default) { create_tracked_context(project, 'main', is_default: true) }
      let!(:second_default) { create_tracked_context(project, 'master', is_default: true) }
      let!(:finding) { create_finding(project) }

      it 'uses the lowest id and logs a warning', :aggregate_failures do
        perform_migration

        expect(finding.first.reload.security_project_tracked_context_id).to eq(first_default.id)
        expect(Gitlab::BackgroundMigration::Logger).to have_received(:warn).with(
          hash_including(
            message: 'Found multiple default tracked contexts, using the lowest id',
            Labkit::Fields::GL_PROJECT_ID => project.id,
            tracked_context_ids: [first_default.id, second_default.id]
          )
        )
      end
    end

    context 'when the project has no default context' do
      let!(:finding) { create_finding(project) }
      let!(:statistic) { create_statistic(project) }

      before do
        root_refs[project.id] = 'develop'
      end

      it 'creates a default context from the repository default branch', :aggregate_failures, :freeze_time do
        expect { perform_migration }.to change { tracked_contexts.count }.by(1)

        context = tracked_contexts.find_by!(project_id: project.id)

        expect(context).to have_attributes(
          context_name: 'develop',
          context_type: 1,
          is_default: true,
          state: 2,
          uuid_version: 1,
          traversal_ids: project_namespace(project).traversal_ids,
          created_at: Time.current,
          updated_at: Time.current
        )
        expect(finding.first.reload.security_project_tracked_context_id).to eq(context.id)
        expect(finding.last.reload.security_project_tracked_context_id).to eq(context.id)
        expect(statistic.reload.security_project_tracked_context_id).to be_nil
        expect(Gitlab::BackgroundMigration::Logger).to have_received(:info).with(
          hash_including(
            message: 'Created default tracked context',
            Labkit::Fields::GL_PROJECT_ID => project.id,
            tracked_context_id: context.id,
            default_branch: 'develop'
          )
        )
      end

      it 'reads the default branch with N+1 Gitaly calls allowed' do
        expect(Gitlab::GitalyClient).to receive(:allow_n_plus_1_calls).and_call_original

        perform_migration
      end

      it 'ignores non-default contexts with other names', :aggregate_failures do
        feature_context = create_tracked_context(project, 'feature', is_default: false)

        perform_migration

        expect(feature_context.reload.is_default).to be(false)
        expect(finding.first.reload.security_project_tracked_context_id).not_to eq(feature_context.id)
        expect(tracked_contexts.where(project_id: project.id, is_default: true).pluck(:context_name))
          .to contain_exactly('develop')
      end

      it 'is idempotent', :aggregate_failures do
        perform_migration

        expect { migration.perform }
          .to not_change { tracked_contexts.order(:id).pluck(:id, :updated_at) }
          .and not_change { occurrences.order(:id).pluck(:security_project_tracked_context_id) }
          .and not_change { reads.order(:id).pluck(:security_project_tracked_context_id) }
      end

      context 'when only a default tag context exists' do
        let!(:tag_context) { create_tracked_context(project, 'v1.0', is_default: true, context_type: 2) }

        it 'creates a default branch context', :aggregate_failures do
          expect { perform_migration }.to change { tracked_contexts.count }.by(1)

          expect(finding.first.reload.security_project_tracked_context_id).not_to eq(tag_context.id)
        end
      end

      context 'when the repository has no default branch' do
        before do
          root_refs[project.id] = nil
        end

        it 'falls back to main', :aggregate_failures do
          perform_migration

          context = tracked_contexts.find_by!(project_id: project.id)

          expect(context.context_name).to eq('main')
          expect(finding.first.reload.security_project_tracked_context_id).to eq(context.id)
        end
      end

      context 'when a non-default context exists for the default branch' do
        let!(:branch_context) do
          create_tracked_context(project, 'develop', is_default: false, state: 1, uuid_version: 2)
        end

        it 'promotes it to the default context', :aggregate_failures do
          expect { perform_migration }.not_to change { tracked_contexts.count }

          expect(branch_context.reload).to have_attributes(is_default: true, state: 2, uuid_version: 2)
          expect(finding.first.reload.security_project_tracked_context_id).to eq(branch_context.id)
          expect(finding.last.reload.security_project_tracked_context_id).to eq(branch_context.id)
          expect(Gitlab::BackgroundMigration::Logger).to have_received(:info).with(
            hash_including(
              message: 'Promoted non-default tracked context to default',
              Labkit::Fields::GL_PROJECT_ID => project.id,
              tracked_context_id: branch_context.id,
              default_branch: 'develop'
            )
          )
        end

        context 'when another process changes the context before it is promoted' do
          before do
            race_pending = true

            allow(described_class::SecurityProjectTrackedContext).to receive(:where).and_call_original
            allow(described_class::SecurityProjectTrackedContext).to receive(:where)
              .with(id: branch_context.id, is_default: false)
              .and_wrap_original do |original, *args, **kwargs|
                original.call(*args, **kwargs).tap do |relation|
                  allow(relation).to receive(:update_all).and_return(0) if race_pending
                  race_pending = false
                end
              end
          end

          it 'raises so the batch is retried', :aggregate_failures do
            expect { perform_migration }.to raise_error(described_class::TrackedContextConflictError)
              .and not_change { tracked_contexts.count }

            expect(branch_context.reload.is_default).to be(false)
            expect(finding.first.reload.security_project_tracked_context_id).to be_nil
            expect(finding.last.reload.security_project_tracked_context_id).to be_nil
          end

          it 'promotes the context on retry', :aggregate_failures do
            expect { perform_migration }.to raise_error(described_class::TrackedContextConflictError)
            expect { migration.perform }.not_to change { tracked_contexts.count }

            expect(branch_context.reload).to have_attributes(is_default: true, state: 2)
            expect(finding.first.reload.security_project_tracked_context_id).to eq(branch_context.id)
            expect(finding.last.reload.security_project_tracked_context_id).to eq(branch_context.id)
          end
        end
      end

      context 'when the project has a route' do
        before do
          routes.create!(
            source_id: project.id,
            source_type: 'Project',
            namespace_id: project.project_namespace_id,
            path: 'renamed/project',
            name: 'renamed / project'
          )
        end

        it 'reads the repository at the route path', :aggregate_failures do
          perform_migration

          expect(described_class::Repository).to have_received(:new)
            .with('renamed/project', an_instance_of(described_class::Project), shard: 'default', disk_path: anything)
          expect(tracked_contexts.find_by!(project_id: project.id).context_name).to eq('develop')
        end
      end

      context 'with legacy storage' do
        let!(:project) { create_project('legacy-project', storage_version: 0) }

        it 'reads the repository at the project path', :aggregate_failures do
          perform_migration

          expect(described_class::Repository).to have_received(:new).with(
            'legacy-project/legacy-project', an_instance_of(described_class::Project),
            shard: 'default', disk_path: 'legacy-project/legacy-project'
          )
          expect(finding.first.reload.security_project_tracked_context_id)
            .to eq(tracked_contexts.find_by!(project_id: project.id, is_default: true).id)
        end
      end

      context 'when all occurrences in the batch already point at a context' do
        let!(:feature_context) { create_tracked_context(project, 'feature', is_default: false) }

        before do
          occurrences.where(project_id: project.id).update_all(security_project_tracked_context_id: feature_context.id)
        end

        it "does not create a context or call Gitaly and backfills reads with the occurrence's context",
          :aggregate_failures do
          expect(described_class::Repository).not_to receive(:new)

          expect { perform_migration }.not_to change { tracked_contexts.count }

          expect(finding.last.reload.security_project_tracked_context_id).to eq(feature_context.id)
        end
      end

      context 'when the project does not exist' do
        before do
          projects.where(id: project.id).delete_all
        end

        it 'logs and skips the project', :aggregate_failures do
          expect { perform_migration }.not_to change { tracked_contexts.count }

          expect(finding.first.reload.security_project_tracked_context_id).to be_nil
          expect(finding.last.reload.security_project_tracked_context_id).to be_nil
          expect(Gitlab::BackgroundMigration::Logger).to have_received(:warn).with(
            hash_including(
              message: 'Skipped tracked context backfill because the project does not exist',
              Labkit::Fields::GL_PROJECT_ID => project.id
            )
          )
        end
      end

      context 'when the advisory lock is held by another process' do
        let(:connection) { SecApplicationRecord.connection }
        let(:on_lock) { -> {} }

        before do
          allow(connection).to receive(:select_value).and_call_original
          allow(connection).to receive(:select_value).with(/pg_try_advisory_xact_lock/) do
            on_lock.call
            false
          end
        end

        it 'uses the same lock key as FindOrCreateService' do
          expect { perform_migration }.to raise_error(described_class::TrackedContextLockedError)

          expect(connection).to have_received(:select_value).with(
            "SELECT pg_try_advisory_xact_lock(hashtextextended(" \
              "'security:project_tracked_contexts:#{project.id}:default', 0))"
          )
        end

        it 'raises so the batch is retried', :aggregate_failures do
          expect { perform_migration }.to raise_error(described_class::TrackedContextLockedError)
            .and not_change { tracked_contexts.count }

          expect(finding.first.reload.security_project_tracked_context_id).to be_nil
          expect(finding.last.reload.security_project_tracked_context_id).to be_nil
        end

        context 'when the other process has created the default context' do
          let(:on_lock) { -> { create_tracked_context(project, 'develop', is_default: true) } }

          it 'uses the created context', :aggregate_failures do
            perform_migration

            context = tracked_contexts.find_by!(project_id: project.id, is_default: true)

            expect(tracked_contexts.where(project_id: project.id).count).to eq(1)
            expect(finding.first.reload.security_project_tracked_context_id).to eq(context.id)
          end
        end
      end

      context 'when the default context is created before the lock is obtained' do
        let(:connection) { SecApplicationRecord.connection }

        before do
          allow(connection).to receive(:select_value).and_call_original
          allow(connection).to receive(:select_value).with(/pg_try_advisory_xact_lock/).and_wrap_original do |m, *args|
            create_tracked_context(project, 'develop', is_default: true)
            m.call(*args)
          end
        end

        it 'uses the existing context instead of creating another', :aggregate_failures do
          expect { perform_migration }.to change { tracked_contexts.count }.by(1)

          context = tracked_contexts.find_by!(project_id: project.id)

          expect(finding.first.reload.security_project_tracked_context_id).to eq(context.id)
          expect(Gitlab::BackgroundMigration::Logger).not_to have_received(:info)
            .with(hash_including(message: 'Created default tracked context'))
        end
      end

      context 'when reading the default branch fails' do
        shared_examples 're-raises the error' do |error_class|
          it 're-raises so the batch is retried', :aggregate_failures do
            expect { perform_migration }.to raise_error(error_class)

            expect(tracked_contexts.where(project_id: project.id)).to be_empty
            expect(finding.first.reload.security_project_tracked_context_id).to be_nil
          end
        end

        context 'with a transient Gitaly error' do
          before do
            root_refs[project.id] = Gitlab::Git::CommandTimedOut.new('timed out')
          end

          it_behaves_like 're-raises the error', Gitlab::Git::CommandTimedOut
        end

        context 'with Gitaly unavailable' do
          before do
            root_refs[project.id] = Gitlab::Git::CommandError.new(GRPC::Unavailable.new('Gitaly is down'))
          end

          it_behaves_like 're-raises the error', Gitlab::Git::CommandError
        end

        context 'with a code error' do
          before do
            root_refs[project.id] = NoMethodError.new("undefined method 'foo' for nil")
          end

          it_behaves_like 're-raises the error', NoMethodError
        end

        context 'with a database error while building the project path' do
          before do
            allow_next_found_instance_of(described_class::Project) do |found_project|
              allow(found_project).to receive(:parent).and_raise(ActiveRecord::QueryCanceled, 'statement timeout')
            end
          end

          it_behaves_like 're-raises the error', ActiveRecord::QueryCanceled
        end

        context 'with another repository error' do
          let!(:other_project) { create_project('other-project') }
          let!(:other_finding) { create_finding(other_project) }

          before do
            root_refs[project.id] = Gitlab::Git::CommandError.new('boom')
          end

          it 'logs and skips the project without failing the batch', :aggregate_failures do
            expect { perform_migration }.not_to raise_error

            expect(tracked_contexts.where(project_id: project.id)).to be_empty
            expect(finding.first.reload.security_project_tracked_context_id).to be_nil
            expect(finding.last.reload.security_project_tracked_context_id).to be_nil
            expect(other_finding.first.reload.security_project_tracked_context_id).to be_present
            expect(other_finding.last.reload.security_project_tracked_context_id).to be_present
            expect(Gitlab::BackgroundMigration::Logger).to have_received(:warn).with(
              hash_including(
                message: 'Skipped tracked context backfill after an error reading the default branch',
                Labkit::Fields::GL_PROJECT_ID => project.id,
                Labkit::Fields::ERROR_TYPE => 'Gitlab::Git::CommandError'
              )
            )
          end
        end
      end
    end

    context 'with several projects interleaved in one sub-batch' do
      let!(:other_project) { create_project('other-project') }
      let!(:third_project) { create_project('third-project') }

      let!(:default_context) { create_tracked_context(project, 'main', is_default: true) }
      let!(:third_context) { create_tracked_context(third_project, 'main', is_default: true) }

      let!(:finding) { create_finding(project) }
      let!(:other_finding) { create_finding(other_project) }
      let!(:third_finding) { create_finding(third_project) }
      let!(:second_finding) { create_finding(project) }

      before do
        root_refs[other_project.id] = 'trunk'
      end

      it 'backfills each project with its own context', :aggregate_failures do
        perform_migration

        other_context = tracked_contexts.find_by!(project_id: other_project.id, is_default: true)

        expect(other_context.context_name).to eq('trunk')

        {
          finding => default_context.id,
          second_finding => default_context.id,
          other_finding => other_context.id,
          third_finding => third_context.id
        }.each do |(occurrence, read), context_id|
          expect(occurrence.reload.security_project_tracked_context_id).to eq(context_id)
          expect(read.reload.security_project_tracked_context_id).to eq(context_id)
        end
      end

      it 'updates occurrences and reads of all projects with one statement each', :aggregate_failures do
        recorder = ActiveRecord::QueryRecorder.new { perform_migration }

        expect(recorder.log.grep(/\AUPDATE vulnerability_occurrences\b/).size).to eq(1)
        expect(recorder.log.grep(/\AUPDATE vulnerability_reads\b/).size).to eq(1)
      end

      it 'only reads the default branch of the project without a default context' do
        perform_migration

        expect(described_class::Repository).to have_received(:new).once
      end
    end
  end

  describe 'Repository' do
    let(:container) { described_class::Project.find(project.id) }
    let(:full_path) { container.full_path }
    let(:raw_repository) { instance_double(Gitlab::Git::Repository, root_ref: 'develop') }

    subject(:repository) do
      described_class::Repository.new(full_path, container, shard: 'default', disk_path: '@hashed/ab/cd/abcd')
    end

    before do
      allow(described_class::Repository).to receive(:new).and_call_original
    end

    describe '#root_ref' do
      it 'reads the root ref from the Gitaly repository' do
        expect(Gitlab::Git::Repository).to receive(:new)
          .with('default', '@hashed/ab/cd/abcd.git', "project-#{project.id}", 'project/project', container: container)
          .and_return(raw_repository)

        expect(repository.root_ref).to eq('develop')
      end

      context 'when the repository does not exist' do
        before do
          allow(Gitlab::Git::Repository).to receive(:new).and_return(raw_repository)
          allow(raw_repository).to receive(:root_ref).and_raise(Gitlab::Git::Repository::NoRepository)
        end

        it { expect(repository.root_ref).to be_nil }
      end

      context 'without a full path' do
        let(:full_path) { nil }

        it 'returns nil without calling Gitaly', :aggregate_failures do
          expect(Gitlab::Git::Repository).not_to receive(:new)

          expect(repository.root_ref).to be_nil
        end
      end
    end
  end

  def create_project(path, storage_version: 2)
    namespace = namespaces.create!(name: path, path: path, organization_id: organization.id)
    namespace.update!(traversal_ids: [namespace.id])

    projects.create!(
      name: path,
      path: path,
      namespace_id: namespace.id,
      project_namespace_id: namespace.id,
      organization_id: organization.id,
      storage_version: storage_version
    )
  end

  def project_namespace(project)
    namespaces.find(project.namespace_id)
  end

  def create_tracked_context(project, context_name, is_default:, context_type: 1, state: 2, uuid_version: 1)
    tracked_contexts.create!(
      project_id: project.id,
      context_name: context_name,
      context_type: context_type,
      state: state,
      uuid_version: uuid_version,
      is_default: is_default
    )
  end

  def create_finding(project, context_id: nil, read_context_id: context_id)
    occurrence = create_occurrence(project, context_id: context_id)
    vulnerability = vulnerabilities.create!(
      project_id: project.id,
      author_id: user.id,
      title: 'vulnerability',
      severity: 1,
      report_type: 0,
      finding_id: occurrence.id,
      # Keeps trigger_insert_or_update_vulnerability_reads_from_occurrences from creating the read below.
      present_on_default_branch: false
    )
    occurrence.update!(vulnerability_id: vulnerability.id)
    read = reads.create!(
      project_id: project.id,
      vulnerability_id: vulnerability.id,
      vulnerability_occurrence_id: occurrence.id,
      scanner_id: occurrence.scanner_id,
      report_type: 0,
      severity: 1,
      state: 1,
      uuid: occurrence.uuid,
      traversal_ids: project_namespace(project).traversal_ids,
      security_project_tracked_context_id: read_context_id
    )

    [occurrence, read]
  end

  def create_occurrence(project, context_id: nil, vulnerability_id: nil)
    scanner = scanners.find_or_create_by!(project_id: project.id, external_id: 'sast') do |record|
      record.name = 'sast'
    end
    identifier = identifiers.create!(
      project_id: project.id,
      external_id: SecureRandom.hex,
      external_type: 'cve',
      fingerprint: SecureRandom.hex,
      name: 'CVE-2026-0001'
    )

    occurrences.create!(
      project_id: project.id,
      scanner_id: scanner.id,
      primary_identifier_id: identifier.id,
      name: 'vulnerability',
      report_type: 0,
      severity: 1,
      location_fingerprint: SecureRandom.hex,
      metadata_version: '1',
      uuid: SecureRandom.uuid,
      vulnerability_id: vulnerability_id,
      security_project_tracked_context_id: context_id
    )
  end

  def create_statistic(project, context_id: nil)
    statistics.create!(
      project_id: project.id,
      letter_grade: 0,
      traversal_ids: project_namespace(project).traversal_ids,
      security_project_tracked_context_id: context_id
    )
  end

  def create_historical_statistic(project, date, context_id: nil)
    historical_statistics.create!(
      project_id: project.id,
      date: date,
      letter_grade: 0,
      security_project_tracked_context_id: context_id
    )
  end
end
# rubocop:enable RSpec/MultipleMemoizedHelpers

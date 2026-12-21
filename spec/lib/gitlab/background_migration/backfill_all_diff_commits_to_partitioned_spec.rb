# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::BackgroundMigration::BackfillAllDiffCommitsToPartitioned,
  feature_category: :code_review_workflow do
  let(:connection) { ApplicationRecord.connection }
  let(:organizations) { table(:organizations) }
  let(:namespaces) { table(:namespaces) }
  let(:projects) { table(:projects) }
  let(:merge_requests) { table(:merge_requests) }
  let(:merge_request_diffs) { table(:merge_request_diffs) }
  let(:commit_users) { table(:merge_request_diff_commit_users) }
  let(:commits_metadata) { table(:merge_request_commits_metadata) }
  let(:source_commits) { table(:merge_request_diff_commits) }
  let(:partitioned_commits) { table(:merge_request_diff_commits_b5377a7a34) }

  let!(:default_organization) do
    organizations.find_or_create_by!(id: described_class::PLACEHOLDER_ORGANIZATION_ID) do |org|
      org.name = 'Default'
      org.path = 'default'
    end
  end

  let(:organization) { organizations.create!(name: 'organization', path: 'organization') }
  let(:namespace) { namespaces.create!(name: 'namespace', path: 'namespace', organization_id: organization.id) }

  let(:project) do
    projects.create!(namespace_id: namespace.id, project_namespace_id: namespace.id, organization_id: organization.id)
  end

  let(:merge_request) do
    merge_requests.create!(
      target_project_id: project.id,
      source_project_id: project.id,
      target_branch: 'master',
      source_branch: 'feature'
    )
  end

  let!(:merge_request_diff) { create_diff }

  let!(:real_user) { commit_users.create!(name: 'Real', email: 'real@example.com', organization_id: organization.id) }
  let(:deleted_user_id) { non_existing_record_id }

  let(:sub_batch_size) { 100 }

  let(:job_params) do
    {
      start_cursor: [0, 0],
      end_cursor: [non_existing_record_id, 999_999],
      batch_table: :merge_request_diff_commits,
      batch_column: :merge_request_diff_id,
      pause_ms: 0,
      sub_batch_size: sub_batch_size,
      job_arguments: %w[merge_request_diff_commits_b5377a7a34],
      connection: connection
    }
  end

  # The forward sync triggers copy every insert that has a metadata pointer and a project_id, which would hide
  # the rows this migration is meant to copy.
  around do |example|
    connection.execute(<<~SQL)
      ALTER TABLE merge_request_diff_commits DISABLE TRIGGER table_sync_trigger_57c8465cd7_insert;
      ALTER TABLE merge_request_diff_commits DISABLE TRIGGER table_sync_trigger_57c8465cd7_delete;
    SQL

    example.run
  ensure
    connection.execute(<<~SQL)
      ALTER TABLE merge_request_diff_commits ENABLE TRIGGER table_sync_trigger_57c8465cd7_insert;
      ALTER TABLE merge_request_diff_commits ENABLE TRIGGER table_sync_trigger_57c8465cd7_delete;
    SQL
  end

  def perform_migration
    described_class.new(**job_params).perform
  end

  def create_diff
    merge_request_diffs.create!(merge_request_id: merge_request.id, project_id: project.id)
  end

  def create_commit(
    order:, sha:, diff_id: merge_request_diff.id, author_id: real_user.id, committer_id: real_user.id,
    metadata_id: nil, message: "Message for #{sha}")
    # project_id is NULL, as on rows written before the column was populated.
    source_commits.create!(
      merge_request_diff_id: diff_id,
      relative_order: order,
      sha: sha,
      commit_author_id: author_id,
      committer_id: committer_id,
      merge_request_commits_metadata_id: metadata_id,
      project_id: nil,
      authored_date: Time.current,
      committed_date: Time.current,
      message: message
    )
  end

  def create_pointer_commit(order:, metadata_id:, diff_id: merge_request_diff.id)
    # Deduplicated rows keep only the pointer.
    create_commit(
      order: order, sha: nil, diff_id: diff_id, author_id: nil, committer_id: nil, metadata_id: metadata_id,
      message: nil
    )
  end

  def create_metadata(sha:, user_id: real_user.id)
    commits_metadata.create!(project_id: project.id, sha: sha, commit_author_id: user_id, committer_id: user_id)

    # Composite primary key (id, project_id) means #id returns an array, so read the column.
    commits_metadata.where(project_id: project.id, sha: sha).pick(:id)
  end

  def create_copied_commit(order:, metadata_id:, diff_id: merge_request_diff.id)
    partitioned_commits.create!(
      merge_request_diff_id: diff_id,
      relative_order: order,
      project_id: project.id,
      merge_request_commits_metadata_id: metadata_id
    )
  end

  def copied_commit(order, diff_id: merge_request_diff.id)
    partitioned_commits.find_by(merge_request_diff_id: diff_id, relative_order: order)
  end

  def metadata_for(copied)
    commits_metadata.find_by(id: copied.merge_request_commits_metadata_id)
  end

  def placeholder
    commit_users.find_by(
      email: described_class::PLACEHOLDER_EMAIL,
      organization_id: described_class::PLACEHOLDER_ORGANIZATION_ID
    )
  end

  it 'uses the placeholder BackfillImportedDiffCommitsToPartitioned created' do
    expect(described_class::PLACEHOLDER_NAME).to eq('Unknown author')
    expect(described_class::PLACEHOLDER_EMAIL).to eq('unknown-author-279868668f7e@noreply.gitlab.invalid')
  end

  describe '#perform', :aggregate_failures do
    context 'with a commit that has a sha and valid users' do
      before do
        create_commit(order: 0, sha: 'aaa000')
      end

      it 'creates its metadata and copies it with the project of its diff' do
        expect { perform_migration }
          .to change { partitioned_commits.count }.by(1)
          .and change { commits_metadata.count }.by(1)

        copied = copied_commit(0)
        metadata = metadata_for(copied)

        expect(copied.project_id).to eq(project.id)
        expect(metadata.project_id).to eq(project.id)
        expect(metadata.sha).to eq('aaa000')
        expect(metadata.commit_author_id).to eq(real_user.id)
        expect(metadata.committer_id).to eq(real_user.id)
        expect(metadata.message).to eq('Message for aaa000')
      end

      it 'is idempotent' do
        perform_migration

        expect { perform_migration }
          .to not_change { partitioned_commits.count }
          .and not_change { commits_metadata.count }
          .and not_change { commit_users.count }
      end
    end

    context 'with a deduplicated commit that only has a metadata pointer' do
      let!(:metadata_id) { create_metadata(sha: 'bbb000') }

      before do
        create_pointer_commit(order: 0, metadata_id: metadata_id)
      end

      it 'copies the pointer without touching metadata' do
        expect { perform_migration }
          .to change { partitioned_commits.count }.by(1)
          .and not_change { commits_metadata.count }

        expect(copied_commit(0).merge_request_commits_metadata_id).to eq(metadata_id)
        expect(copied_commit(0).project_id).to eq(project.id)
      end
    end

    context 'with a commit that has both a sha and a metadata pointer' do
      let!(:metadata_id) { create_metadata(sha: 'ccc000') }

      before do
        create_commit(order: 0, sha: 'ccc000', author_id: nil, committer_id: nil, metadata_id: metadata_id)
      end

      it 'keeps the pointer' do
        expect { perform_migration }.not_to change { commits_metadata.count }

        expect(copied_commit(0).merge_request_commits_metadata_id).to eq(metadata_id)
        expect(metadata_for(copied_commit(0)).commit_author_id).to eq(real_user.id)
      end
    end

    context 'with a commit missing both users' do
      before do
        create_commit(order: 0, sha: 'ddd000', author_id: nil, committer_id: nil)
      end

      it 'copies it with the placeholder in the default organization' do
        perform_migration

        metadata = metadata_for(copied_commit(0))

        expect(placeholder.name).to eq(described_class::PLACEHOLDER_NAME)
        expect(metadata.commit_author_id).to eq(placeholder.id)
        expect(metadata.committer_id).to eq(placeholder.id)
      end
    end

    context 'with a commit missing only the committer' do
      before do
        create_commit(order: 0, sha: 'ddd111', committer_id: nil)
      end

      it 'keeps the author and uses the placeholder as committer' do
        perform_migration

        metadata = metadata_for(copied_commit(0))

        expect(metadata.commit_author_id).to eq(real_user.id)
        expect(metadata.committer_id).to eq(placeholder.id)
      end
    end

    context 'with a commit whose users no longer exist' do
      before do
        create_commit(order: 0, sha: 'eee000', author_id: deleted_user_id, committer_id: deleted_user_id)
      end

      it 'copies it with the user IDs as they are' do
        perform_migration

        metadata = metadata_for(copied_commit(0))

        expect(metadata.commit_author_id).to eq(deleted_user_id)
        expect(metadata.committer_id).to eq(deleted_user_id)
      end
    end

    context 'with a commit that has neither a sha nor a metadata pointer' do
      before do
        create_commit(order: 0, sha: nil)
      end

      it 'skips it and logs the count' do
        expect(Gitlab::BackgroundMigration::Logger).to receive(:info).with(hash_including(skipped_count: 1))

        expect { perform_migration }
          .to not_change { partitioned_commits.count }
          .and not_change { commits_metadata.count }
      end
    end

    context 'with a commit whose diff no longer exists' do
      before do
        create_commit(order: 0, sha: 'fff000', diff_id: non_existing_record_id)
      end

      it 'skips it' do
        expect { perform_migration }
          .to not_change { partitioned_commits.count }
          .and not_change { commits_metadata.count }
      end
    end

    context 'with a commit already in the partitioned table' do
      let!(:metadata_id) { create_metadata(sha: 'ggg000') }

      before do
        create_commit(order: 0, sha: 'ggg000', author_id: nil, committer_id: nil)
        create_copied_commit(order: 0, metadata_id: metadata_id)
      end

      it 'does not upsert its metadata again' do
        metadata_version = -> { commits_metadata.where(project_id: project.id).pick(Arel.sql('xmin::text')) }

        expect { perform_migration }
          .to not_change { partitioned_commits.count }
          .and not_change { commits_metadata.count }
          .and not_change { metadata_version.call }
      end
    end

    context 'when the metadata of a missing commit already exists' do
      let!(:second_diff) { create_diff }
      let!(:metadata_id) { create_metadata(sha: 'hhh000') }

      before do
        create_commit(order: 0, sha: 'hhh000', author_id: nil, committer_id: nil)
        create_copied_commit(order: 0, metadata_id: metadata_id, diff_id: second_diff.id)
      end

      it 'reuses it without rewriting it and keeps its users' do
        metadata_version = -> { commits_metadata.where(project_id: project.id).pick(Arel.sql('xmin::text')) }

        expect { perform_migration }
          .to not_change { commits_metadata.count }
          .and not_change { metadata_version.call }

        expect(copied_commit(0).merge_request_commits_metadata_id).to eq(metadata_id)
        expect(metadata_for(copied_commit(0)).commit_author_id).to eq(real_user.id)
      end
    end

    context 'with the same sha in two projects' do
      let(:other_project) do
        other_namespace = namespaces.create!(name: 'other', path: 'other', organization_id: organization.id)

        projects.create!(
          namespace_id: other_namespace.id, project_namespace_id: other_namespace.id, organization_id: organization.id
        )
      end

      let(:other_diff_id) do
        other_merge_request = merge_requests.create!(
          target_project_id: other_project.id,
          source_project_id: other_project.id,
          target_branch: 'master',
          source_branch: 'feature'
        )

        merge_request_diffs.create!(merge_request_id: other_merge_request.id, project_id: other_project.id).id
      end

      before do
        create_commit(order: 0, sha: 'jjj000')
        create_commit(order: 0, sha: 'jjj000', diff_id: other_diff_id)
      end

      it 'creates metadata in each project and copies each row with its own project' do
        expect { perform_migration }
          .to change { partitioned_commits.count }.by(2)
          .and change { commits_metadata.count }.by(2)

        [[merge_request_diff.id, project], [other_diff_id, other_project]].each do |diff_id, owner|
          copied = copied_commit(0, diff_id: diff_id)

          expect(copied.project_id).to eq(owner.id)
          expect(metadata_for(copied)).to have_attributes(project_id: owner.id, sha: 'jjj000')
        end
      end
    end

    context 'with every kind of row in one sub-batch' do
      let!(:metadata_id) { create_metadata(sha: 'iii000') }

      before do
        create_pointer_commit(order: 0, metadata_id: metadata_id)
        create_commit(order: 1, sha: 'iii001')
        create_commit(order: 2, sha: 'iii002', author_id: nil, committer_id: nil)
        create_commit(order: 3, sha: 'iii003', author_id: deleted_user_id)
        create_commit(order: 4, sha: nil)
      end

      it 'copies the recoverable rows and skips the rest' do
        expect(Gitlab::BackgroundMigration::Logger).to receive(:info).with(hash_including(skipped_count: 1))

        expect { perform_migration }
          .to change { partitioned_commits.count }.by(4)
          .and change { commits_metadata.count }.by(3)

        expect(copied_commit(4)).to be_nil
      end
    end

    context 'when no row in the sub-batch can be copied' do
      before do
        create_commit(order: 0, sha: nil)
        create_commit(order: 1, sha: nil)
      end

      it 'does not raise' do
        expect { perform_migration }.not_to raise_error

        expect(partitioned_commits.count).to eq(0)
      end
    end

    context 'when nothing is skipped' do
      before do
        create_commit(order: 0, sha: 'jjj000')
      end

      it 'does not log' do
        expect(Gitlab::BackgroundMigration::Logger).not_to receive(:info)

        perform_migration
      end
    end

    context 'when a diff has more commits than the sub-batch size' do
      let(:sub_batch_size) { 2 }

      before do
        5.times { |order| create_commit(order: order, sha: "kkk00#{order}") }
      end

      it 'copies all of them' do
        expect { perform_migration }.to change { partitioned_commits.count }.from(0).to(5)
      end
    end

    describe 'placeholder user' do
      before do
        create_commit(order: 0, sha: 'lll000', author_id: nil, committer_id: nil)
      end

      it 'is created once across runs' do
        perform_migration
        create_commit(order: 1, sha: 'lll001', author_id: nil, committer_id: nil)

        expect { perform_migration }.not_to change { commit_users.count }

        expect(metadata_for(copied_commit(1)).commit_author_id).to eq(placeholder.id)
      end

      it 'retries when another job creates it at the same time' do
        attempts = 0

        allow(described_class::DiffCommitUser).to receive(:find_or_create_by!).and_wrap_original do |original, **args|
          attempts += 1
          raise ActiveRecord::RecordNotUnique if attempts == 1

          original.call(**args)
        end

        expect { perform_migration }.to change { commit_users.count }.by(1)

        expect(attempts).to eq(2)
        expect(metadata_for(copied_commit(0)).commit_author_id).to eq(placeholder.id)
      end

      it 'reuses the one created by BackfillImportedDiffCommitsToPartitioned' do
        existing = commit_users.create!(
          name: described_class::PLACEHOLDER_NAME,
          email: described_class::PLACEHOLDER_EMAIL,
          organization_id: described_class::PLACEHOLDER_ORGANIZATION_ID
        )

        expect { perform_migration }.not_to change { commit_users.count }

        expect(metadata_for(copied_commit(0)).commit_author_id).to eq(existing.id)
      end
    end

    describe 'picking metadata when the same commit is in several diffs' do
      let!(:second_diff) { create_diff }

      it 'prefers the row with real users over one with missing users' do
        create_commit(order: 0, sha: 'mmm000', author_id: nil, committer_id: nil)
        create_commit(order: 0, sha: 'mmm000', diff_id: second_diff.id)

        expect { perform_migration }.to change { commits_metadata.count }.by(1)

        expect(metadata_for(copied_commit(0)).commit_author_id).to eq(real_user.id)
        expect(copied_commit(0).merge_request_commits_metadata_id)
          .to eq(copied_commit(0, diff_id: second_diff.id).merge_request_commits_metadata_id)
      end

      # Older MR versions stored the message without its trailing newline.
      it 'keeps the longest message' do
        create_commit(order: 0, sha: 'mmm222', message: 'Fix bug')
        create_commit(order: 0, sha: 'mmm222', diff_id: second_diff.id, message: "Fix bug\n")

        perform_migration

        expect(metadata_for(copied_commit(0)).message).to eq("Fix bug\n")
      end
    end
  end
end

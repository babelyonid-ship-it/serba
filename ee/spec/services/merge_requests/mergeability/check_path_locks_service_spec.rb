# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequests::Mergeability::CheckPathLocksService, feature_category: :code_review_workflow do
  subject(:check_path_locks) { described_class.new(merge_request: merge_request, params: params) }

  let_it_be(:project) { create(:project) }
  let_it_be(:merge_request) { build(:merge_request, source_project: project) }
  let(:params) { { skip_locked_paths_check: skip_check } }
  let(:skip_check) { false }
  let(:file_locks_enabled) { true }
  let(:target_branch) { project.default_branch }

  before do
    stub_licensed_features(file_locks: file_locks_enabled)
    allow(merge_request).to receive(:target_branch).and_return(target_branch)
  end

  it_behaves_like 'mergeability check service',
    :locked_paths, 'Checks whether the merge request contains locked paths'

  describe '#execute' do
    subject(:execute) { check_path_locks.execute }

    context 'when file locks is enabled' do
      let(:only_allow_merge_if_pipeline_succeeds) { true }
      let(:changed_paths) do
        [
          instance_double(Gitlab::Git::ChangedPath, path: 'docs/file.md'),
          instance_double(Gitlab::Git::ChangedPath, path: 'src/file.rb'),
          instance_double(Gitlab::Git::ChangedPath, path: 'docs/file.md')
        ]
      end

      before do
        allow(merge_request).to receive(:changed_paths).and_return(changed_paths)
        allow(project.path_locks).to receive(:exists?).and_call_original
        allow(project.path_locks).to receive(:for_paths_and_ancestors).and_call_original
      end

      context 'when there are no path locks for this project' do
        it 'returns a check result with status success' do
          expect(execute.status).to eq Gitlab::MergeRequests::Mergeability::CheckResult::SUCCESS_STATUS
        end

        it 'returns early before querying for matching path locks' do
          execute
          expect(project.path_locks).to have_received(:exists?)
          expect(project.path_locks).not_to have_received(:for_paths_and_ancestors)
        end
      end

      context 'when there are paths locked by the merge request author' do
        before do
          create(:path_lock, project: project, path: changed_paths.first.path, user: merge_request.author)
        end

        it 'returns a check result with status success' do
          expect(execute.status).to eq Gitlab::MergeRequests::Mergeability::CheckResult::SUCCESS_STATUS
        end

        it 'deduplicates the changed paths' do
          execute
          expect(project.path_locks).to have_received(:exists?)
          expect(project.path_locks).to have_received(:for_paths_and_ancestors).with(changed_paths.map(&:path).uniq)
        end
      end

      context 'when there are paths locked by another user' do
        before do
          allow(merge_request).to receive(:author_id).and_return(0)
          create(:path_lock, project: project, path: changed_paths.second.path)
        end

        it 'returns a check result with status failure' do
          expect(execute.status).to eq Gitlab::MergeRequests::Mergeability::CheckResult::FAILED_STATUS
        end

        it 'deduplicates the changed paths' do
          execute
          expect(project.path_locks).to have_received(:exists?)
          expect(project.path_locks).to have_received(:for_paths_and_ancestors).with(changed_paths.map(&:path).uniq)
        end
      end

      context 'when a cached check earlier in the request found no path locks', :request_store do
        before do
          described_class.new(merge_request: merge_request, params: params).cacheable?

          allow(merge_request).to receive(:author_id).and_return(0)
          create(:path_lock, project: project, path: changed_paths.second.path)
        end

        it 'queries the path locks again' do
          expect(execute.status).to eq Gitlab::MergeRequests::Mergeability::CheckResult::FAILED_STATUS
        end
      end
    end

    context 'when file locks is not enabled' do
      let(:file_locks_enabled) { false }

      before do
        create(:path_lock, project: project, path: 'docs')
        allow(merge_request).to receive(:changed_paths).and_return(
          [instance_double(Gitlab::Git::ChangedPath, path: 'docs/file.md')]
        )
      end

      it 'returns a check result with inactive status' do
        expect(execute.status).to eq Gitlab::MergeRequests::Mergeability::CheckResult::INACTIVE_STATUS
      end
    end

    context 'when the target branch is not the default branch' do
      let(:target_branch) { 'not_the_default_branch' }

      before do
        create(:path_lock, project: project, path: 'docs')
        allow(merge_request).to receive(:changed_paths).and_return(
          [instance_double(Gitlab::Git::ChangedPath, path: 'docs/file.md')]
        )
      end

      it 'returns a check result with inactive status' do
        expect(execute.status).to eq Gitlab::MergeRequests::Mergeability::CheckResult::INACTIVE_STATUS
      end
    end
  end

  describe '#skip?' do
    subject(:skip) { check_path_locks.skip? }

    context 'when skip check is true' do
      let(:skip_check) { true }

      it { expect(skip).to be(true) }
    end

    context 'when skip check is false' do
      let(:skip_check) { false }

      it { expect(skip).to be(false) }
    end
  end

  context 'with directory locks #security' do
    using RSpec::Parameterized::TableSyntax

    let_it_be(:author) { create(:user) }
    let_it_be(:lock_owner) { create(:user) }
    let_it_be(:project) { create(:project, :small_repo, developers: [author, lock_owner], lfs_enabled: false) }
    let(:merge_request) { build(:merge_request, source_project: project, author: author) }

    before do
      allow(merge_request).to receive(:changed_paths).and_return(
        paths.map { |path| instance_double(Gitlab::Git::ChangedPath, path: path) }
      )
    end

    context 'with path and ownership combinations' do
      where(:paths, :owned_paths, :foreign_paths, :expected_status) do
        ['docs/file.md']                         | []                 | ['docs']          | :failed
        ['docs/nested/file.md']                  | []                 | ['docs']          | :failed
        ['docs/nested/deeper/file.md']           | []                 | ['docs/nested']   | :failed
        ['docs-extra/file.md']                   | []                 | ['docs']          | :success
        ['src/file.rb']                          | []                 | ['docs']          | :success
        ['docs/file.md']                         | ['docs']           | []                | :success
        ['docs/file.md', 'src/file.rb']           | ['src']            | ['docs']          | :failed
        ['src/file.rb', 'docs/file.md']           | ['src']            | ['docs']          | :failed
        ['docs/file.md', 'src/file.rb']           | []                 | ['docs']          | :failed
        ['src/file.rb', 'docs/file.md']           | []                 | ['docs']          | :failed
        ['docs/file.md', 'src/file.rb']           | %w[docs src]       | []                | :success
      end

      with_them do
        before do
          owned_paths.each { |path| create(:path_lock, project: project, user: author, path: path) }
          foreign_paths.each { |path| create(:path_lock, project: project, user: lock_owner, path: path) }
        end

        it 'checks every affected lock against the MR author' do
          expect(check_path_locks.execute.status).to eq(expected_status)
        end
      end
    end

    context 'with more changed paths' do
      let(:paths) { ['docs/nested/file.md'] }

      before do
        create(:path_lock, project: project, user: lock_owner, path: 'docs')
      end

      it 'uses two existence queries regardless of path count', :aggregate_failures do
        check_path_locks.execute
        control = ActiveRecord::QueryRecorder.new(skip_cached: false) { check_path_locks.execute }

        paths.concat(['docs/nested/other.md', 'docs/nested/deeper/file.md', 'src/file.rb'])
        allow(merge_request).to receive(:changed_paths).and_return(
          paths.map { |path| instance_double(Gitlab::Git::ChangedPath, path: path) }
        )
        expanded = ActiveRecord::QueryRecorder.new(skip_cached: false) { check_path_locks.execute }

        expect(control.count).to eq(2)
        expect(expanded.count).to eq(control.count)
        expect(check_path_locks.execute.status).to eq(:failed)
      end
    end

    context 'with a result cached before ancestor matching', :clean_gitlab_redis_cache do
      let(:paths) { ['docs/file.md'] }

      it 'ignores an old successful result and checks the directory lock', :aggregate_failures do
        create(:path_lock, project: project, user: lock_owner, path: 'docs')
        old_key = "merge_request:#{merge_request.id}:#{merge_request.diff_head_sha}:" \
          "path_locks_mergeability:#{project.path_locks_changed_epoch}"
        old_check = instance_double(described_class, cache_key: old_key)
        store = Gitlab::MergeRequests::Mergeability::ResultsStore.new(merge_request: merge_request)
        success = Gitlab::MergeRequests::Mergeability::CheckResult.success(payload: { identifier: :locked_paths })
        store.write(merge_check: old_check, result_hash: success.to_hash, ttl: check_path_locks.cache_ttl)

        result = MergeRequests::Mergeability::RunChecksService.new(merge_request: merge_request, params: {})
          .execute([described_class], use_cache: true)

        expect(store.read(merge_check: old_check).status).to eq(:success)
        expect(result).to be_error
        expect(result.payload[:unsuccessful_check]).to eq(:locked_paths)
      end
    end

    context 'when locks change after an earlier check', :clean_gitlab_redis_cache, :freeze_time do
      let(:paths) { ['docs/file.md'] }

      it 'invalidates an allowed cached result when another user locks the directory' do
        create(:path_lock, project: project, user: author, path: 'src')
        expect(run_path_lock_check).to be_success

        travel 1.second
        PathLocks::LockService.new(project, lock_owner).execute('docs')

        expect(run_path_lock_check).to be_error
      end

      it 'allows the change after the directory is unlocked', :aggregate_failures do
        PathLocks::LockService.new(project, lock_owner).execute('docs')
        lock = project.path_locks.find_by!(path: 'docs')
        expect(run_path_lock_check).to be_error

        travel 1.second
        PathLocks::UnlockService.new(project, lock_owner).execute(lock)

        expect(run_path_lock_check).to be_success
        expect(project.path_locks.exists?(lock.id)).to be(false)
      end

      it 'checks the new owner after the directory is unlocked and relocked' do
        PathLocks::LockService.new(project, author).execute('docs')
        expect(run_path_lock_check).to be_success

        travel 1.second
        PathLocks::UnlockService.new(project, author).execute(project.path_locks.find_by!(path: 'docs'))
        travel 1.second
        PathLocks::LockService.new(project, lock_owner).execute('docs')

        expect(run_path_lock_check).to be_error
      end

      def run_path_lock_check
        MergeRequests::Mergeability::RunChecksService.new(merge_request: merge_request, params: {})
          .execute([described_class], use_cache: true)
      end
    end
  end

  describe '#cacheable?' do
    subject(:cacheable) { check_path_locks.cacheable? }

    context 'when the project has path locks' do
      before do
        create(:path_lock, project: project)
      end

      it { expect(cacheable).to be(true) }
    end

    context 'when the project has no path locks' do
      it { expect(cacheable).to be(false) }

      it 'queries lock presence once per project in a request', :request_store do
        described_class.new(merge_request: merge_request, params: params).cacheable?

        control = ActiveRecord::QueryRecorder.new do
          described_class.new(merge_request: merge_request, params: params).cacheable?
        end

        expect(control.count).to eq(0)
      end

      it 'reuses the lock presence lookup in #execute', :request_store do
        check_path_locks.cacheable?

        control = ActiveRecord::QueryRecorder.new { check_path_locks.execute }

        expect(control.count).to eq(0)
      end
    end

    context 'when file locks is not enabled' do
      let(:file_locks_enabled) { false }

      it { expect(cacheable).to be(false) }
    end

    context 'when the target branch is not the default branch' do
      let(:target_branch) { 'not_the_default_branch' }

      it { expect(cacheable).to be(false) }
    end
  end

  describe '#cache_key' do
    subject(:cache_key) { check_path_locks.cache_key }

    context 'when the feature flag is enabled' do
      let(:id) { 'id' }
      let(:sha) { 'sha' }
      let(:epoch) { 'epoch' }
      let(:expected_cache_key) { format(described_class::CACHE_KEY, id: id, sha: sha, epoch: epoch) }

      before do
        allow(merge_request).to receive_messages(id: id, diff_head_sha: sha)
        allow(project).to receive(:path_locks_changed_epoch).and_return(epoch)
      end

      it { expect(cache_key).to eq(expected_cache_key) }
    end

    context 'when file locks is disabled' do
      let(:file_locks_enabled) { false }

      it { expect(cache_key).to eq('inactive_path_locks_mergeability_check') }
    end

    context 'when target_branch is not the default_branch' do
      let(:target_branch) { 'not_the_default_branch' }

      it { expect(cache_key).to eq('inactive_path_locks_mergeability_check') }
    end
  end
end

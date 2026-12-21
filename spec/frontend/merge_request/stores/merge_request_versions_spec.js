import { createTestingPinia } from '@pinia/testing';
import { useMergeRequestVersions } from '~/merge_request/stores/merge_request_versions';

describe('mergeRequestVersions store', () => {
  let store;

  beforeEach(() => {
    createTestingPinia({ stubActions: false });
    store = useMergeRequestVersions();
  });

  describe('setVersions', () => {
    it('sets source and target versions', () => {
      const sourceVersions = [{ id: 1, selected: true }];
      const targetVersions = [{ id: 2, selected: true }];

      store.setVersions({ sourceVersions, targetVersions });

      expect(store.sourceVersions).toEqual(sourceVersions);
      expect(store.targetVersions).toEqual(targetVersions);
    });

    describe('when contextCommits are provided', () => {
      let contextCommits;

      beforeEach(() => {
        contextCommits = {
          href: '/diffs?only_context_commits=true',
          commits_count: 2,
          selected: true,
          diff_refs: { base_sha: 'b', head_sha: 'h', start_sha: 'b' },
        };

        store.setVersions({ sourceVersions: [], targetVersions: [], contextCommits });
      });

      it('sets contextCommits', () => {
        expect(store.contextCommits).toEqual(contextCommits);
      });
    });

    describe('when contextCommits are omitted', () => {
      beforeEach(() => {
        store.setVersions({ sourceVersions: [], targetVersions: [] });
      });

      it('defaults contextCommits to null', () => {
        expect(store.contextCommits).toBeNull();
      });
    });
  });

  describe('setCommit', () => {
    it('stores the commit object', () => {
      const commit = {
        id: 'abc123',
        short_id: 'abc1',
        commit_url: '/commit/abc123',
        diff_refs: { base_sha: 'parent', start_sha: 'parent', head_sha: 'abc123' },
      };

      store.setCommit(commit);

      expect(store.commit).toEqual(commit);
    });
  });

  describe('selectedSourceVersion', () => {
    it('returns the selected source version', () => {
      store.setVersions({
        sourceVersions: [
          { id: 1, selected: false },
          { id: 2, selected: true, head_sha: 'head', base_sha: 'base' },
        ],
        targetVersions: [],
      });

      expect(store.selectedSourceVersion).toEqual(
        expect.objectContaining({ id: 2, head_sha: 'head', base_sha: 'base' }),
      );
    });

    describe('when no version is selected', () => {
      beforeEach(() => {
        store.setVersions({ sourceVersions: [{ id: 1, selected: false }], targetVersions: [] });
      });

      it('returns undefined', () => {
        expect(store.selectedSourceVersion).toBeUndefined();
      });
    });

    describe('when context commits is selected', () => {
      let contextCommits;

      beforeEach(() => {
        contextCommits = {
          href: '/diffs?only_context_commits=true',
          commits_count: 4,
          selected: true,
          diff_refs: { base_sha: 'cc_base', head_sha: 'cc_head', start_sha: 'cc_base' },
        };

        store.setVersions({
          sourceVersions: [{ id: 1, selected: false }],
          targetVersions: [],
          contextCommits,
        });
      });

      it('returns the context commits entry', () => {
        expect(store.selectedSourceVersion).toEqual(contextCommits);
      });
    });
  });

  describe('selectedTargetVersion', () => {
    it('returns the selected target version', () => {
      store.setVersions({
        sourceVersions: [],
        targetVersions: [{ id: 1, selected: true, start_sha: 'start' }],
      });

      expect(store.selectedTargetVersion).toEqual(
        expect.objectContaining({ id: 1, start_sha: 'start' }),
      );
    });
  });

  describe('commitId', () => {
    it('returns null if there is no commit', () => {
      expect(store.commitId).toBeNull();
    });

    it('returns the commit id', () => {
      store.setCommit({ id: 'abc123', diff_refs: {} });

      expect(store.commitId).toBe('abc123');
    });
  });

  describe('isLatestVersion', () => {
    describe('when selected source version has latest flag', () => {
      beforeEach(() => {
        store.setVersions({
          sourceVersions: [{ selected: true, latest: true }],
          targetVersions: [{ selected: true, is_merge_head: true }],
        });
      });

      it('returns true', () => {
        expect(store.isLatestVersion).toBe(true);
      });
    });

    describe('when selected source version is not latest', () => {
      beforeEach(() => {
        store.setVersions({
          sourceVersions: [
            { selected: true, latest: false },
            { selected: false, latest: true },
          ],
          targetVersions: [{ selected: true, is_merge_head: true }],
        });
      });

      it('returns false', () => {
        expect(store.isLatestVersion).toBe(false);
      });
    });

    describe('when viewing a commit', () => {
      beforeEach(() => {
        store.setVersions({
          sourceVersions: [{ selected: true, latest: true }],
          targetVersions: [{ selected: true, is_merge_head: true }],
        });
        store.setCommit({ id: 'abc', diff_refs: {} });
      });

      it('returns false', () => {
        expect(store.isLatestVersion).toBe(false);
      });
    });

    describe('when no source version is selected', () => {
      beforeEach(() => {
        store.setVersions({
          sourceVersions: [{ selected: false, latest: true }],
          targetVersions: [{ selected: true, is_merge_head: true }],
        });
      });

      it('returns false', () => {
        expect(store.isLatestVersion).toBe(false);
      });
    });
  });

  describe('sourceHeadSha', () => {
    it('returns selected source version head_sha', () => {
      store.setVersions({
        sourceVersions: [{ selected: true, head_sha: 'src_head' }],
        targetVersions: [{ selected: true, is_merge_head: true, head_sha: 'merge_head' }],
      });

      expect(store.sourceHeadSha).toBe('src_head');
    });

    describe('when viewing a commit', () => {
      beforeEach(() => {
        store.setCommit({ id: 'commit_abc', diff_refs: {} });
      });

      it('returns commit id', () => {
        expect(store.sourceHeadSha).toBe('commit_abc');
      });
    });

    describe('when no source version is selected', () => {
      beforeEach(() => {
        store.setVersions({
          sourceVersions: [{ selected: false, head_sha: 'src_head' }],
          targetVersions: [{ selected: true }],
        });
      });

      it('returns null', () => {
        expect(store.sourceHeadSha).toBeNull();
      });
    });
  });

  describe('diffRefs', () => {
    describe('when target is merge head and source is latest', () => {
      beforeEach(() => {
        store.setVersions({
          sourceVersions: [
            { selected: true, latest: true, base_sha: 'base000', head_sha: 'head222' },
          ],
          targetVersions: [
            { selected: true, is_merge_head: true, start_sha: 'start111', head_sha: 'target_head' },
          ],
        });
      });

      it('uses target refs', () => {
        expect(store.diffRefs).toEqual({
          base_sha: 'start111',
          head_sha: 'target_head',
          start_sha: 'start111',
        });
      });
    });

    describe('when target is merge head but source is not latest', () => {
      beforeEach(() => {
        // The merge-head ref drifts with master, so we cannot use it to anchor positions
        // against an older source version. Fall back to source-anchored refs instead.
        store.setVersions({
          sourceVersions: [
            {
              selected: true,
              latest: false,
              base_sha: 'base000',
              start_sha: 'source_start',
              head_sha: 'head222',
            },
          ],
          targetVersions: [
            { selected: true, is_merge_head: true, start_sha: 'start111', head_sha: 'target_head' },
          ],
        });
      });

      it('uses source refs', () => {
        expect(store.diffRefs).toEqual({
          base_sha: 'base000',
          head_sha: 'head222',
          start_sha: 'source_start',
        });
      });
    });

    describe('when comparing against a specific target version', () => {
      beforeEach(() => {
        // Backend's MergeRequestDiffComparison uses Compare#diff_refs with @straight=true,
        // which sets base_sha = start_sha. Mirror that here so submitted positions match.
        store.setVersions({
          sourceVersions: [{ selected: true, base_sha: 'base000', head_sha: 'head222' }],
          targetVersions: [
            { selected: true, is_merge_head: false, version_index: 2, start_sha: 'start111' },
          ],
        });
      });

      it('collapses base_sha onto start_sha', () => {
        expect(store.diffRefs).toEqual({
          base_sha: 'start111',
          head_sha: 'head222',
          start_sha: 'start111',
        });
      });
    });

    it('uses the source version refs in the default "compare with master" view', () => {
      store.setVersions({
        sourceVersions: [
          { selected: true, base_sha: 'base000', start_sha: 'source_start', head_sha: 'head222' },
        ],
        targetVersions: [
          { selected: true, is_merge_head: false, version_index: null, start_sha: 'master_tip' },
        ],
      });

      expect(store.diffRefs).toEqual({
        base_sha: 'base000',
        head_sha: 'head222',
        start_sha: 'source_start',
      });
    });

    it('returns null if no versions are selected', () => {
      expect(store.diffRefs).toBeNull();
    });

    describe('when in commit view', () => {
      let commitDiffRefs;

      beforeEach(() => {
        commitDiffRefs = { base_sha: 'parent', start_sha: 'parent', head_sha: 'sha' };

        store.setVersions({
          sourceVersions: [{ selected: true, base_sha: 'base000', head_sha: 'head222' }],
          targetVersions: [{ selected: true, start_sha: 'start111' }],
        });
        store.setCommit({ id: 'sha', diff_refs: commitDiffRefs });
      });

      it('returns commit diff_refs', () => {
        expect(store.diffRefs).toEqual(commitDiffRefs);
      });
    });

    describe('when context commits is selected', () => {
      let contextCommits;

      beforeEach(() => {
        contextCommits = {
          href: '/diffs?only_context_commits=true',
          commits_count: 4,
          selected: true,
          diff_refs: { base_sha: 'cc_base', head_sha: 'cc_head', start_sha: 'cc_base' },
        };

        store.setVersions({
          sourceVersions: [{ selected: false, base_sha: 'base000', head_sha: 'head222' }],
          targetVersions: [
            { selected: true, is_merge_head: true, start_sha: 'start111', head_sha: 'th' },
          ],
          contextCommits,
        });
      });

      it('returns context commits diff_refs', () => {
        expect(store.diffRefs).toEqual(contextCommits.diff_refs);
      });
    });
  });
});

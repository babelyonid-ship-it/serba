import { capturedRequests } from 'ee_jest/integration/core/operation_helpers';
import { findDiffFile, findDiffFiles, mountMergeRequestRapidDiffsApp } from './test_setup';

describe('Merge request Rapid Diffs', () => {
  setupBeforeEach(async () => {
    await mountMergeRequestRapidDiffsApp();
  });

  it('renders the files on the page followed by the streamed files', () => {
    expect(findDiffFiles().map((file) => file.data.newPath)).toEqual([
      'd/README.md',
      'doc/api/README.md',
      'doc/api/users.md',
      'doc/raketasks/backup_restore.md',
      'doc/raketasks/maintenance.md',
      'doc/README_FOR_APP',
      'README.md',
    ]);
    expect(findDiffFile('README.md').textContent).toContain('db/README.md');
    expect(capturedRequests.mergeRequestDiffsStream).toHaveLength(1);
  });
});

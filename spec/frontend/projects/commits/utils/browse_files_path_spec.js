import { getBrowseFilesPath } from '~/projects/commits/utils/browse_files_path';

describe('getBrowseFilesPath', () => {
  const projectRootPath = '/gitlab-org/gitlab-shell';
  const commitSha = '8e3336548a7aa36b7cae362fbd8c694793ecc110';

  describe.each(['', null, undefined])('when currentPath is %p', (currentPath) => {
    it('returns the repository tree path', () => {
      expect(getBrowseFilesPath({ projectRootPath, commitSha, currentPath })).toBe(
        `${projectRootPath}/-/tree/${commitSha}`,
      );
    });
  });

  describe('when currentPath is set', () => {
    it('returns the blob path', () => {
      expect(
        getBrowseFilesPath({ projectRootPath, commitSha, currentPath: 'app/models/user.rb' }),
      ).toBe(`${projectRootPath}/-/blob/${commitSha}/app/models/user.rb`);
    });
  });

  it('escapes special characters in the file path', () => {
    expect(getBrowseFilesPath({ projectRootPath, commitSha, currentPath: 'app/file #1.rb' })).toBe(
      `${projectRootPath}/-/blob/${commitSha}/app/file%20%231.rb`,
    );
  });
});

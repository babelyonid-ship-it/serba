import {
  capturedRequests,
  lastRequestVariables,
  snapshotRequests,
} from 'ee_jest/integration/core/operation_helpers';
import { getText, waitAndClick, waitForAssertion } from 'ee_jest/integration/helpers/test_helpers';
import {
  expectBlobPage,
  expectTreePage,
  findBlobContent,
  findBlobViewer,
  findBreadcrumbLink,
  findTreeLink,
  mountRepositoryApp,
  useAllVisibleIntersectionObserver,
} from './test_setup';

const findParentLink = () => findTreeLink('Go to parent');

// Paths every request of an operation asked for since the baseline snapshot.
const requestedPathsSince = (baseline, operationName, toPath) =>
  (capturedRequests[operationName] ?? [])
    .slice(baseline[operationName] ?? 0)
    .map(({ variables }) => toPath(variables));

describe('Repository navigation in the single repository app', () => {
  useAllVisibleIntersectionObserver();

  describe('from a directory', () => {
    setupBeforeEach(async () => {
      await mountRepositoryApp({ route: '/-/tree/master/files/ruby' });

      await expectTreePage('files/ruby', 'popen.rb');
    });

    it('opens a file and returns to the directory through the breadcrumb', async () => {
      const baseline = snapshotRequests();

      await waitAndClick(() => findTreeLink('popen.rb'));
      await expectBlobPage('files/ruby/popen.rb', "require 'fileutils'");

      await waitForAssertion(() => {
        expect(lastRequestVariables('getBlobInfo')).toMatchObject({
          filePath: ['files/ruby/popen.rb'],
        });
        expect(lastRequestVariables('pathLastCommit')).toMatchObject({
          path: 'files/ruby/popen.rb',
        });
      });

      await waitAndClick(() => findBreadcrumbLink('ruby'));
      await expectTreePage('files/ruby', 'regex.rb');

      expect(findBlobViewer()).toBeNull();
      // Vue 3 sends the first blob load twice, so compare paths rather than counts.
      expect(
        new Set(requestedPathsSince(baseline, 'getBlobInfo', ({ filePath }) => filePath[0])),
      ).toEqual(new Set(['files/ruby/popen.rb']));
    });

    it('returns to the directory with the browser back button', async () => {
      await waitAndClick(() => findTreeLink('popen.rb'));
      await expectBlobPage('files/ruby/popen.rb', "require 'fileutils'");

      window.history.back();

      await expectTreePage('files/ruby', 'regex.rb');
      expect(findBlobViewer()).toBeNull();
    });

    it('goes to the parent directory through the parent row', async () => {
      const baseline = snapshotRequests();

      await waitAndClick(findParentLink);
      await expectTreePage('files', 'ruby');

      await waitForAssertion(() => {
        expect(requestedPathsSince(baseline, 'getPaginatedTree', ({ path }) => path)).toContain(
          'files',
        );
        expect(requestedPathsSince(baseline, 'pathLastCommit', ({ path }) => path)).toEqual([
          'files',
        ]);
      });
    });
  });

  describe('from a file', () => {
    setupBeforeEach(async () => {
      await mountRepositoryApp({ route: '/-/blob/master/files/ruby/popen.rb' });

      await expectBlobPage('files/ruby/popen.rb', "require 'fileutils'");
    });

    it('opens another file in the same directory', async () => {
      const baseline = snapshotRequests();

      await waitAndClick(() => findBreadcrumbLink('ruby'));
      await waitAndClick(() => findTreeLink('regex.rb'));
      await expectBlobPage('files/ruby/regex.rb', 'module Regex');

      expect(getText(findBlobContent())).not.toContain("require 'fileutils'");
      await waitForAssertion(() => {
        expect(lastRequestVariables('getBlobInfo')).toMatchObject({
          filePath: ['files/ruby/regex.rb'],
        });

        const lastCommitPaths = requestedPathsSince(baseline, 'pathLastCommit', ({ path }) => path);
        expect(lastCommitPaths).toContain('files/ruby/regex.rb');
        expect(lastCommitPaths).not.toContain('files/ruby/popen.rb');
      });
      expect(
        requestedPathsSince(baseline, 'getBlobInfo', ({ filePath }) => filePath[0]),
      ).not.toContain('files/ruby/popen.rb');
    });
  });
});

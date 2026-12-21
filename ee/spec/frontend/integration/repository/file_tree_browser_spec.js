import { pinia } from '~/pinia/instance';
import { useFileTreeBrowserVisibility } from '~/repository/stores/file_tree_browser_visibility';
import {
  screen,
  waitAndClick,
  waitForAssertion,
  waitForElement,
} from 'ee_jest/integration/helpers/test_helpers';
import {
  PROJECT_FULL_PATH,
  expectBlobPage,
  expectTreePage,
  findBreadcrumbLink,
  findFileTree,
  findFileTreeBrowser,
  findFileTreeItem,
  findFileTreeRow,
  findTreeLink,
  mountRepositoryApp,
  useAllVisibleIntersectionObserver,
} from './test_setup';

// The panel and the header each render a toggle; only one of them is shown at a time.
const findPanelToggle = () => document.getElementById('file-tree-browser-toggle');

const findHeaderToggle = () => screen.queryByTestId('file-tree-browser-header-toggle');

const isShown = (element) => Boolean(element) && element.style.display !== 'none';

const expectPanelExpanded = () => {
  expect(isShown(findFileTreeBrowser())).toBe(true);
  expect(findFileTreeBrowser().classList).toContain('file-tree-browser-expanded');
  expect(findPanelToggle().getAttribute('aria-label')).toBe('Hide file tree browser');
  expect(isShown(findHeaderToggle())).toBe(false);
};

const expectPanelCollapsed = () => {
  expect(isShown(findFileTreeBrowser())).toBe(false);
  expect(findFileTreeBrowser().classList).not.toContain('file-tree-browser-expanded');
  expect(isShown(findHeaderToggle())).toBe(true);
  expect(findHeaderToggle().getAttribute('aria-label')).toBe('Show file tree browser');
};

const mountDirectory = async () => {
  await mountRepositoryApp({ route: '/-/tree/master/files/ruby' });

  await expectTreePage('files/ruby', 'popen.rb');
  await waitForElement(() => findFileTreeRow('popen.rb'));
};

describe('File tree browser in the single repository app', () => {
  useAllVisibleIntersectionObserver();

  beforeEach(() => {
    // The store lives on the shared Pinia instance, so it would carry over between tests.
    useFileTreeBrowserVisibility(pinia).$reset();
  });

  describe('navigation', () => {
    setupBeforeEach(mountDirectory);

    it('opens a file without a full page load', async () => {
      const fileTree = findFileTree();

      await waitAndClick(() => findFileTreeRow('popen.rb'));
      await expectBlobPage('files/ruby/popen.rb', "require 'fileutils'");

      expect(fileTree.isConnected).toBe(true);
      expect(findFileTree()).toBe(fileTree);
    });

    it('marks the open file as selected', async () => {
      await waitAndClick(() => findFileTreeRow('popen.rb'));
      await expectBlobPage('files/ruby/popen.rb', "require 'fileutils'");
      await waitForAssertion(() => {
        expect(findFileTreeItem('popen.rb').getAttribute('aria-selected')).toBe('true');
      });

      await waitAndClick(() => findFileTreeRow('regex.rb'));
      await expectBlobPage('files/ruby/regex.rb', 'module Regex');

      await waitForAssertion(() => {
        expect(findFileTreeItem('regex.rb').getAttribute('aria-selected')).toBe('true');
        // Vue drops the attribute when it is false.
        expect(findFileTreeItem('popen.rb').hasAttribute('aria-selected')).toBe(false);
      });
    });
  });

  describe('opened directly on a nested file', () => {
    setupBeforeEach(async () => {
      await mountRepositoryApp({ route: '/-/blob/master/files/ruby/popen.rb' });

      await expectBlobPage('files/ruby/popen.rb', "require 'fileutils'");
    });

    it('expands the parent directories and selects the file', async () => {
      await waitForAssertion(() => {
        expect(findFileTreeItem('files').getAttribute('aria-expanded')).toBe('true');
        expect(findFileTreeItem('ruby').getAttribute('aria-expanded')).toBe('true');
        expect(findFileTreeItem('popen.rb').getAttribute('aria-selected')).toBe('true');
      });
    });
  });

  describe('on the project overview', () => {
    setupBeforeEach(async () => {
      await mountRepositoryApp({ route: '/' });

      await waitForElement(() => findTreeLink('files'));
    });

    it('is not rendered', () => {
      expect(findFileTreeBrowser()).toBeNull();
    });

    describe('when a directory opens', () => {
      beforeEach(async () => {
        await waitAndClick(() => findTreeLink('files'));
        await expectTreePage('files', 'ruby');
      });

      it('is rendered', async () => {
        await waitForElement(findFileTree);
      });

      it('is removed after the user goes back', async () => {
        await waitForElement(findFileTree);
        expect(findTreeLink('files')).toBeNull();

        window.history.back();

        await waitForAssertion(() => {
          expect(window.location.pathname).toMatch(new RegExp(`^/${PROJECT_FULL_PATH}/?$`));
          expect(findFileTreeBrowser()).toBeNull();
          expect(findTreeLink('files')).not.toBeNull();
        });
      });
    });
  });

  describe('panel visibility', () => {
    setupBeforeEach(mountDirectory);

    describe('when the panel is expanded', () => {
      it('stays expanded after a file opens', async () => {
        expectPanelExpanded();

        await waitAndClick(() => findFileTreeRow('popen.rb'));
        await expectBlobPage('files/ruby/popen.rb', "require 'fileutils'");

        expectPanelExpanded();
      });
    });

    describe('when the panel is collapsed', () => {
      beforeEach(async () => {
        await waitAndClick(findPanelToggle);
        await waitForAssertion(expectPanelCollapsed);
      });

      it('stays collapsed after a file opens', async () => {
        await waitAndClick(() => findTreeLink('popen.rb'));
        await expectBlobPage('files/ruby/popen.rb', "require 'fileutils'");

        expectPanelCollapsed();
      });
    });
  });

  describe('expanded folders', () => {
    setupBeforeEach(mountDirectory);

    // Opening a file re-expands its ancestors, so this goes up a level instead.
    it('keeps folders that are no longer ancestors expanded', async () => {
      await waitForAssertion(() => {
        expect(findFileTreeItem('ruby').getAttribute('aria-expanded')).toBe('true');
      });
      const fileTree = findFileTree();

      await waitAndClick(() => findBreadcrumbLink('files'));
      await expectTreePage('files', 'ruby');

      expect(findFileTreeItem('ruby').getAttribute('aria-expanded')).toBe('true');
      expect(findFileTree()).toBe(fileTree);
    });
  });
});

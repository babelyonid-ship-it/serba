import { waitAndClick, waitForAssertion, within } from 'ee_jest/integration/helpers/test_helpers';
import {
  expectBlobPage,
  expectTreePage,
  findBlobViewer,
  findBreadcrumbLink,
  findTreeLink,
  mountRepositoryApp,
  useAllVisibleIntersectionObserver,
} from './test_setup';

const POPEN_PATH = 'files/ruby/popen.rb';
const POPEN_CONTENT = "require 'fileutils'";
const REGEX_PATH = 'files/ruby/regex.rb';
const REGEX_CONTENT = 'module Regex';

const findLineNumberLink = (lineNumber) => {
  const viewer = findBlobViewer();
  return viewer ? within(viewer).queryByRole('link', { name: String(lineNumber) }) : null;
};

// The highlight is only the `hll` class from line_highlighter.js; there is no ARIA state to read.
const highlightedLines = () =>
  Array.from(findBlobViewer()?.querySelectorAll('[id^="LC"].hll') ?? [], ({ id }) =>
    Number(id.slice('LC'.length)),
  );

const expectLineLinkState = async (path, content, { hash = '', highlighted = [] } = {}) => {
  await expectBlobPage(path, content);
  // Line numbers render only after the highlight worker replies, and `hll` lands a tick later,
  // so let the task queue drain or an empty `highlighted` passes before anything can be checked.
  await waitForAssertion(() => {
    expect(findLineNumberLink(1)).not.toBeNull();
  });
  await new Promise((resolve) => {
    setTimeout(resolve, 0);
  });
  await waitForAssertion(() => {
    expect(window.location.hash).toBe(hash);
    expect(highlightedLines()).toEqual(highlighted);
  });
};

const expectPopenPage = (options) => expectLineLinkState(POPEN_PATH, POPEN_CONTENT, options);

const expectRegexPage = () => expectLineLinkState(REGEX_PATH, REGEX_CONTENT);

const openRegexFromBreadcrumb = async () => {
  await waitAndClick(() => findBreadcrumbLink('ruby'));
  await waitAndClick(() => findTreeLink('regex.rb'));
};

// Back passes the directory the file was opened from on the way.
const goBackToPopen = async () => {
  window.history.back();
  await expectTreePage('files/ruby', 'popen.rb');

  window.history.back();
};

describe('Line links in the single repository app', () => {
  useAllVisibleIntersectionObserver();

  describe('when a file opens with a line link', () => {
    setupBeforeEach(async () => {
      await mountRepositoryApp({ route: `/-/blob/master/${POPEN_PATH}#L10` });
      await expectBlobPage(POPEN_PATH, POPEN_CONTENT);
    });

    it('highlights the linked line', async () => {
      await expectPopenPage({ hash: '#L10', highlighted: [10] });
    });

    describe('when another file opens', () => {
      beforeEach(async () => {
        await expectPopenPage({ hash: '#L10', highlighted: [10] });
        await openRegexFromBreadcrumb();
      });

      it('drops the highlight', async () => {
        await expectRegexPage();
      });

      describe('when going back', () => {
        beforeEach(async () => {
          await expectRegexPage();
          await goBackToPopen();
        });

        it('highlights the line again', async () => {
          await expectPopenPage({ hash: '#L10', highlighted: [10] });
        });
      });
    });
  });

  describe('when a line number is clicked', () => {
    setupBeforeEach(async () => {
      await mountRepositoryApp({ route: `/-/blob/master/${POPEN_PATH}` });
      await expectBlobPage(POPEN_PATH, POPEN_CONTENT);
    });

    beforeEach(async () => {
      await waitAndClick(() => findLineNumberLink(16));
    });

    it('highlights the line and adds it to the URL', async () => {
      await expectPopenPage({ hash: '#L16', highlighted: [16] });
    });

    // Regression test for https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273725
    describe('when another file opens and then going back', () => {
      beforeEach(async () => {
        await expectPopenPage({ hash: '#L16', highlighted: [16] });
        await openRegexFromBreadcrumb();
        await expectRegexPage();
        await goBackToPopen();
      });

      it('keeps the line link', async () => {
        await expectPopenPage({ hash: '#L16', highlighted: [16] });
      });
    });
  });
});

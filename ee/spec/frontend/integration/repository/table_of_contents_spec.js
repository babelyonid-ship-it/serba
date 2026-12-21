import {
  getText,
  screen,
  waitAndClick,
  waitForAssertion,
  waitForElement,
  within,
} from 'ee_jest/integration/helpers/test_helpers';
import {
  expectBlobPage,
  findFileTreeRow,
  mountRepositoryApp,
  useAllVisibleIntersectionObserver,
} from './test_setup';

// Its toggle text is visually hidden but still names the button.
const findTableOfContentsToggle = () => {
  const tableOfContents = screen.queryByTestId('blob-table-of-contents');
  return tableOfContents
    ? within(tableOfContents).queryByRole('button', { name: 'Table of contents' })
    : null;
};

const findTableOfContentsItems = () => {
  const panel = document.getElementById(findTableOfContentsToggle().getAttribute('aria-controls'));
  return [...panel.querySelectorAll('[data-testid="disclosure-dropdown-item"] a')];
};

const openTableOfContents = async () => {
  await waitAndClick(findTableOfContentsToggle);
  await waitForAssertion(() => {
    expect(findTableOfContentsToggle().getAttribute('aria-expanded')).toBe('true');
  });

  return findTableOfContentsItems().map((item) => getText(item));
};

describe('Table of contents in the single repository app', () => {
  useAllVisibleIntersectionObserver();

  setupBeforeEach(async () => {
    await mountRepositoryApp({ route: '/-/blob/master/PROCESS.md' });

    await expectBlobPage('PROCESS.md', 'GitLab Contributing Process');
    await waitForElement(findTableOfContentsToggle);
  });

  it('lists every heading of the file', async () => {
    const headings = await openTableOfContents();

    expect(headings).toHaveLength(21);
    expect(headings.slice(0, 4)).toEqual([
      'GitLab Contributing Process',
      'Purpose of describing the contributing process',
      'Common actions',
      'Issue team',
    ]);
  });

  it('links each heading to its anchor', async () => {
    await openTableOfContents();

    expect(findTableOfContentsItems()[1].getAttribute('href')).toBe(
      '#purpose-of-describing-the-contributing-process',
    );
  });

  describe('after opening another Markdown file', () => {
    beforeEach(async () => {
      await waitAndClick(() => findFileTreeRow('MAINTENANCE.md'));
      await expectBlobPage('MAINTENANCE.md', 'We support exactly one stable');
    });

    it('lists the headings of that file', async () => {
      expect(await openTableOfContents()).toEqual(['GitLab Maintenance Policy']);
    });
  });

  describe('after opening a file without rendered Markdown', () => {
    beforeEach(async () => {
      await waitAndClick(() => findFileTreeRow('LICENSE'));
      await expectBlobPage('LICENSE', 'The MIT License (MIT)');
    });

    it('does not show', () => {
      expect(findTableOfContentsToggle()).toBeNull();
    });
  });
});

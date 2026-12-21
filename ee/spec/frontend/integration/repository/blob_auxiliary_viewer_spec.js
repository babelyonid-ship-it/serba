import { lastRequestVariables } from 'ee_jest/integration/core/operation_helpers';
import {
  getText,
  screen,
  waitAndClick,
  waitForAssertion,
  within,
} from 'ee_jest/integration/helpers/test_helpers';
import {
  expectBlobPage,
  findFileTreeRow,
  mountRepositoryApp,
  useAllVisibleIntersectionObserver,
} from './test_setup';

const LICENSE_NOTICE = 'This project is licensed under the MIT License.';

const findAuxiliaryViewer = () => screen.queryByTestId('blob-auxiliary-viewer');

// Waits for the query, not its response. The viewer is keyed on the path, so a notice
// still shown after this belongs to the previous file.
const waitForAuxiliaryViewerQuery = async (path) => {
  await waitForAssertion(() => {
    expect(lastRequestVariables('getBlobAuxiliaryViewer')).toMatchObject({ filePath: path });
  });
};

// The file tree finds rows by name, so only files at the repository root can be opened.
const openRootFile = async (name, content) => {
  await waitAndClick(() => findFileTreeRow(name));
  await expectBlobPage(name, content);
  await waitForAuxiliaryViewerQuery(name);
};

const expectNotice = async (text) => {
  await waitForAssertion(() => {
    expect(getText(findAuxiliaryViewer())).toContain(text);
  });
};

describe('Blob auxiliary viewer in the single repository app', () => {
  useAllVisibleIntersectionObserver();

  setupBeforeEach(async () => {
    await mountRepositoryApp({ route: '/-/blob/master/LICENSE' });

    await expectBlobPage('LICENSE', 'The MIT License (MIT)');
    await waitForAuxiliaryViewerQuery('LICENSE');
    await expectNotice(LICENSE_NOTICE);
  });

  it('links the license notice to the license', () => {
    const link = within(findAuxiliaryViewer()).getByRole('link', { name: 'Learn more' });

    expect(link.getAttribute('href')).toBe('https://opensource.org/licenses/MIT');
  });

  describe('after opening a file with another notice', () => {
    beforeEach(async () => {
      await openRootFile('CHANGELOG', 'v6.8.0');
    });

    it('shows the notice of that file', async () => {
      await expectNotice(
        "To find the state of this project's repository at the time of any of these versions, check out the tags.",
      );
      expect(getText(findAuxiliaryViewer())).not.toContain(LICENSE_NOTICE);
    });
  });

  describe('after opening a file without a notice', () => {
    beforeEach(async () => {
      await openRootFile('MAINTENANCE.md', 'GitLab Maintenance Policy');
    });

    it('removes the notice', () => {
      expect(findAuxiliaryViewer()).toBeNull();
    });
  });
});

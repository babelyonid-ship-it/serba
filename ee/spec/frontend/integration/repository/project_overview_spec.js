import { capturedRequests } from 'ee_jest/integration/core/operation_helpers';
import { setQueryVariant } from 'ee_jest/integration/helpers/setup_utils';
import {
  getText,
  screen,
  waitAndClick,
  waitForAssertion,
} from 'ee_jest/integration/helpers/test_helpers';
import { getPaginatedTree as getPaginatedTreeVariants } from './fixture_variants';
import {
  PROJECT_FULL_PATH,
  expectBlobPage,
  expectTreePage,
  findTreeLink,
  mountRepositoryApp,
  useAllVisibleIntersectionObserver,
} from './test_setup';

// The README holder is a `.blob-viewer` too, so README assertions go through it.
const findReadme = () => document.querySelector('.readme-holder');
const findLastCommit = () => screen.queryByTestId('last-commit');
const findBlobAuxiliaryViewer = () => screen.queryByTestId('blob-auxiliary-viewer');
const findAlert = () => document.querySelector('.flash-container .gl-alert');

const expectProjectOverview = async () => {
  await waitForAssertion(() => {
    expect(window.location.pathname).toMatch(new RegExp(`^/${PROJECT_FULL_PATH}/?$`));
    expect(findTreeLink('files')).not.toBeNull();
  });
  await waitForAssertion(() => {
    expect(getText(findReadme())).toContain('Sample repo for testing gitlab features');
  });
};

describe('Project overview in the single repository app', () => {
  useAllVisibleIntersectionObserver();

  setupBeforeEach(async () => {
    await mountRepositoryApp({ route: '/' });

    await expectProjectOverview();
  });

  it('renders the repository root', async () => {
    expect(findTreeLink('VERSION')).not.toBeNull();
    expect(findTreeLink('README.md')).not.toBeNull();

    await waitForAssertion(() => {
      expect(getText(findLastCommit())).toContain('Add CODEOWNERS');
    });
    expect(findBlobAuxiliaryViewer()).toBeNull();
    expect(capturedRequests.getBlobAuxiliaryViewer).toBeUndefined();
  });

  it('opens a directory and comes back', async () => {
    await waitAndClick(() => findTreeLink('files'));
    await expectTreePage('files', 'ruby');

    expect(findReadme()).toBeNull();

    window.history.back();

    await expectProjectOverview();
  });

  it('opens a file and comes back', async () => {
    await waitAndClick(() => findTreeLink('VERSION'));
    await expectBlobPage('VERSION', '6.7.0.pre');

    window.history.back();

    await expectProjectOverview();
  });
});

describe('Project overview when the repository tree fails to load', () => {
  setupBeforeEach(async () => {
    setQueryVariant(getPaginatedTreeVariants).error();

    await mountRepositoryApp({ route: '/' });
  });

  it('shows an alert instead of the tree entries', async () => {
    await waitForAssertion(() => {
      expect(getText(findAlert())).toContain('An error occurred while fetching folder content.');
    });
    expect(findTreeLink('files')).toBeNull();
  });
});

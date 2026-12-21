import { capturedRequests, lastRequestVariables } from 'ee_jest/integration/core/operation_helpers';
import {
  getText,
  screen,
  waitAndClick,
  waitForAssertion,
  waitForElement,
} from 'ee_jest/integration/helpers/test_helpers';
import {
  DEFAULT_BRANCH,
  PROJECT_FULL_PATH,
  expectBlobPage,
  expectTreePage,
  findTreeLink,
  mountRepositoryApp,
  useAllVisibleIntersectionObserver,
} from './test_setup';

// Without `createMrPath` and `viewMrPath` no merge request button renders, and without
// `canSyncBranch` no sync mutation or polling is involved.
const FORK_DATASET = {
  forked: 'true',
  sourceName: 'Upstream / gitlab-test',
  sourcePath: '/upstream/gitlab-test',
  sourceDefaultBranch: 'master',
  canSyncBranch: 'false',
};

const findDivergenceMessage = () => screen.queryByTestId('divergence-message');

const expectDivergenceCounts = () =>
  waitForAssertion(() => {
    const text = getText(findDivergenceMessage());

    expect(text).toContain('29 commits behind');
    expect(text).toContain('1 commit ahead');
  });

const expectProjectOverview = () =>
  waitForAssertion(() => {
    expect(findTreeLink('VERSION')).not.toBeNull();
  });

describe('Fork info in the single repository app', () => {
  useAllVisibleIntersectionObserver();

  // First in the file: a late request from a previous test's app would be captured here.
  describe('outside a fork', () => {
    setupBeforeEach(async () => {
      await mountRepositoryApp({ route: '/' });
      await expectProjectOverview();
    });

    it('does not render the banner', () => {
      expect(findDivergenceMessage()).toBeNull();
      expect(screen.queryByTestId('forked-from-link')).toBeNull();
      expect(capturedRequests.getForkDetails).toBeUndefined();
    });
  });

  describe('on a fork', () => {
    setupBeforeEach(async () => {
      await mountRepositoryApp({ route: '/', dataset: FORK_DATASET });
      await expectProjectOverview();
    });

    it('shows the ahead and behind counts of the current ref', async () => {
      await expectDivergenceCounts();

      expect(lastRequestVariables('getForkDetails')).toEqual({
        projectPath: PROJECT_FULL_PATH,
        ref: DEFAULT_BRANCH,
      });
    });

    // A remounted banner is served from the Apollo cache without a request, so
    // only node identity tells it apart from the original.
    describe('after client-side navigation', () => {
      let message;

      beforeEach(async () => {
        await expectDivergenceCounts();
        message = await waitForElement(findDivergenceMessage);
      });

      it('keeps the same banner on a tree page', async () => {
        await waitAndClick(() => findTreeLink('files'));
        await expectTreePage('files', 'ruby');

        expect(findDivergenceMessage()).toBe(message);
        await expectDivergenceCounts();
      });

      it('keeps the same banner on a blob page', async () => {
        await waitAndClick(() => findTreeLink('VERSION'));
        await expectBlobPage('VERSION', '6.7.0.pre');

        expect(findDivergenceMessage()).toBe(message);
        await expectDivergenceCounts();
      });
    });
  });
});

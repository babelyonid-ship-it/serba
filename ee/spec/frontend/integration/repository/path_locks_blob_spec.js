import {
  screen,
  findToastMessages,
  getText,
  waitAndClick,
  waitForAssertion,
  waitForElement,
  waitForElementToBeNull,
  waitForModalConfirm,
} from 'ee_jest/integration/helpers/test_helpers';
import { setQueryVariant } from 'ee_jest/integration/helpers/setup_utils';
import { localeDateFormat } from '~/lib/utils/datetime/locale_dateformat';
import { snapshotRequests, expectGraphQLCalls } from 'ee_jest/integration/core/operation_helpers';
import { getProjectInfo } from 'ee_jest/integration/repository/fixture_variants';
import {
  mountBlob,
  mountRepositoryApp,
  findLockButton,
  findLockDisclosureToggle,
  findLockDisclosureHeader,
  findUnlockButton,
  findNoPermissionMessage,
  findRelatedLockAlert,
  findViewLockedPathButton,
  clickLockDisclosureToggle,
  findLockUserCard,
  findLockUserLink,
  findBlobOverflowMenuToggle,
  findReplaceItem,
  findDeleteItem,
  DEFAULT_BRANCH,
  PROJECT_FULL_PATH,
} from './test_setup';

const LOCK_USER = getProjectInfo.LOCKED.data.project.pathLocks.nodes[0].user;
const OTHER_LOCK_USER = getProjectInfo.FILE_LOCKED_BY_OTHER.data.project.pathLocks.nodes[0].user;

const findBlobOverflowMenu = () => screen.queryByTestId('blob-overflow-menu');

describe('Repository blob header path locks', () => {
  describe('when the file is not locked', () => {
    setupBeforeEach(async () => {
      await mountBlob();
      await waitForElement(findLockButton);
    });

    it('locks and unlocks the file without a page reload', async () => {
      const lockButton = await waitForElement(findLockButton);
      expect(getText(lockButton)).toBe('Lock');

      const baseline = snapshotRequests();
      lockButton.click();
      await waitForModalConfirm();

      await waitForElement(findLockDisclosureToggle);

      // The lock lands through the mutation plus one projectInfo refetch; the
      // blob controls stay served from the cache.
      expectGraphQLCalls(baseline, {
        expect: ['toggleLock', 'getProjectInfoEE'],
        forbid: ['getBlobControls'],
      });

      await waitForAssertion(() => {
        expect(findToastMessages()).toContain('The file is locked.');
      });

      await clickLockDisclosureToggle();
      const header = await waitForElement(findLockDisclosureHeader);
      expect(getText(header)).toContain(`Locked by ${LOCK_USER.name}`);

      const unlockButton = await waitForElement(findUnlockButton);
      expect(getText(unlockButton)).toBe('Unlock file');
      unlockButton.click();
      await waitForModalConfirm();

      await waitForElement(findLockButton);
      await waitForElementToBeNull(findLockDisclosureToggle);
      await waitForAssertion(() => {
        expect(findToastMessages()).toContain('The file is unlocked.');
      });
    });
  });

  describe('when the file is already locked by the current user', () => {
    setupBeforeEach(async () => {
      // The local time is formatted in the browser from local_time_iso8601;
      // pin the 24-hour preference before the fetch maps the value, so the
      // assertion is locale-independent.
      window.gon.time_display_format = 2;
      localeDateFormat.reset();
      setQueryVariant(getProjectInfo).locked();
      await mountBlob();
      await waitForElement(findLockDisclosureToggle);
    });

    afterEach(() => {
      delete window.gon.time_display_format;
      localeDateFormat.reset();
    });

    it('shows the lock author card and lazy-loads the extra user details', async () => {
      await clickLockDisclosureToggle();

      const header = await waitForElement(findLockDisclosureHeader);
      expect(getText(header)).toContain(`Locked by ${LOCK_USER.name}`);
      // The lock timestamp renders as a relative time next to the header.
      expect(header.querySelector('time')).not.toBe(null);

      const link = await waitForElement(findLockUserLink);
      expect(link.getAttribute('href')).toBe(LOCK_USER.webPath);

      // Opening the disclosure fetches extra details from /api/v4/users/:id.
      await waitForAssertion(() => {
        expect(getText(findLockUserCard())).toContain('Release manager');
      });
      const cardText = getText(findLockUserCard());
      expect(cardText).toContain('GitLab');
      expect(cardText).toContain('Terminal 3');
      expect(cardText).toContain('15:30');
    });
  });

  describe('when the file is locked by someone else', () => {
    setupBeforeEach(async () => {
      setQueryVariant(getProjectInfo).fileLockedByOther();
      await mountBlob();
      await waitForElement(findLockDisclosureToggle);
    });

    it('shows who holds the lock and denies unlocking', async () => {
      await clickLockDisclosureToggle();

      const message = await waitForElement(findNoPermissionMessage);
      expect(getText(message)).toBe('You do not have permission to unlock this file.');
      expect(findUnlockButton()).toBe(null);
      expect(getText(findLockDisclosureHeader())).toContain(`Locked by ${OTHER_LOCK_USER.name}`);
    });
  });

  describe('when a parent directory is locked', () => {
    setupBeforeEach(async () => {
      setQueryVariant(getProjectInfo).directoryLocked();
      await mountRepositoryApp({ route: `/-/blob/${DEFAULT_BRANCH}/encoding/test.txt` });
      await waitForElement(findLockDisclosureToggle);
    });

    it('points the user at the locked directory instead of offering an unlock', async () => {
      await clickLockDisclosureToggle();

      const alert = await waitForElement(findRelatedLockAlert);
      expect(getText(alert)).toBe(
        'The parent directory "encoding" is locked. To unlock this file, unlock "encoding".',
      );

      const viewLock = findViewLockedPathButton();
      expect(viewLock.getAttribute('href')).toBe(
        `/${PROJECT_FULL_PATH}/-/tree/${DEFAULT_BRANCH}/encoding`,
      );
      expect(findUnlockButton()).toBe(null);
    });
  });

  describe('when a different path is locked', () => {
    setupBeforeEach(async () => {
      // Lock on "encoding"; VERSION must not match it (prefix matching uses
      // "encoding/", so only files inside the directory inherit the lock).
      setQueryVariant(getProjectInfo).directoryLocked();
      await mountBlob();
      // The Lock button only renders once projectInfo has landed, so its
      // presence makes the toggle's absence meaningful.
      await waitForElement(findLockButton);
    });

    it('still offers a plain Lock', async () => {
      const lockButton = await waitForElement(findLockButton);
      expect(getText(lockButton)).toBe('Lock');
      expect(findLockDisclosureToggle()).toBe(null);
    });
  });

  describe('File actions when the file is locked by someone else', () => {
    describe('on the default branch', () => {
      setupBeforeEach(async () => {
        setQueryVariant(getProjectInfo).fileLockedByOther();
        await mountBlob();
        // The Locked toggle is served by the same projectInfo query the menu
        // reads, so its presence means the lock state has landed.
        await waitForElement(findLockDisclosureToggle);
      });

      it('disables Replace and Delete', async () => {
        await waitAndClick(findBlobOverflowMenuToggle);

        const replaceItem = await waitForElement(findReplaceItem);
        expect(replaceItem.disabled).toBe(true);
        expect(findDeleteItem().disabled).toBe(true);
      });
    });

    describe('on a non-default branch', () => {
      setupBeforeEach(async () => {
        setQueryVariant(getProjectInfo).fileLockedByOther();
        await mountBlob('VERSION', { ref: 'feature' });
        await waitForElement(findLockDisclosureToggle);
      });

      it('keeps Replace and Delete enabled', async () => {
        await waitAndClick(findBlobOverflowMenuToggle);

        const replaceItem = await waitForElement(findReplaceItem);
        expect(replaceItem.disabled).toBe(false);
        expect(findDeleteItem().disabled).toBe(false);
      });
    });
  });

  describe('when a reporter views a file inside a locked directory', () => {
    setupBeforeEach(async () => {
      setQueryVariant(getProjectInfo).directoryLockedAsReporter();
      await mountRepositoryApp({ route: `/-/blob/${DEFAULT_BRANCH}/encoding/test.txt` });
      await waitForElement(findLockDisclosureToggle);
    });

    // Regression test for !250523: users who cannot create locks must still
    // see the lock state of a parent directory.
    it('still surfaces the parent directory lock', async () => {
      await clickLockDisclosureToggle();

      const alert = await waitForElement(findRelatedLockAlert);
      expect(getText(alert)).toBe(
        'The parent directory "encoding" is locked. To unlock this file, unlock "encoding".',
      );
      expect(findUnlockButton()).toBe(null);
    });
  });

  describe('when file locks are not licensed', () => {
    let baseline;

    setupBeforeEach(async () => {
      baseline = snapshotRequests();
      await mountBlob('VERSION', { glLicensedFeatures: { fileLocks: false } });
      await waitForElement(findBlobOverflowMenu);
    });

    it('renders no lock button', async () => {
      // The overflow menu still fetches project info, so the page has settled
      // once both operations landed; only then is the absence meaningful.
      await waitForAssertion(() => {
        expectGraphQLCalls(baseline, {
          expect: ['getBlobControls', 'getProjectInfoEE'],
          forbid: [],
        });
      });

      expect(findLockButton()).toBe(null);
      expect(findLockDisclosureToggle()).toBe(null);
    });
  });

  describe('when the user cannot create locks and none exist', () => {
    let baseline;

    setupBeforeEach(async () => {
      setQueryVariant(getProjectInfo).cannotCreateLock();
      baseline = snapshotRequests();
      await mountBlob();
      await waitForElement(findBlobOverflowMenu);
    });

    it('renders no lock button', async () => {
      await waitForAssertion(() => {
        expectGraphQLCalls(baseline, { expect: ['getProjectInfoEE'], forbid: [] });
      });

      expect(findLockButton()).toBe(null);
      expect(findLockDisclosureToggle()).toBe(null);
    });
  });
});

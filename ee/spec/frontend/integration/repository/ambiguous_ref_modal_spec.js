import {
  screen,
  waitAndClick,
  waitForAssertion,
  waitForElement,
  waitForElementToBeNull,
  within,
} from 'ee_jest/integration/helpers/test_helpers';
import {
  expectBlobPage,
  expectTreePage,
  findTreeLink,
  mountRepositoryApp,
  useAllVisibleIntersectionObserver,
} from './test_setup';

// A hidden modal stays in the DOM, and ByRole ignores hidden elements.
const findModal = () =>
  screen.queryByRole('dialog', { name: 'Which reference do you want to view?' });

const expectProjectOverview = () =>
  waitForAssertion(() => {
    expect(findTreeLink('VERSION')).not.toBeNull();
  });

describe('Ambiguous ref modal in the single repository app', () => {
  useAllVisibleIntersectionObserver();

  describe('with an ambiguous ref', () => {
    setupBeforeEach(async () => {
      await mountRepositoryApp({ route: '/', dataset: { ambiguousRef: 'true' } });
      await expectProjectOverview();
    });

    it('opens on load', async () => {
      const modal = await waitForElement(findModal);

      expect(modal.querySelector('code').textContent).toBe('master');
    });

    describe('after closing it and navigating client-side', () => {
      beforeEach(async () => {
        const modal = await waitForElement(findModal);

        // The footer buttons reload the page, so only the header button closes it.
        within(modal).getByRole('button', { name: 'Close' }).click();
        await waitForElementToBeNull(findModal);
      });

      it('does not open again on a tree page', async () => {
        await waitAndClick(() => findTreeLink('files'));
        await expectTreePage('files', 'ruby');

        expect(findModal()).toBeNull();
      });

      it('does not open again on a blob page', async () => {
        await waitAndClick(() => findTreeLink('VERSION'));
        await expectBlobPage('VERSION', '6.7.0.pre');

        expect(findModal()).toBeNull();
      });
    });
  });

  describe('without an ambiguous ref', () => {
    setupBeforeEach(async () => {
      await mountRepositoryApp({ route: '/' });
      await expectProjectOverview();
    });

    it('does not open', async () => {
      expect(findModal()).toBeNull();

      await waitAndClick(() => findTreeLink('files'));
      await expectTreePage('files', 'ruby');

      expect(findModal()).toBeNull();
    });
  });
});

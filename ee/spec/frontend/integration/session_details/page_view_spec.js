import {
  getText,
  waitAndClick,
  waitForAssertion,
  waitForElement,
} from 'ee_jest/integration/helpers/test_helpers';
import {
  expectSessionAction,
  findCancelSessionButton,
  findErrorAlertText,
  findInProgressTodoSpinner,
  findLocationItems,
  findPlanSection,
  findRetrySessionButton,
  findSidebarToggle,
  findStatusBadge,
  findTodoDescriptions,
  isSidebarCollapsed,
  mountSessionDetailsPage,
} from './test_setup';

describe('Session details page', () => {
  describe('with the default session', () => {
    setupBeforeEach(async () => {
      mountSessionDetailsPage();
      await waitForElement(findPlanSection);
    });

    it('shows the session details in the sidebar', () => {
      expect(
        findLocationItems()
          .map((item) => getText(item))
          .at(-1),
      ).toBe('Handbook');
    });

    it('lists the agent todos from the latest plan', () => {
      expect(findTodoDescriptions().map((todo) => getText(todo))).toEqual([
        'Read the repository',
        'Write the README',
        'Open a merge request',
      ]);
    });

    describe('when the sidebar toggle in the panel header is clicked', () => {
      beforeEach(async () => {
        await waitAndClick(findSidebarToggle);
      });

      it('collapses the session details sidebar', async () => {
        await waitForAssertion(() => expect(isSidebarCollapsed()).toBe(true));
      });
    });
  });

  describe.each`
    status         | variant     | statusBadge  | canCancel | canRetry | errorAlert                                                             | isActive
    ${'a running'} | ${'BASE'}   | ${'Running'} | ${true}   | ${false} | ${null}                                                                | ${true}
    ${'a failed'}  | ${'FAILED'} | ${'Failed'}  | ${false}  | ${true}  | ${'Session failed This session started but failed before completing.'} | ${false}
  `(
    'for $status session',
    ({ variant, statusBadge, canCancel, canRetry, errorAlert, isActive }) => {
      setupBeforeEach(async () => {
        mountSessionDetailsPage(variant);
        await waitForElement(findPlanSection);
      });

      it(`shows the "${statusBadge}" status badge`, () => {
        expect(getText(findStatusBadge())).toBe(statusBadge);
      });

      it(`${canCancel ? 'offers' : 'does not offer'} to cancel the session`, () => {
        expectSessionAction(findCancelSessionButton, canCancel);
      });

      it(`${canRetry ? 'offers' : 'does not offer'} to retry the session`, () => {
        expectSessionAction(findRetrySessionButton, canRetry);
      });

      it(`${errorAlert ? 'shows' : 'does not show'} the error alert`, () => {
        expect(findPlanSection()).not.toBeNull();
        expect(findErrorAlertText()).toBe(errorAlert);
      });

      it(`${isActive ? 'shows' : 'does not show'} the in-progress todo as running`, () => {
        expect(findTodoDescriptions()).toHaveLength(3);
        expect(findInProgressTodoSpinner() !== null).toBe(isActive);
      });
    },
  );
});

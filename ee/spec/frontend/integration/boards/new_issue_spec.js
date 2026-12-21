import {
  screen,
  within,
  getText,
  waitAndClick,
  waitAndSetValue,
  waitForAssertion,
  waitForElement,
} from 'ee_jest/integration/helpers/test_helpers';
import {
  createPortalElement,
  findEnabledEditButton,
} from 'ee_jest/integration/work_items/test_helpers';
import { lastRequestVariables } from 'ee_jest/integration/core/operation_helpers';
import { setQueryVariant } from 'ee_jest/integration/helpers/setup_utils';
import projectBoardVariants from './fixture_variants/board_drawer_project_board';
import { DRAWER_CURRENT_ITERATION, DRAWER_LISTS, GROUP_PROJECT } from './handlers';
import {
  closeDrawerIfOpen,
  findBoardCardByTitle,
  findCardByTitle,
  findDrawerTitle,
  findInWorkItemDrawer,
  findListByHeaderText,
  findOptionByText,
  mountBoardApp,
  mountDrawerBoardApp,
  waitForBoard,
  waitForDrawerBoard,
} from './test_setup';

const TITLE = 'new issue';
const GROUP_ISSUE_TITLE = 'New group board issue';
const MILESTONE_LIST = DRAWER_LISTS.find(({ listType }) => listType === 'milestone');
const ITERATION_LIST = DRAWER_LISTS.find(({ listType }) => listType === 'iteration');

const findInList = (header, selector) =>
  findListByHeaderText(header)?.querySelector(selector) ?? null;
const findNewCard = () => findBoardCardByTitle(TITLE);
const findWeightWidget = () => findInWorkItemDrawer('work-item-weight');
const findWeightInput = () => findWeightWidget()?.querySelector('#weight-widget-input') ?? null;
const findWeightApplyButton = () => {
  const widget = findWeightWidget();
  return widget ? within(widget).queryByTestId('apply-button') : null;
};
const findCardWeight = () =>
  findNewCard()?.querySelector('.board-card-weight .board-card-info-text') ?? null;
const findMilestoneWidget = () => findInWorkItemDrawer('work-item-milestone');
const findIterationWidget = () => findInWorkItemDrawer('work-item-iteration');
const createInput = () => lastRequestVariables('CreateIssue').input;

const findBacklog = () => findListByHeaderText('Open');
const findInBacklog = (testId) => {
  const list = findBacklog();
  return list ? within(list).queryByTestId(testId) : null;
};
const findGroupBacklogCard = () => findCardByTitle(findBacklog(), GROUP_ISSUE_TITLE);
const findBacklogCount = () => getText(findInBacklog('issue-count-badge'));
const findNewIssueForm = () => findBacklog()?.querySelector('.board-new-issue-form') ?? null;
const findInNewIssueForm = (testId) => {
  const form = findNewIssueForm();
  return form ? within(form).queryByTestId(testId) : null;
};
const findProjectDropdownToggle = () =>
  findInNewIssueForm('project-select-dropdown')?.querySelector('button') ?? null;

// The board opens the issue it creates in the drawer.
async function createIssueInList(header) {
  await waitAndClick(() => findInList(header, '[aria-label="Create new issue"]'));
  await waitAndSetValue(() => findInList(header, '.board-new-issue-form .form-control'), TITLE);
  await waitAndClick(() => findInList(header, '[data-testid="create-button"]'));
  await waitForAssertion(() => expect(getText(findDrawerTitle())).toBe(TITLE));
}

describe('Creating an issue in a board list', () => {
  afterEach(() => closeDrawerIfOpen());

  describe('in the Open list', () => {
    setupBeforeEach(async () => {
      await mountDrawerBoardApp();
      await waitForDrawerBoard();
      await createIssueInList('Open');
    });

    describe('when a weight is set in the drawer', () => {
      beforeEach(async () => {
        await waitAndClick(findEnabledEditButton(findWeightWidget));
        await waitAndSetValue(findWeightInput, '10');
        await waitAndClick(findWeightApplyButton);
      });

      it('shows the weight on the new card', async () => {
        await waitForAssertion(() => expect(getText(findCardWeight())).toBe('10'));
        expect(lastRequestVariables('workItemUpdate').input.weightWidget).toEqual({ weight: 10 });
      });
    });
  });

  describe('in a milestone list', () => {
    setupBeforeEach(async () => {
      await mountDrawerBoardApp();
      await waitForDrawerBoard();
      await createIssueInList(MILESTONE_LIST.title);
    });

    it('creates the issue in the milestone', () => {
      expect(createInput()).toMatchObject({ milestoneId: MILESTONE_LIST.milestone.id });
    });

    describe('when the milestone is edited in the drawer', () => {
      beforeEach(() => waitAndClick(findEnabledEditButton(findMilestoneWidget)));

      it('lists the milestone', async () => {
        await waitForElement(() =>
          findOptionByText(findMilestoneWidget(), MILESTONE_LIST.milestone.title),
        );
      });
    });
  });

  describe('in an iteration list', () => {
    setupBeforeEach(async () => {
      await mountDrawerBoardApp();
      await waitForDrawerBoard();
      await createIssueInList(ITERATION_LIST.title);
      await waitForElement(findIterationWidget);
    });

    it('creates the issue in the iteration and shows it in the drawer', () => {
      expect(createInput()).toMatchObject({ iterationId: ITERATION_LIST.iteration.id });
      expect(getText(findIterationWidget())).toContain(ITERATION_LIST.iteration.title);
    });
  });

  describe('when the board is scoped to the current iteration', () => {
    setupBeforeEach(async () => {
      setQueryVariant(projectBoardVariants).currentIteration();
      await mountDrawerBoardApp();
      await waitForDrawerBoard();
      await createIssueInList('Open');
      await waitForElement(findIterationWidget);
    });

    it('creates the issue in the current iteration', () => {
      expect(createInput()).toMatchObject({
        iterationWildcardId: 'CURRENT',
        iterationCadenceId: DRAWER_CURRENT_ITERATION.iterationCadence.id,
      });
      expect(findNewCard()).not.toBeNull();
      expect(getText(findIterationWidget())).toContain(ITERATION_LIST.iteration.title);
    });
  });

  describe('in a group board', () => {
    // The drawer lazy-loads its detail view; loading it here keeps that one-time cost out of the test.
    beforeAll(() => import('ee_else_ce/work_items/components/work_item_detail.vue'));

    setupBeforeEach(async () => {
      createPortalElement();
      mountBoardApp({ boardType: 'group' });
      await waitForBoard();

      await waitAndClick(() => findInBacklog('new-issue-btn'));
      await waitAndSetValue(
        () => findNewIssueForm()?.querySelector('input[name="issue_title"]') ?? null,
        GROUP_ISSUE_TITLE,
      );
      await waitAndClick(findProjectDropdownToggle);
      await waitAndClick(() => screen.queryByTestId(`listbox-item-${GROUP_PROJECT.id}`));
    });

    it('shows the selected project in the form', () => {
      expect(getText(findProjectDropdownToggle())).toBe(GROUP_PROJECT.name);
    });

    it('does not show the issue in the backlog', () => {
      expect(findGroupBacklogCard()).toBeNull();
      expect(findBacklogCount()).toBe('0');
    });

    describe('when the issue is created', () => {
      beforeEach(async () => {
        await waitAndClick(() => findInNewIssueForm('create-button'));
        await waitForAssertion(() => expect(findGroupBacklogCard()).not.toBeNull());
      });

      it('adds the issue to the backlog and closes the form', () => {
        expect(findGroupBacklogCard()).not.toBeNull();
        expect(findBacklogCount()).toBe('1');
        expect(findNewIssueForm()).toBeNull();
      });

      it('opens the issue in the drawer', async () => {
        await waitForAssertion(() => expect(getText(findDrawerTitle())).toBe(GROUP_ISSUE_TITLE));
      });

      it('creates the issue in the selected project', () => {
        expect(createInput()).toMatchObject({
          title: GROUP_ISSUE_TITLE,
          projectPath: GROUP_PROJECT.fullPath,
        });
      });
    });
  });
});

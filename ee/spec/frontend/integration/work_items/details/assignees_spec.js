import autocompleteUsers from 'test_fixtures/graphql/work_items/integration/workspace_autocomplete_users_search.query.graphql.json';
import currentUserResponse from 'test_fixtures/graphql/work_items/integration/current_user.query.graphql.json';
import * as testHelpers from 'ee_jest/integration/helpers/test_helpers';
import * as workItemsHelpers from 'ee_jest/integration/work_items/test_helpers';
import { setQueryVariant } from 'ee_jest/integration/helpers/setup_utils';
import { lastRequestVariables } from 'ee_jest/integration/core/operation_helpers';
import namespaceWorkItemFeatures from 'test_fixtures/graphql/work_items/integration/namespace_work_item_features.query.graphql.json';
import {
  namespaceWorkItemFeatures as namespaceWorkItemFeaturesVariants,
  restWorkItemsList,
  workspaceAutocompleteUsersSearch as workspaceAutocompleteUsersSearchVariants,
} from 'ee_jest/integration/work_items/fixture_variants';
import {
  setupWorkItemsListApollo,
  createWorkItemsListRouter,
  setupWorkItemsDrawerHooks,
  mountWorkItemsListApp,
} from '../drawer_shared_test_helpers';
import {
  mountListWithQuery,
  useFilterSpec,
  useListFixture,
} from '../list/filter_shared_test_helpers';

setupWorkItemsListApollo();

const { currentUser } = currentUserResponse.data;
const otherUser = autocompleteUsers.data.namespace.users.find(({ id }) => id !== currentUser.id);
const { findAssigneesWidget } = workItemsHelpers;
const findOptionNames = () =>
  testHelpers
    .within(findAssigneesWidget())
    .queryAllByRole('option')
    .map((option) => testHelpers.getText(option));
const findSearchInput = () => findAssigneesWidget()?.querySelector('input[type="search"]') ?? null;
const findAssignYourself = () =>
  findAssigneesWidget()?.querySelector('[data-testid="assign-self"]') ?? null;

// The drawer is served the recorded work item, so opening the epic with the same iid keeps
// the widget from fetching it again while its listbox is open.
const epic = restWorkItemsList.GROUP_EPICS.find(
  (item) => String(item.iid) === namespaceWorkItemFeatures.data.namespace.workItem.iid,
);
const findEpicRow = () => document.querySelector(`#issuable_${epic.id}`);

// Assigning and unassigning a picked user is covered by describeDrawerInteractions in
// drawer_shared_test_helpers.js.
describe('Work item assignees widget', () => {
  const router = createWorkItemsListRouter();

  setupWorkItemsDrawerHooks();

  describe('when the work item has no assignees', () => {
    const openDrawer = async () => {
      setQueryVariant(namespaceWorkItemFeaturesVariants).noAssignees();

      mountWorkItemsListApp({ router });

      await testHelpers.waitForElement(workItemsHelpers.findIssueToEdit);
      await workItemsHelpers.selectIssue();
      await testHelpers.waitForElement(findAssigneesWidget);
    };

    describe('when the assignees dropdown is open', () => {
      setupBeforeEach(async () => {
        await openDrawer();
        await workItemsHelpers.startEditing(findAssigneesWidget);
      });

      it('lists the project users', async () => {
        await testHelpers.waitForAssertion(() => {
          expect(findOptionNames()).toEqual(
            expect.arrayContaining([
              expect.stringContaining(currentUser.name),
              expect.stringContaining(otherUser.name),
            ]),
          );
        });
      });

      // Matching users is the server's job, so the frontend's part is sending the typed name.
      describe('when a name is typed in the search', () => {
        beforeEach(async () => {
          await testHelpers.waitAndSetValue(findSearchInput, otherUser.name);
        });

        it('searches by the typed name', async () => {
          await testHelpers.waitForAssertion(() => {
            expect(lastRequestVariables('workspaceAutocompleteUsersSearch')).toMatchObject({
              search: otherUser.name,
            });
          });
        });
      });
    });

    describe('with the drawer open', () => {
      setupBeforeEach(openDrawer);

      it('offers to assign the current user and lists no assignee', async () => {
        await testHelpers.waitForElement(findAssignYourself);

        expect(workItemsHelpers.findAssigneeLinks()).toEqual([]);
      });

      describe('when the current user assigns themselves', () => {
        beforeEach(async () => {
          await testHelpers.waitAndClick(findAssignYourself);
        });

        it('shows the current user on the work item and its list row', async () => {
          await testHelpers.waitForElementToBeNull(findAssignYourself);
          expect(testHelpers.getText(findAssigneesWidget())).toContain(currentUser.name);

          // The widget shows its own selection before the mutation returns, so the list row,
          // which reads the cache, is what proves the server's answer was written.
          await testHelpers.waitForAssertion(() => {
            expect(
              workItemsHelpers.findAssigneeLinks().map((link) => link.getAttribute('href')),
            ).toEqual([currentUser.webPath]);
          });
        });
      });
    });
  });
});

describe('Work item assignees widget on a group page', () => {
  const { firstUser } = workItemsHelpers;

  useFilterSpec();

  setupBeforeEach(async () => {
    setQueryVariant(workspaceAutocompleteUsersSearchVariants).group();
    useListFixture('GROUP_EPICS');

    mountListWithQuery(`?type[]=${epic.work_item_type.id}`, { isGroup: true });

    await testHelpers.waitAndClick(findEpicRow);
    await testHelpers.waitForElement(workItemsHelpers.findWorkItemDetail);
    await workItemsHelpers.startEditing(findAssigneesWidget);
  });

  it('lists the users of the group', async () => {
    await testHelpers.waitForAssertion(() => {
      expect(findOptionNames()).toEqual(
        expect.arrayContaining([expect.stringContaining(firstUser.name)]),
      );
    });
    expect(lastRequestVariables('workspaceAutocompleteUsersSearch')).toMatchObject({
      fullPath: epic.namespace.full_path,
      isProject: false,
    });
  });

  describe('when a group user is assigned', () => {
    beforeEach(async () => {
      await testHelpers.waitAndClick(workItemsHelpers.findUserListboxItem);
      workItemsHelpers.closeListbox(findAssigneesWidget);
    });

    it('shows the user on the work item', async () => {
      await testHelpers.waitForAssertion(() => {
        expect(testHelpers.getText(findAssigneesWidget())).toContain(firstUser.name);
      });
    });

    describe('when the assignees are cleared', () => {
      beforeEach(async () => {
        await testHelpers.waitForAssertion(() => {
          expect(testHelpers.getText(findAssigneesWidget())).toContain(firstUser.name);
        });
        await workItemsHelpers.startEditing(findAssigneesWidget);
        await testHelpers.waitAndClick(workItemsHelpers.findClearButton(findAssigneesWidget));
      });

      it('shows None', async () => {
        await testHelpers.waitForAssertion(() => {
          expect(testHelpers.getText(findAssigneesWidget())).not.toContain(firstUser.name);
          expect(testHelpers.getText(findAssigneesWidget())).toContain('None');
        });
      });
    });
  });
});

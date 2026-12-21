import { GlEmptyState, GlLoadingIcon } from '@gitlab/ui';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import MockAdapter from 'axios-mock-adapter';
import { HTTP_STATUS_OK, HTTP_STATUS_TOO_MANY_REQUESTS } from '@gitlab/frontend-utils';
import { mountExtended, extendedWrapper } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { createMockDirective } from 'helpers/vue_mock_directive';
import { createAlert } from '~/alert';
import axios from '~/lib/utils/axios_utils';

import { STATUSES } from '~/import_entities/constants';
import { ROOT_NAMESPACE } from '~/import_entities/import_groups/constants';
import ImportTable from '~/import_entities/import_groups/components/import_table.vue';
import ImportStatus from '~/import_entities/import_groups/components/import_status.vue';
import ImportTargetCell from '~/import_entities/import_groups/components/import_target_cell.vue';
import ImportHistoryLink from '~/import_entities/import_groups/components/import_history_link.vue';
import importGroupsMutation from '~/import_entities/import_groups/graphql/mutations/import_groups.mutation.graphql';
import PaginationBar from '~/vue_shared/components/pagination_bar/pagination_bar.vue';
import PaginationLinks from '~/vue_shared/components/pagination_links.vue';
import searchNamespacesWhereUserCanImportProjectsQuery from '~/import_entities/import_projects/graphql/queries/search_namespaces_where_user_can_import_projects.query.graphql';

import {
  AVAILABLE_NAMESPACES,
  availableNamespacesFixture,
  generateFakeEntry,
} from '../graphql/fixtures';

jest.mock('~/alert');
jest.mock('~/import_entities/import_groups/services/status_poller');

Vue.use(VueApollo);

describe('import table', () => {
  let wrapper;
  let apolloProvider;
  let axiosMock;

  const SOURCE_URL = 'https://demo.host';
  const FAKE_GROUP = generateFakeEntry({ id: 1, status: STATUSES.NONE });
  const FAKE_GROUPS = [
    generateFakeEntry({ id: 1, status: STATUSES.NONE }),
    generateFakeEntry({ id: 2, status: STATUSES.FINISHED }),
    generateFakeEntry({ id: 3, status: STATUSES.NONE }),
    generateFakeEntry({ id: 4, status: STATUSES.FINISHED, hasFailures: true }),
  ];

  const FAKE_PAGE_INFO = { page: 1, perPage: 20, total: 40, totalPages: 2 };
  const FAKE_VERSION_VALIDATION = {
    features: {
      projectMigration: { available: false, minVersion: '14.8.0' },
      sourceInstanceVersion: '14.6.0',
    },
  };

  const findSomethingWentWrongEmptyState = () =>
    wrapper.findByTestId('something-went-wrong-empty-state');
  const findImportAllSelectedDropdown = () =>
    wrapper.findComponentByTestId('import-selected-groups-dropdown');
  const findRowImportDropdownAtIndex = (idx) =>
    wrapper.findAll('tbody td button').wrappers.filter((w) => w.text() === 'Import with projects')[
      idx
    ];
  const findPaginationDropdown = () => wrapper.findByTestId('page-size');
  const findTargetNamespaceInput = (rowWrapper) =>
    extendedWrapper(rowWrapper).findByTestId('target-namespace-input');
  const findPaginationDropdownText = () => findPaginationDropdown().find('button').text();
  const findSelectionCount = () => wrapper.findByTestId('selection-count');
  const findHistoryLink = () => wrapper.findByTestId('history-link');
  const findUnavailableFeaturesWarning = () => wrapper.findByTestId('unavailable-features-alert');
  const findImportProjectsWarning = () => wrapper.findComponentByTestId('import-projects-warning');
  const findAllImportStatuses = () => wrapper.findAllComponents(ImportStatus);

  const findFirstImportTargetCell = () => wrapper.findAllComponents(ImportTargetCell).at(0);
  const findFirstImportTargetNamespaceText = () =>
    findFirstImportTargetCell().find('[aria-haspopup]').text();

  const triggerSelectAllCheckbox = (checked = true) =>
    wrapper.find('thead input[type=checkbox]').setChecked(checked);

  const findRowCheckbox = (idx) => wrapper.findAll('tbody td input[type=checkbox]').at(idx);
  const selectRow = (idx) => findRowCheckbox(idx).setChecked(true);

  const createComponent = ({ bulkImportSourceGroups, importGroups, defaultTargetNamespace }) => {
    apolloProvider = createMockApollo(
      [
        [
          searchNamespacesWhereUserCanImportProjectsQuery,
          () => Promise.resolve(availableNamespacesFixture),
        ],
      ],
      {
        Query: {
          bulkImportSourceGroups,
        },
        Mutation: {
          importGroups,
        },
      },
    );

    wrapper = mountExtended(ImportTable, {
      propsData: {
        groupPathRegex: /.*/,
        jobsPath: '/fake_job_path',
        sourceUrl: SOURCE_URL,
        historyPath: '/fake_history_path',
        historyShowPath: '/:id/fake_history_path',
        defaultTargetNamespace,
        importGroupPath: '/fakepath/#import-group-pane',
      },
      directives: {
        GlTooltip: createMockDirective('gl-tooltip'),
      },
      apolloProvider,
    });
  };

  beforeAll(() => {
    gon.api_version = 'v4';
  });

  beforeEach(() => {
    axiosMock = new MockAdapter(axios);
    axiosMock.onGet(/.*\/exists$/, () => []).reply(HTTP_STATUS_OK, { exists: false });
  });

  describe('loading state', () => {
    it('renders loading icon while performing request', async () => {
      createComponent({
        bulkImportSourceGroups: () => new Promise(() => {}),
      });
      await waitForPromises();

      expect(wrapper.findComponent(GlLoadingIcon).exists()).toBe(true);
    });

    describe('when request is completed', () => {
      it('does not render loading icon', async () => {
        createComponent({
          bulkImportSourceGroups: () => [],
        });
        await waitForPromises();

        expect(wrapper.findComponent(GlLoadingIcon).exists()).toBe(false);
      });
    });
  });

  describe('empty state', () => {
    describe('when no groups are available for import', () => {
      it('renders message about empty state', async () => {
        createComponent({
          bulkImportSourceGroups: () => ({
            nodes: [],
            pageInfo: FAKE_PAGE_INFO,
            versionValidation: FAKE_VERSION_VALIDATION,
          }),
        });
        await waitForPromises();

        expect(wrapper.findComponent(GlEmptyState).props().title).toBe('No groups found');
      });
    });
  });

  it('renders "History" link', () => {
    createComponent({ bulkImportSourceGroups: () => [] });

    expect(findHistoryLink().attributes('href')).toBe('/fake_history_path');
  });

  it('renders import row for each group in response', async () => {
    createComponent({
      bulkImportSourceGroups: () => ({
        nodes: FAKE_GROUPS,
        pageInfo: FAKE_PAGE_INFO,
        versionValidation: FAKE_VERSION_VALIDATION,
      }),
    });
    await waitForPromises();

    expect(wrapper.findAll('tbody tr')).toHaveLength(FAKE_GROUPS.length);
  });

  it('renders correct import status for each group', async () => {
    const expectedStatuses = ['Not started', 'Complete', 'Not started', 'Partially completed'];

    createComponent({
      bulkImportSourceGroups: () => ({
        nodes: FAKE_GROUPS,
        pageInfo: FAKE_PAGE_INFO,
        versionValidation: FAKE_VERSION_VALIDATION,
      }),
    });
    await waitForPromises();

    expect(findAllImportStatuses().wrappers.map((w) => w.text())).toEqual(expectedStatuses);
  });

  it('renders import history link for imports with id', async () => {
    createComponent({
      bulkImportSourceGroups: () => ({
        nodes: FAKE_GROUPS,
        pageInfo: FAKE_PAGE_INFO,
        versionValidation: FAKE_VERSION_VALIDATION,
      }),
    });
    await waitForPromises();

    const importHistoryLinks = wrapper.findAllComponents(ImportHistoryLink);

    expect(importHistoryLinks).toHaveLength(2);
    expect(importHistoryLinks.at(0).props('id')).toBe(FAKE_GROUPS[1].id);
    expect(importHistoryLinks.at(1).props('id')).toBe(FAKE_GROUPS[3].id);

    expect(importHistoryLinks.at(0).attributes('href')).toBe(
      `/${FAKE_GROUPS[1].id}/fake_history_path`,
    );
    expect(importHistoryLinks.at(1).attributes('href')).toBe(
      `/${FAKE_GROUPS[3].id}/fake_history_path`,
    );
  });

  describe('selecting import target namespace', () => {
    describe('when lastImportTarget is not defined', () => {
      beforeEach(async () => {
        createComponent({
          bulkImportSourceGroups: () => ({
            nodes: [
              {
                ...generateFakeEntry({ id: 1, status: STATUSES.NONE }),
                lastImportTarget: null,
              },
            ],
            pageInfo: FAKE_PAGE_INFO,
            versionValidation: FAKE_VERSION_VALIDATION,
          }),
        });

        await waitForPromises();
      });

      it('does not pre-select target namespace', () => {
        expect(findFirstImportTargetNamespaceText()).toBe('Select parent group');
      });

      it('does not validate by default', () => {
        expect(wrapper.find('tbody tr').text()).not.toContain('Select a parent group.');
      });

      describe('when import button is clicked', () => {
        it('triggers validations', async () => {
          await findRowImportDropdownAtIndex(0).trigger('click');

          expect(wrapper.find('tbody tr').text()).toContain('Select a parent group.');
        });
      });

      describe('when root namespace is selected', () => {
        it('is valid', async () => {
          findFirstImportTargetCell().vm.$emit('update-target-namespace', {
            fullPath: '',
          });
          await findRowImportDropdownAtIndex(0).trigger('click');

          expect(wrapper.find('tbody tr').text()).not.toContain('Select a parent group.');
          expect(findFirstImportTargetNamespaceText()).toBe('No parent');
        });
      });

      describe('when target namespace is selected', () => {
        it('is valid', async () => {
          findFirstImportTargetCell().vm.$emit('update-target-namespace', {
            fullPath: 'gitlab-org',
          });
          await findRowImportDropdownAtIndex(0).trigger('click');

          expect(wrapper.find('tbody tr').text()).not.toContain('Select a parent group.');
          expect(findFirstImportTargetNamespaceText()).toBe('gitlab-org');
        });
      });
    });

    describe('when lastImportTarget is set', () => {
      it('correctly maintains root namespace as last import target', async () => {
        createComponent({
          bulkImportSourceGroups: () => ({
            nodes: [
              {
                ...generateFakeEntry({ id: 1, status: STATUSES.NONE }),
                lastImportTarget: {
                  id: 1,
                  targetNamespace: ROOT_NAMESPACE.fullPath,
                  newName: 'does-not-matter',
                },
              },
            ],
            pageInfo: FAKE_PAGE_INFO,
            versionValidation: FAKE_VERSION_VALIDATION,
          }),
        });

        await waitForPromises();

        expect(findFirstImportTargetNamespaceText()).toBe('No parent');
      });
    });

    it('correctly maintains target namespace as last import target', async () => {
      const targetNamespace = AVAILABLE_NAMESPACES[1];

      createComponent({
        bulkImportSourceGroups: () => ({
          nodes: [
            {
              ...generateFakeEntry({ id: 1, status: STATUSES.FINISHED }),
              lastImportTarget: {
                id: 1,
                targetNamespace: targetNamespace.fullPath,
                newName: 'does-not-matter',
              },
            },
          ],
          pageInfo: FAKE_PAGE_INFO,
          versionValidation: FAKE_VERSION_VALIDATION,
        }),
      });

      await waitForPromises();

      expect(findFirstImportTargetNamespaceText()).toBe(targetNamespace.fullPath);
    });

    describe('when some target namespaces are missing', () => {
      it('displays `select parent group` error for the correct rows', async () => {
        createComponent({
          bulkImportSourceGroups: () => ({
            nodes: [
              {
                ...generateFakeEntry({ id: 1, status: STATUSES.NONE }),
                lastImportTarget: null,
              },
              {
                ...generateFakeEntry({ id: 2, status: STATUSES.NONE }),
                lastImportTarget: null,
              },
              {
                ...generateFakeEntry({ id: 3, status: STATUSES.NONE }),
                lastImportTarget: {
                  id: 3,
                  targetNamespace: AVAILABLE_NAMESPACES[0].fullPath,
                  newName: 'valid-group',
                },
              },
            ],
            pageInfo: FAKE_PAGE_INFO,
            versionValidation: FAKE_VERSION_VALIDATION,
          }),
        });

        await waitForPromises();
        await selectRow(0);
        await selectRow(1);
        await selectRow(2);

        await findImportAllSelectedDropdown().find('button').trigger('click');
        await nextTick();

        const allRows = wrapper.findAll('tbody tr');

        expect(allRows.at(0).text()).toContain('Select a parent group.');
        expect(allRows.at(1).text()).toContain('Select a parent group.');

        expect(allRows.at(2).text()).not.toContain('Select a parent group.');
      });
    });
  });

  describe('when result list is empty', () => {
    it('does not render status string', async () => {
      createComponent({
        bulkImportSourceGroups: jest.fn().mockResolvedValue({
          nodes: [],
          pageInfo: FAKE_PAGE_INFO,
          versionValidation: FAKE_VERSION_VALIDATION,
        }),
      });
      await waitForPromises();

      expect(wrapper.text()).not.toContain('Showing 1-0');
    });
  });

  describe('when import button is clicked', () => {
    beforeEach(async () => {
      createComponent({
        bulkImportSourceGroups: () => ({
          nodes: [FAKE_GROUP],
          pageInfo: FAKE_PAGE_INFO,
          versionValidation: FAKE_VERSION_VALIDATION,
        }),
      });

      jest.spyOn(apolloProvider.defaultClient, 'mutate');

      await waitForPromises();

      await findRowImportDropdownAtIndex(0).trigger('click');
    });

    it('invokes importGroups mutation', () => {
      expect(apolloProvider.defaultClient.mutate).toHaveBeenCalledWith({
        mutation: importGroupsMutation,
        variables: {
          importRequests: [
            {
              migrateMemberships: true,
              migrateProjects: true,
              newName: FAKE_GROUP.lastImportTarget.newName,
              sourceGroupId: FAKE_GROUP.id,
              targetNamespace: AVAILABLE_NAMESPACES[0].fullPath,
            },
          ],
        },
      });
    });

    it('disables the import target input', () => {
      const firstRow = wrapper.find('tbody tr');
      expect(findTargetNamespaceInput(firstRow).attributes('disabled')).toBe('disabled');
    });
  });

  describe('when importGroup query is using stale data from LocalStorageCache', () => {
    it('displays error', async () => {
      const mockMutationWithProgressInvalid = jest.fn().mockResolvedValue({
        __typename: 'ClientBulkImportSourceGroup',
        id: 1,
        lastImportTarget: { id: 1, targetNamespace: 'root', newName: 'group1' },
        progress: {
          __typename: 'ClientBulkImportProgress',
          id: null,
          status: 'failed',
          message: '',
        },
      });

      createComponent({
        bulkImportSourceGroups: () => ({
          nodes: [FAKE_GROUP],
          pageInfo: FAKE_PAGE_INFO,
          versionValidation: FAKE_VERSION_VALIDATION,
        }),
        importGroups: mockMutationWithProgressInvalid,
      });

      await waitForPromises();
      await findRowImportDropdownAtIndex(0).trigger('click');
      await waitForPromises();

      expect(mockMutationWithProgressInvalid).toHaveBeenCalled();
      expect(createAlert).toHaveBeenCalledWith({
        message: 'Importing the group failed.',
        captureError: true,
        error: expect.any(Error),
      });
    });
  });

  it('displays error if importing group fails', async () => {
    createComponent({
      bulkImportSourceGroups: () => ({
        nodes: [FAKE_GROUP],
        pageInfo: FAKE_PAGE_INFO,
        versionValidation: FAKE_VERSION_VALIDATION,
      }),
      importGroups: () => {
        throw new Error();
      },
    });

    await waitForPromises();
    await findRowImportDropdownAtIndex(0).trigger('click');
    await waitForPromises();

    expect(createAlert).toHaveBeenCalledWith({
      message: 'Importing the group failed.',
      captureError: true,
      error: expect.any(Error),
    });
  });

  it('displays inline error if importing group reports rate limit', async () => {
    createComponent({
      bulkImportSourceGroups: () => ({
        nodes: [FAKE_GROUP],
        pageInfo: FAKE_PAGE_INFO,
        versionValidation: FAKE_VERSION_VALIDATION,
      }),
      importGroups: () => {
        const error = new Error();
        error.response = { status: HTTP_STATUS_TOO_MANY_REQUESTS };
        throw error;
      },
    });

    await waitForPromises();
    await findRowImportDropdownAtIndex(0).trigger('click');
    await waitForPromises();

    expect(createAlert).not.toHaveBeenCalled();
    expect(wrapper.find('tbody tr').text()).toContain(
      'More than six imports were attempted in one minute. Try again after a minute.',
    );
  });

  it('displays inline error if backend returns validation error', async () => {
    const mockValidationError =
      'Import failed. Destination URL must not start or end with a special character and must not contain consecutive special characters.';
    const mockMutationWithProgressError = jest.fn().mockResolvedValue({
      __typename: 'ClientBulkImportSourceGroup',
      id: 1,
      lastImportTarget: { id: 1, targetNamespace: 'root', newName: 'group1' },
      progress: {
        __typename: 'ClientBulkImportProgress',
        id: null,
        status: 'failed',
        hasFailures: true,
        message: mockValidationError,
      },
    });

    createComponent({
      bulkImportSourceGroups: () => ({
        nodes: [FAKE_GROUP],
        pageInfo: FAKE_PAGE_INFO,
        versionValidation: FAKE_VERSION_VALIDATION,
      }),
      importGroups: mockMutationWithProgressError,
    });

    await waitForPromises();
    await findRowImportDropdownAtIndex(0).trigger('click');
    await waitForPromises();

    expect(mockMutationWithProgressError).toHaveBeenCalled();
    expect(createAlert).not.toHaveBeenCalled();

    const firstRow = wrapper.find('tbody tr');
    expect(findTargetNamespaceInput(firstRow).attributes('disabled')).toBeUndefined();
    expect(firstRow.text()).toContain(mockValidationError);
  });

  describe('pagination', () => {
    const bulkImportSourceGroupsQueryMock = jest.fn().mockResolvedValue({
      nodes: [FAKE_GROUP],
      pageInfo: FAKE_PAGE_INFO,
      versionValidation: FAKE_VERSION_VALIDATION,
    });

    beforeEach(() => {
      createComponent({
        bulkImportSourceGroups: bulkImportSourceGroupsQueryMock,
      });
      return waitForPromises();
    });

    it('correctly passes pagination info from query', () => {
      expect(wrapper.findComponent(PaginationLinks).props().pageInfo).toStrictEqual(FAKE_PAGE_INFO);
    });

    it('renders pagination dropdown', () => {
      expect(findPaginationDropdown().exists()).toBe(true);
    });

    describe('when a page size is selected in the dropdown', () => {
      it('updates page size', async () => {
        const otherOption = findPaginationDropdown().findAll('.gl-new-dropdown-item-content').at(1);
        expect(otherOption.text()).toMatchInterpolatedText('50 items per page');

        bulkImportSourceGroupsQueryMock.mockResolvedValue({
          nodes: [FAKE_GROUP],
          pageInfo: { ...FAKE_PAGE_INFO, perPage: 50 },
          versionValidation: FAKE_VERSION_VALIDATION,
        });
        await otherOption.trigger('click');

        await waitForPromises();

        expect(findPaginationDropdownText()).toMatchInterpolatedText('50 items per page');
      });
    });

    describe('when page change is requested', () => {
      it('updates page', async () => {
        const REQUESTED_PAGE = 2;
        wrapper.findComponent(PaginationLinks).props().change(REQUESTED_PAGE);

        await waitForPromises();
        expect(bulkImportSourceGroupsQueryMock).toHaveBeenCalledWith(
          expect.anything(),
          expect.objectContaining({ page: REQUESTED_PAGE }),
          expect.anything(),
          expect.anything(),
        );
      });
    });

    describe('when page size is changed', () => {
      it('resets page to 1', async () => {
        wrapper.findComponent(PaginationBar).vm.$emit('set-page', 2);
        await waitForPromises();

        expect(bulkImportSourceGroupsQueryMock).toHaveBeenCalledWith(
          expect.anything(),
          expect.objectContaining({ page: 2, perPage: 20 }),
          expect.anything(),
          expect.anything(),
        );

        wrapper.findComponent(PaginationBar).vm.$emit('set-page-size', 200);
        await waitForPromises();

        expect(bulkImportSourceGroupsQueryMock).toHaveBeenCalledWith(
          expect.anything(),
          expect.objectContaining({ page: 1, perPage: 200 }),
          expect.anything(),
          expect.anything(),
        );
      });
    });
  });

  describe('filters', () => {
    const bulkImportSourceGroupsQueryMock = jest.fn().mockResolvedValue({
      nodes: [FAKE_GROUP],
      pageInfo: FAKE_PAGE_INFO,
      versionValidation: FAKE_VERSION_VALIDATION,
    });

    beforeEach(() => {
      createComponent({
        bulkImportSourceGroups: bulkImportSourceGroupsQueryMock,
      });
      return waitForPromises();
    });

    const setFilter = (value) => {
      const input = wrapper.find('input[placeholder="Filter by source group"]');
      input.setValue(value);
      return input.trigger('keydown.enter');
    };

    describe('when search box is submitted', () => {
      it('properly passes filter to graphql query', async () => {
        createComponent({
          bulkImportSourceGroups: bulkImportSourceGroupsQueryMock,
        });
        await waitForPromises();

        const FILTER_VALUE = 'foo';
        await setFilter(FILTER_VALUE);
        await waitForPromises();

        expect(bulkImportSourceGroupsQueryMock).toHaveBeenCalledWith(
          expect.anything(),
          expect.objectContaining({ filter: FILTER_VALUE }),
          expect.anything(),
          expect.anything(),
        );
      });
    });

    describe('when search box is cleared', () => {
      it('properly resets filter in graphql query', async () => {
        const FILTER_VALUE = 'foo';
        await setFilter(FILTER_VALUE);
        await waitForPromises();

        bulkImportSourceGroupsQueryMock.mockClear();
        await apolloProvider.defaultClient.resetStore();

        await setFilter('');

        await waitForPromises();

        expect(bulkImportSourceGroupsQueryMock).toHaveBeenCalledWith(
          expect.anything(),
          expect.objectContaining({ filter: '' }),
          expect.anything(),
          expect.anything(),
        );
      });
    });
  });

  describe('bulk operations', () => {
    it('import all button correctly selects/deselects all groups', async () => {
      createComponent({
        bulkImportSourceGroups: () => ({
          nodes: FAKE_GROUPS,
          pageInfo: FAKE_PAGE_INFO,
          versionValidation: FAKE_VERSION_VALIDATION,
        }),
      });
      await waitForPromises();
      expect(findSelectionCount().text()).toMatchInterpolatedText('0 selected');
      await triggerSelectAllCheckbox();
      await waitForPromises();
      expect(findSelectionCount().text()).toMatchInterpolatedText('2 selected');
      await triggerSelectAllCheckbox(false);
      await waitForPromises();
      expect(findSelectionCount().text()).toMatchInterpolatedText('0 selected');
    });

    describe('when no groups selected', () => {
      it('import selected button is disabled', async () => {
        createComponent({
          bulkImportSourceGroups: () => ({
            nodes: FAKE_GROUPS,
            pageInfo: FAKE_PAGE_INFO,
            versionValidation: FAKE_VERSION_VALIDATION,
          }),
        });
        await waitForPromises();

        expect(findImportAllSelectedDropdown().props().disabled).toBe(true);
      });
    });

    describe('when groups were selected for import', () => {
      it('import selected button is enabled', async () => {
        createComponent({
          bulkImportSourceGroups: () => ({
            nodes: FAKE_GROUPS,
            pageInfo: FAKE_PAGE_INFO,
            versionValidation: FAKE_VERSION_VALIDATION,
          }),
        });
        await waitForPromises();

        await selectRow(0);
        await waitForPromises();

        expect(findImportAllSelectedDropdown().props().disabled).toBe(false);
      });
    });

    describe('when target with isProjectCreationAllowed = true is selected', () => {
      it('does not render import projects warning', async () => {
        createComponent({
          bulkImportSourceGroups: () => ({
            nodes: FAKE_GROUPS,
            pageInfo: FAKE_PAGE_INFO,
            versionValidation: FAKE_VERSION_VALIDATION,
          }),
        });
        await waitForPromises();

        await selectRow(0);
        await nextTick();

        expect(findImportProjectsWarning().exists()).toBe(false);
      });
    });

    describe('when target with isProjectCreationAllowed = false is selected', () => {
      it('renders import projects warning', async () => {
        createComponent({
          bulkImportSourceGroups: () => ({
            nodes: [
              {
                ...generateFakeEntry({ id: 1, status: STATUSES.NONE }),
                lastImportTarget: {
                  id: 1,
                  targetNamespace: AVAILABLE_NAMESPACES[2].fullPath,
                  newName: 'does-not-matter',
                },
              },
            ],
            pageInfo: FAKE_PAGE_INFO,
            versionValidation: FAKE_VERSION_VALIDATION,
          }),
        });
        await waitForPromises();

        await selectRow(0);
        await nextTick();

        expect(findImportProjectsWarning().props('name')).toBe('warning');
        expect(findImportProjectsWarning().attributes('title')).toBe(
          'Some groups are imported without projects.',
        );
      });
    });

    it('does not allow selecting already started groups', async () => {
      const NEW_GROUPS = [generateFakeEntry({ id: 1, status: STATUSES.STARTED })];

      createComponent({
        bulkImportSourceGroups: () => ({
          nodes: NEW_GROUPS,
          pageInfo: FAKE_PAGE_INFO,
          versionValidation: FAKE_VERSION_VALIDATION,
        }),
      });
      await waitForPromises();

      await selectRow(0);
      await nextTick();

      expect(findImportAllSelectedDropdown().props().disabled).toBe(true);
    });

    it('does not allow selecting groups with validation errors', async () => {
      const NEW_GROUPS = [
        generateFakeEntry({
          id: 2,
          status: STATUSES.NONE,
        }),
      ];

      createComponent({
        bulkImportSourceGroups: () => ({
          nodes: NEW_GROUPS,
          pageInfo: FAKE_PAGE_INFO,
          versionValidation: FAKE_VERSION_VALIDATION,
        }),
      });
      await waitForPromises();

      await wrapper.find('tbody input[aria-label="New name"]').setValue('');
      jest.runOnlyPendingTimers();
      await selectRow(0);
      await nextTick();

      expect(findImportAllSelectedDropdown().props().disabled).toBe(true);
    });

    describe('when import selected dropdown is clicked', () => {
      it('invokes importGroups mutation', async () => {
        const NEW_GROUPS = [
          generateFakeEntry({ id: 1, status: STATUSES.NONE }),
          generateFakeEntry({ id: 2, status: STATUSES.NONE }),
          generateFakeEntry({ id: 3, status: STATUSES.FINISHED }),
        ];

        createComponent({
          bulkImportSourceGroups: () => ({
            nodes: NEW_GROUPS,
            pageInfo: FAKE_PAGE_INFO,
            versionValidation: FAKE_VERSION_VALIDATION,
          }),
        });
        jest.spyOn(apolloProvider.defaultClient, 'mutate');
        await waitForPromises();

        await selectRow(0);
        await selectRow(1);
        await nextTick();

        await findImportAllSelectedDropdown().find('button').trigger('click');

        expect(apolloProvider.defaultClient.mutate).toHaveBeenCalledWith({
          mutation: importGroupsMutation,
          variables: {
            importRequests: [
              expect.objectContaining({
                targetNamespace: AVAILABLE_NAMESPACES[0].fullPath,
                newName: NEW_GROUPS[0].lastImportTarget.newName,
                sourceGroupId: NEW_GROUPS[0].id,
                migrateProjects: true,
                migrateMemberships: true,
              }),
              expect.objectContaining({
                targetNamespace: AVAILABLE_NAMESPACES[0].fullPath,
                newName: NEW_GROUPS[1].lastImportTarget.newName,
                sourceGroupId: NEW_GROUPS[1].id,
                migrateProjects: true,
                migrateMemberships: true,
              }),
            ],
          },
        });
      });
    });
  });

  it('renders pagination bar with storage key', async () => {
    createComponent({
      bulkImportSourceGroups: () => ({
        nodes: [generateFakeEntry({ id: 5, status: STATUSES.FINISHED })],
        pageInfo: FAKE_PAGE_INFO,
        versionValidation: FAKE_VERSION_VALIDATION,
      }),
    });
    await waitForPromises();

    expect(wrapper.getComponent(PaginationBar).props('storageKey')).toBe(
      ImportTable.LOCAL_STORAGE_KEY,
    );
  });

  describe('re-import', () => {
    beforeEach(async () => {
      createComponent({
        bulkImportSourceGroups: () => ({
          nodes: [generateFakeEntry({ id: 5, status: STATUSES.FINISHED })],
          pageInfo: FAKE_PAGE_INFO,
          versionValidation: FAKE_VERSION_VALIDATION,
        }),
      });

      await waitForPromises();
    });

    it('renders finished row as disabled by default', () => {
      expect(findRowCheckbox(0).attributes('disabled')).toBeDefined();
    });

    it('enables row after clicking re-import', async () => {
      const reimportButton = wrapper
        .findAll('tbody td button')
        .wrappers.find((w) => w.text().includes('Re-import'));

      await reimportButton.trigger('click');

      expect(findRowCheckbox(0).attributes('disabled')).toBeUndefined();
    });
  });

  describe('unavailable features warning', () => {
    describe('when there are unavailable features', () => {
      it('renders alert', async () => {
        createComponent({
          bulkImportSourceGroups: () => ({
            nodes: FAKE_GROUPS,
            pageInfo: FAKE_PAGE_INFO,
            versionValidation: FAKE_VERSION_VALIDATION,
          }),
        });
        await waitForPromises();

        expect(findUnavailableFeaturesWarning().exists()).toBe(true);
        expect(findUnavailableFeaturesWarning().text()).toContain('projects (require v14.8.0)');
      });
    });

    describe('when there are no unavailable features', () => {
      it('does not render alert', async () => {
        createComponent({
          bulkImportSourceGroups: () => ({
            nodes: FAKE_GROUPS,
            pageInfo: FAKE_PAGE_INFO,
            versionValidation: {
              features: {
                projectMigration: { available: true, minVersion: '14.8.0' },
                sourceInstanceVersion: '14.6.0',
              },
            },
          }),
        });
        await waitForPromises();

        expect(findUnavailableFeaturesWarning().exists()).toBe(false);
      });
    });
  });

  describe('importing projects', () => {
    const NEW_GROUPS = [
      generateFakeEntry({ id: 1, status: STATUSES.NONE }),
      generateFakeEntry({ id: 2, status: STATUSES.NONE }),
      generateFakeEntry({ id: 3, status: STATUSES.FINISHED }),
    ];

    beforeEach(() => {
      createComponent({
        bulkImportSourceGroups: () => ({
          nodes: NEW_GROUPS,
          pageInfo: FAKE_PAGE_INFO,
          versionValidation: FAKE_VERSION_VALIDATION,
        }),
      });
      jest.spyOn(apolloProvider.defaultClient, 'mutate');
      return waitForPromises();
    });

    it('renders import all dropdown', () => {
      expect(findImportAllSelectedDropdown().exists()).toBe(true);
    });

    describe('when dropdown is clicked', () => {
      it('includes migrateProjects: true', async () => {
        await selectRow(0);
        await selectRow(1);
        await nextTick();
        await findImportAllSelectedDropdown().find('button').trigger('click');
        expect(apolloProvider.defaultClient.mutate).toHaveBeenCalledWith({
          mutation: importGroupsMutation,
          variables: {
            importRequests: [
              expect.objectContaining({
                targetNamespace: AVAILABLE_NAMESPACES[0].fullPath,
                newName: NEW_GROUPS[0].lastImportTarget.newName,
                sourceGroupId: NEW_GROUPS[0].id,
                migrateProjects: true,
                migrateMemberships: true,
              }),
              expect.objectContaining({
                targetNamespace: AVAILABLE_NAMESPACES[0].fullPath,
                newName: NEW_GROUPS[1].lastImportTarget.newName,
                sourceGroupId: NEW_GROUPS[1].id,
                migrateProjects: true,
                migrateMemberships: true,
              }),
            ],
          },
        });
      });
    });

    describe('when dropdown item is clicked', () => {
      it('includes migrateProjects: false', async () => {
        await selectRow(0);
        await selectRow(1);
        await nextTick();
        await findImportAllSelectedDropdown().find('.gl-dropdown-item button').trigger('click');
        expect(apolloProvider.defaultClient.mutate).toHaveBeenCalledWith({
          mutation: importGroupsMutation,
          variables: {
            importRequests: [
              expect.objectContaining({
                targetNamespace: AVAILABLE_NAMESPACES[0].fullPath,
                newName: NEW_GROUPS[0].lastImportTarget.newName,
                sourceGroupId: NEW_GROUPS[0].id,
                migrateProjects: false,
                migrateMemberships: true,
              }),
              expect.objectContaining({
                targetNamespace: AVAILABLE_NAMESPACES[0].fullPath,
                newName: NEW_GROUPS[1].lastImportTarget.newName,
                sourceGroupId: NEW_GROUPS[1].id,
                migrateProjects: false,
                migrateMemberships: true,
              }),
            ],
          },
        });
      });
    });
  });

  describe('migrateMemberships', () => {
    const findImportUserMembershipsCheckbox = () =>
      wrapper.find('[data-testid="toggle-import-user-memberships"]');

    it('checkbox is rendered as checked by default', async () => {
      await createComponent({
        bulkImportSourceGroups: () => ({
          nodes: FAKE_GROUPS,
          pageInfo: FAKE_PAGE_INFO,
          versionValidation: FAKE_VERSION_VALIDATION,
        }),
      });

      await waitForPromises();
      expect(findImportUserMembershipsCheckbox().element.checked).toBe(true);
    });

    describe('when checkbox is unchecked', () => {
      it('is included as false in the importGroupsMutation', async () => {
        await createComponent({
          bulkImportSourceGroups: () => ({
            nodes: FAKE_GROUPS,
            pageInfo: FAKE_PAGE_INFO,
            versionValidation: FAKE_VERSION_VALIDATION,
          }),
        });
        const mutateSpy = jest.spyOn(apolloProvider.defaultClient, 'mutate');

        await waitForPromises();
        await findImportUserMembershipsCheckbox().setChecked(false);
        await nextTick();

        await findRowImportDropdownAtIndex(0).trigger('click');
        await waitForPromises();

        expect(mutateSpy).toHaveBeenCalledWith({
          mutation: importGroupsMutation,
          variables: {
            importRequests: [
              {
                migrateMemberships: false,
                migrateProjects: true,
                newName: FAKE_GROUP.lastImportTarget.newName,
                sourceGroupId: FAKE_GROUP.id,
                targetNamespace: AVAILABLE_NAMESPACES[0].fullPath,
              },
            ],
          },
        });
      });
    });
  });

  describe('something went wrong', () => {
    it('displays error if fetching groups fails', async () => {
      createComponent({
        bulkImportSourceGroups: () => {
          throw new Error();
        },
      });

      await waitForPromises();

      expect(findSomethingWentWrongEmptyState().exists()).toBe(true);
    });

    it('does not display error if fetching groups succesed', async () => {
      createComponent({
        bulkImportSourceGroups: () => ({
          nodes: [FAKE_GROUP],
          pageInfo: FAKE_PAGE_INFO,
          versionValidation: FAKE_VERSION_VALIDATION,
        }),
      });

      await waitForPromises();

      expect(findSomethingWentWrongEmptyState().exists()).toBe(false);
    });
  });
});

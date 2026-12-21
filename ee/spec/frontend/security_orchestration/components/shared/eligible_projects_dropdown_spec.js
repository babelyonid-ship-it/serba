import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import getSppEligibleProjects from 'ee/security_orchestration/graphql/queries/get_spp_eligible_projects.query.graphql';
import BaseItemsDropdown from 'ee/security_orchestration/components/shared/base_items_dropdown.vue';
import EligibleProjectsDropdown from 'ee/security_orchestration/components/shared/eligible_projects_dropdown.vue';
import ProjectsCountMessage from 'ee/security_orchestration/components/shared/projects_count_message.vue';
import { generateMockProjects } from 'ee_jest/security_orchestration/mocks/mock_data';

describe('EligibleProjectsDropdown', () => {
  let wrapper;
  let eligibleHandler;

  const SPP_FULL_PATH = 'security/policy-project';
  const mockAssignedPolicyProject = { fullPath: SPP_FULL_PATH };

  const defaultPageInfo = {
    __typename: 'PageInfo',
    hasNextPage: false,
    hasPreviousPage: false,
    startCursor: null,
    endCursor: null,
  };

  const mockProjects = generateMockProjects([10, 11, 20, 21]);
  const mapIds = (nodes) => nodes.map(({ id }) => id);
  const allMockProjectIds = mapIds(mockProjects);

  const mapItems = (items) =>
    items.map(({ id, name, fullPath }) => ({ value: id, text: name, fullPath }));

  const mockEligibleProjectsHandler = ({
    projects = mockProjects,
    hasNextPage = false,
    endCursor = null,
  } = {}) => {
    return jest.fn().mockResolvedValue({
      data: {
        project: {
          id: 'gid://gitlab/Project/1',
          securityPolicyEligibleProjects: {
            nodes: projects,
            pageInfo: { ...defaultPageInfo, hasNextPage, endCursor },
          },
        },
      },
    });
  };

  const createMockApolloProvider = (handler) => {
    Vue.use(VueApollo);
    eligibleHandler = handler;
    return createMockApollo([[getSppEligibleProjects, eligibleHandler]]);
  };

  const createComponent = ({
    propsData = {},
    handler = mockEligibleProjectsHandler(),
    provide = {},
  } = {}) => {
    wrapper = shallowMountExtended(EligibleProjectsDropdown, {
      apolloProvider: createMockApolloProvider(handler),
      propsData: {
        ...propsData,
      },
      provide: {
        assignedPolicyProject: mockAssignedPolicyProject,
        ...provide,
      },
    });
  };

  const findDropdown = () => wrapper.findComponent(BaseItemsDropdown);
  const findFooter = () => wrapper.findComponent(ProjectsCountMessage);

  describe('loading state', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders loading state', () => {
      expect(findDropdown().props('loading')).toBe(true);
    });

    it('loads eligible projects', async () => {
      await waitForPromises();

      expect(findDropdown().props('loading')).toBe(false);
      expect(findDropdown().props('items')).toEqual(mapItems(mockProjects));
    });
  });

  describe('query variables', () => {
    it('passes SPP fullPath and empty search to the query on initial load', async () => {
      createComponent();
      await waitForPromises();

      expect(eligibleHandler).toHaveBeenCalledWith(
        expect.objectContaining({ fullPath: SPP_FULL_PATH, search: '' }),
      );
    });
  });

  describe('selection', () => {
    describe.each`
      event           | description
      ${'select'}     | ${'select event'}
      ${'select-all'} | ${'select-all event'}
      ${'reset'}      | ${'reset event'}
    `('when dropdown emits $description', ({ event }) => {
      beforeEach(async () => {
        createComponent();
        await waitForPromises();

        const payload = event === 'reset' ? undefined : allMockProjectIds;
        findDropdown().vm.$emit(event, payload);
      });

      it('emits select', () => {
        expect(wrapper.emitted('select')).toHaveLength(1);
        if (event === 'reset') {
          expect(wrapper.emitted('select')[0][0]).toEqual([]);
        } else {
          expect(wrapper.emitted('select')[0][0]).toHaveLength(mockProjects.length);
        }
      });
    });

    it('renders selected items', async () => {
      createComponent({
        propsData: {
          selected: allMockProjectIds,
        },
      });

      await waitForPromises();

      expect(findDropdown().props('selected')).toEqual(allMockProjectIds);
    });
  });

  describe('project count', () => {
    describe('when withProjectCount is true', () => {
      beforeEach(async () => {
        createComponent({
          propsData: { withProjectCount: true },
        });

        await waitForPromises();
      });

      it('shows footer', () => {
        expect(findFooter().exists()).toBe(true);
      });
    });

    it('shows total count of loaded projects', async () => {
      createComponent({
        propsData: { withProjectCount: true },
      });

      await waitForPromises();

      expect(findFooter().props('totalCount')).toBe(mockProjects.length);
    });

    describe('when no more pages remain', () => {
      beforeEach(async () => {
        createComponent({
          propsData: { withProjectCount: true },
          handler: mockEligibleProjectsHandler({ hasNextPage: false }),
        });
        await waitForPromises();
      });

      it('hides info icon', () => {
        expect(findFooter().props('showInfoIcon')).toBe(false);
      });
    });

    describe('when there are more pages to load', () => {
      beforeEach(async () => {
        createComponent({
          propsData: { withProjectCount: true },
          handler: mockEligibleProjectsHandler({ hasNextPage: true }),
        });
        await waitForPromises();
      });

      it('shows info icon', () => {
        expect(findFooter().props('showInfoIcon')).toBe(true);
      });
    });

    it('hides footer entirely while search is active', async () => {
      createComponent({
        propsData: { withProjectCount: true },
      });
      await waitForPromises();

      expect(findFooter().exists()).toBe(true);

      findDropdown().vm.$emit('search', 'foo');
      await waitForPromises();

      expect(findFooter().exists()).toBe(false);
    });
  });

  describe('error handling', () => {
    describe('when query fails', () => {
      beforeEach(async () => {
        const errorHandler = jest.fn().mockRejectedValue(new Error('Query failed'));
        createComponent({ handler: errorHandler });

        await waitForPromises();
      });

      it('emits error', () => {
        expect(wrapper.emitted('projects-query-error')).toHaveLength(1);
      });
    });
  });

  describe('pagination', () => {
    describe('when bottom reached', () => {
      beforeEach(async () => {
        createComponent({
          handler: mockEligibleProjectsHandler({ hasNextPage: true, endCursor: 'cursor1' }),
        });
        await waitForPromises();
      });

      it('fetches more items', async () => {
        expect(findDropdown().props('infiniteScroll')).toBe(true);

        findDropdown().vm.$emit('bottom-reached');
        await waitForPromises();

        expect(eligibleHandler).toHaveBeenCalledTimes(2);
        expect(eligibleHandler).toHaveBeenLastCalledWith(
          expect.objectContaining({ after: 'cursor1' }),
        );
      });
    });

    describe('when all items are loaded', () => {
      beforeEach(async () => {
        createComponent({
          handler: mockEligibleProjectsHandler({ hasNextPage: false }),
        });
        await waitForPromises();
      });

      it('does not enable infinite scroll', () => {
        expect(findDropdown().props('infiniteScroll')).toBe(false);
      });
    });

    describe('when fetchMore rejects', () => {
      beforeEach(async () => {
        const handler = jest
          .fn()
          .mockResolvedValueOnce({
            data: {
              project: {
                id: 'gid://gitlab/Project/1',
                securityPolicyEligibleProjects: {
                  nodes: mockProjects,
                  pageInfo: { ...defaultPageInfo, hasNextPage: true, endCursor: 'cursor1' },
                },
              },
            },
          })
          .mockRejectedValueOnce(new Error('fetchMore failed'));

        createComponent({ handler });
        await waitForPromises();

        findDropdown().vm.$emit('bottom-reached');
        await waitForPromises();
      });

      it('emits projects-query-error', () => {
        expect(wrapper.emitted('projects-query-error')).toHaveLength(1);
      });
    });
  });

  describe('search', () => {
    describe('when user searches', () => {
      beforeEach(async () => {
        createComponent();
        await waitForPromises();

        findDropdown().vm.$emit('search', 'project-25');
        await waitForPromises();
      });

      it('re-runs the query with the search term', () => {
        expect(eligibleHandler).toHaveBeenLastCalledWith(
          expect.objectContaining({ fullPath: SPP_FULL_PATH, search: 'project-25' }),
        );
      });
    });
  });

  describe('hydrating already-selected projects', () => {
    const buildEligibleResponse = (projects) => ({
      data: {
        project: {
          id: 'gid://gitlab/Project/1',
          securityPolicyEligibleProjects: {
            nodes: projects,
            pageInfo: defaultPageInfo,
          },
        },
      },
    });

    const createSwitchingHandler = (byIdsProjects) =>
      jest
        .fn()
        .mockImplementation((variables) =>
          Promise.resolve(buildEligibleResponse(variables.ids ? byIdsProjects : mockProjects)),
        );

    describe('when selected ids are not in the current page', () => {
      let offPageIds;
      let byIdsCalls;

      beforeEach(async () => {
        const offPageProjects = generateMockProjects([99]);
        offPageIds = mapIds(offPageProjects);
        const handler = createSwitchingHandler(offPageProjects);

        createComponent({
          propsData: { selected: offPageIds },
          handler,
        });
        await waitForPromises();

        byIdsCalls = handler.mock.calls.filter(([vars]) => vars.ids !== undefined);
      });

      it('re-queries by ids', () => {
        expect(byIdsCalls).toHaveLength(1);
        expect(byIdsCalls[0][0]).toMatchObject({
          fullPath: SPP_FULL_PATH,
          ids: offPageIds,
        });
      });
    });

    it('splits more than 100 selected ids across requests', async () => {
      const offPageProjects = generateMockProjects(Array.from({ length: 150 }, (_, i) => i + 500));
      const offPageIds = mapIds(offPageProjects);
      const handler = createSwitchingHandler(offPageProjects);

      createComponent({
        propsData: { selected: offPageIds },
        handler,
      });
      await waitForPromises();

      const byIdsCalls = handler.mock.calls.filter(([vars]) => vars.ids !== undefined);
      expect(byIdsCalls.map(([{ ids }]) => ids)).toEqual([
        offPageIds.slice(0, 100),
        offPageIds.slice(100),
      ]);
    });

    describe('when all selected ids are already loaded', () => {
      let byIdsCalls;

      beforeEach(async () => {
        const handler = createSwitchingHandler([]);

        createComponent({
          propsData: { selected: allMockProjectIds },
          handler,
        });
        await waitForPromises();

        byIdsCalls = handler.mock.calls.filter(([vars]) => vars.ids !== undefined);
      });

      it('does not re-query by ids', () => {
        expect(byIdsCalls).toHaveLength(0);
      });
    });

    describe('when the by-ids lookup fails', () => {
      beforeEach(async () => {
        const handler = jest.fn().mockImplementation((variables) => {
          if (variables.ids) return Promise.reject(new Error('lookup failed'));
          return Promise.resolve(buildEligibleResponse(mockProjects));
        });

        createComponent({
          propsData: { selected: ['gid://gitlab/Project/9999'] },
          handler,
        });
        await waitForPromises();
      });

      it('emits projects-query-error', () => {
        expect(wrapper.emitted('projects-query-error')).toHaveLength(1);
      });
    });

    it('drops ids the by-ids response does not return (no longer eligible)', async () => {
      const stillEligibleProjects = generateMockProjects([99]);
      const stillEligibleId = mapIds(stillEligibleProjects)[0];
      const noLongerEligibleId = 'gid://gitlab/Project/100';
      const selected = [stillEligibleId, noLongerEligibleId];
      const handler = createSwitchingHandler(stillEligibleProjects);

      createComponent({
        propsData: { selected },
        handler,
      });
      await waitForPromises();

      expect(findDropdown().props('selected')).toEqual([stillEligibleId]);
      expect(findDropdown().props('selected')).not.toContain(noLongerEligibleId);
    });

    describe('when another batch fails', () => {
      let firstBatch;

      beforeEach(async () => {
        const offPageProjects = generateMockProjects(
          Array.from({ length: 150 }, (_, i) => i + 500),
        );
        const offPageIds = mapIds(offPageProjects);
        firstBatch = offPageProjects.slice(0, 100);
        const handler = jest.fn().mockImplementation((variables) => {
          if (!variables.ids) return Promise.resolve(buildEligibleResponse(mockProjects));
          if (variables.ids.length === firstBatch.length) {
            return Promise.resolve(buildEligibleResponse(firstBatch));
          }
          return Promise.reject(new Error('lookup failed'));
        });

        createComponent({ propsData: { selected: offPageIds }, handler });
        await waitForPromises();
      });

      it('keeps the projects a successful batch returned', () => {
        expect(wrapper.emitted('projects-query-error')).toHaveLength(1);
        expect(findDropdown().props('selected')).toEqual(mapIds(firstBatch));
      });
    });
  });

  describe('selections that can not be loaded', () => {
    const unknownIds = ['gid://gitlab/Project/998', 'gid://gitlab/Project/999'];

    beforeEach(() => {
      createComponent({
        propsData: { selected: [...allMockProjectIds, ...unknownIds] },
      });
    });

    describe('when the selection changes', () => {
      beforeEach(async () => {
        await waitForPromises();

        findDropdown().vm.$emit('select', [allMockProjectIds[0]]);
      });

      it('keeps them in the payload', () => {
        expect(wrapper.emitted('select')[0][0]).toEqual([
          expect.objectContaining({ id: allMockProjectIds[0] }),
          { id: unknownIds[0] },
          { id: unknownIds[1] },
        ]);
      });
    });

    describe('when the selection is cleared', () => {
      beforeEach(async () => {
        await waitForPromises();

        findDropdown().vm.$emit('reset');
      });

      it('drops them', () => {
        expect(wrapper.emitted('select')[0][0]).toEqual([]);
      });
    });
  });

  describe('when assignedPolicyProject is not provided', () => {
    it('skips the query', async () => {
      createComponent({
        provide: { assignedPolicyProject: null },
      });
      await waitForPromises();

      expect(eligibleHandler).not.toHaveBeenCalled();
    });
  });
});

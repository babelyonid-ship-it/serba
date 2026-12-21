import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import PageHeading from '~/vue_shared/components/page_heading.vue';

import AgentFlowList from 'ee/ai/duo_agents_platform/components/common/agent_flow_list.vue';
import AgentFlowFilteredSearch from 'ee/ai/duo_agents_platform/components/common/agent_flow_filtered_search.vue';
import SessionsScopeTagline from 'ee/ai/duo_agents_platform/components/common/sessions_scope_tagline.vue';
import AgentsPlatformIndex from 'ee/ai/duo_agents_platform/pages/index/duo_agents_platform_index.vue';
import NoCreditsBanner from 'ee/ai/duo_agents_platform/components/common/no_credits_banner.vue';
import UsageBillingForbiddenBanner from 'ee/ai/duo_agents_platform/components/common/usage_billing_forbidden_banner.vue';

import { mockAgentFlowsResponse } from 'ee_jest/ai/mocks';

describe('AgentsPlatformIndex', () => {
  let wrapper;

  const defaultProps = {
    initialSort: 'UPDATED_DESC',
    hasInitialWorkflows: true,
    isLoadingWorkflows: false,
    workflows: mockAgentFlowsResponse.data.project.duoWorkflowWorkflows.edges.map(
      (edge) => edge.node,
    ),
    workflowsPageInfo: { startCursor: 'asdf', endCursor: 'asdf' },
  };

  const createWrapper = ({ props = {}, provide = {} } = {}) => {
    wrapper = shallowMountExtended(AgentsPlatformIndex, {
      propsData: { ...defaultProps, ...props },
      provide: {
        creditsAvailable: true,
        ...provide,
      },
    });
  };

  const findWorkflowsList = () => wrapper.findComponent(AgentFlowList);
  const findLoadingIcon = () => wrapper.findByTestId('loading-container');
  const findPageHeading = () => wrapper.findComponent(PageHeading);
  const findFilteredSearch = () => wrapper.findComponent(AgentFlowFilteredSearch);
  const findNoCreditsBanner = () => wrapper.findComponent(NoCreditsBanner);
  const findUsageBillingForbiddenBanner = () => wrapper.findComponent(UsageBillingForbiddenBanner);
  const findScopedProjectTagline = () => wrapper.findComponent(SessionsScopeTagline);

  afterEach(() => {
    jest.clearAllMocks();
  });

  it('loads the page heading', () => {
    createWrapper();

    expect(findPageHeading().props('heading')).toBe('Sessions');
  });

  describe('scoped project tagline', () => {
    describe('when scoped to a project', () => {
      beforeEach(() => {
        createWrapper({ props: { scopedProjectPath: 'my-group/my-project' } });
      });

      it('tells the user the list is scoped to that project, with a link to it', () => {
        expect(findScopedProjectTagline().props()).toMatchObject({
          projectName: 'my-group / my-project',
          projectWebPath: '/my-group/my-project',
        });
      });
    });

    describe.each`
      description                        | props                                                                       | provide
      ${'not scoped to a project'}       | ${{}}                                                                       | ${{}}
      ${'there are no initial sessions'} | ${{ scopedProjectPath: 'my-group/my-project', hasInitialWorkflows: false }} | ${{}}
    `('when $description', ({ props, provide }) => {
      beforeEach(() => {
        createWrapper({ props, provide });
      });

      it('does not render the tagline', () => {
        expect(findScopedProjectTagline().exists()).toBe(false);
      });
    });
  });

  describe('search window notice in the project tagline', () => {
    const isSearchWindowNoticeShown = () =>
      findScopedProjectTagline().exists() &&
      findScopedProjectTagline().props('showSearchWindowNotice');
    const emitSearch = (search) =>
      findFilteredSearch().vm.$emit('search-variables-updated', {
        sort: 'UPDATED_DESC',
        filters: search ? { search } : {},
        updatedAfter: null,
      });
    const scopedProps = { scopedProjectPath: 'my-group/my-project' };

    describe('on a project page', () => {
      beforeEach(() => {
        createWrapper({ props: scopedProps });
      });

      it('hides the notice before searching', () => {
        expect(isSearchWindowNoticeShown()).toBe(false);
      });

      describe('when searching', () => {
        beforeEach(async () => {
          await emitSearch('soft devel');
        });

        it('adds the notice to the project tagline', () => {
          expect(isSearchWindowNoticeShown()).toBe(true);
        });

        describe('when the search term is cleared', () => {
          beforeEach(async () => {
            await emitSearch('');
          });

          it('hides the notice', () => {
            expect(isSearchWindowNoticeShown()).toBe(false);
          });
        });
      });
    });

    describe('when there is no project tagline', () => {
      beforeEach(async () => {
        createWrapper();
        await emitSearch('soft devel');
      });

      it('does not show the notice', () => {
        expect(isSearchWindowNoticeShown()).toBe(false);
      });
    });
  });

  describe('when loading the queries', () => {
    beforeEach(() => {
      createWrapper({ props: { isLoadingWorkflows: true } });
    });

    it('renders the loading icon', () => {
      expect(findLoadingIcon().exists()).toBe(true);
    });

    it('does not render the workflow list', () => {
      expect(findWorkflowsList().exists()).toBe(false);
    });
  });

  describe('when component is mounted', () => {
    beforeEach(() => {
      createWrapper();
    });

    it('renders the workflows list component', () => {
      expect(findWorkflowsList().exists()).toBe(true);
    });

    it('does not render the loading icon', () => {
      expect(findLoadingIcon().exists()).toBe(false);
    });

    it('passes correct props to AgentFlowList', () => {
      expect(findWorkflowsList().props()).toMatchObject({
        showProjectInfo: false,
        showEmptyState: false,
        showRetentionNotice: true,
        workflows: expect.any(Array),
        workflowsPageInfo: expect.any(Object),
      });
    });

    it('renders AgentFlowFilteredSearch with hasInitialWorkflows and initialSort bound', () => {
      expect(findFilteredSearch().props('hasInitialWorkflows')).toBe(true);
      expect(findFilteredSearch().props('initialSort')).toBe('UPDATED_DESC');
    });

    it('leaves the project filter off, since the page can be scoped to one project currently', () => {
      expect(findFilteredSearch().props('showProjectFilter')).toBe(false);
    });
  });

  describe('when showProjectFilter is true', () => {
    beforeEach(() => {
      createWrapper({ props: { showProjectFilter: true } });
    });

    it('passes it on to AgentFlowFilteredSearch', () => {
      expect(findFilteredSearch().props('showProjectFilter')).toBe(true);
    });
  });

  describe('when showMergeRequestFilter is true', () => {
    beforeEach(() => {
      createWrapper({ props: { showMergeRequestFilter: true } });
    });

    it('passes it on to AgentFlowFilteredSearch', () => {
      expect(findFilteredSearch().props('showMergeRequestFilter')).toBe(true);
    });
  });

  describe('when filterHint is set', () => {
    beforeEach(() => {
      createWrapper({
        props: {
          scopedProjectPath: 'my-group/my-project',
          filterHint: "Merge request !42 can't be found in this project.",
        },
      });
    });

    it('shows it in the project tagline', () => {
      expect(findScopedProjectTagline().props('hint')).toBe(
        "Merge request !42 can't be found in this project.",
      );
    });
  });

  describe('when AgentFlowFilteredSearch emits search-variables-updated', () => {
    beforeEach(() => {
      createWrapper();
      findFilteredSearch().vm.$emit('search-variables-updated', {
        sort: 'CREATED_ASC',
        filters: { statusGroup: 'ACTIVE' },
        updatedAfter: null,
      });
    });

    it('emits query-variables-updated with the merged search variables and reset pagination', () => {
      expect(wrapper.emitted('query-variables-updated')).toEqual([
        [
          {
            sort: 'CREATED_ASC',
            filters: { statusGroup: 'ACTIVE' },
            updatedAfter: null,
            pagination: { first: 20, before: null, after: null, last: null },
          },
        ],
      ]);
    });

    describe('when the next page is then requested', () => {
      beforeEach(() => {
        findWorkflowsList().vm.$emit('next-page');
      });

      it('preserves the search variables across the page turn', () => {
        const emitted = wrapper.emitted('query-variables-updated');

        expect(emitted).toHaveLength(2);
        expect(emitted[1]).toEqual([
          {
            sort: 'CREATED_ASC',
            filters: { statusGroup: 'ACTIVE' },
            updatedAfter: null,
            pagination: { before: null, after: 'asdf', first: 20, last: null },
          },
        ]);
      });
    });
  });

  describe('when mounted with filters restored from a previous visit', () => {
    const initialFilters = { statusGroup: 'ACTIVE', updatedAfter: '2020-06-06T00:00:00.000Z' };

    beforeEach(() => {
      createWrapper({ props: { initialFilters } });
    });

    it('passes the restored filters to AgentFlowFilteredSearch', () => {
      expect(findFilteredSearch().props('initialFilters')).toEqual(initialFilters);
    });

    describe('when the next page is requested before any filter interaction', () => {
      beforeEach(() => {
        findWorkflowsList().vm.$emit('next-page');
      });

      it('keeps the restored filters and sends updatedAfter as its own variable', () => {
        expect(wrapper.emitted('query-variables-updated')).toEqual([
          [
            {
              sort: 'UPDATED_DESC',
              filters: { statusGroup: 'ACTIVE' },
              updatedAfter: '2020-06-06T00:00:00.000Z',
              pagination: { before: null, after: 'asdf', first: 20, last: null },
            },
          ],
        ]);
      });
    });
  });

  describe('pagination', () => {
    beforeEach(() => {
      createWrapper();
    });

    describe('when next page is requested', () => {
      beforeEach(() => {
        findWorkflowsList().vm.$emit('next-page');
      });

      it('emits query-variables-updated event with correct parameters', () => {
        expect(wrapper.emitted('query-variables-updated')).toEqual([
          [
            {
              sort: 'UPDATED_DESC',
              pagination: {
                before: null,
                after: 'asdf',
                first: 20,
                last: null,
              },
              filters: {},
              updatedAfter: null,
            },
          ],
        ]);
      });
    });

    describe('when previous page is requested', () => {
      beforeEach(() => {
        findWorkflowsList().vm.$emit('prev-page');
      });

      it('emits query-variables-updated event with correct parameters', () => {
        expect(wrapper.emitted('query-variables-updated')).toEqual([
          [
            {
              sort: 'UPDATED_DESC',
              pagination: {
                after: null,
                before: 'asdf',
                first: null,
                last: 20,
              },
              filters: {},
              updatedAfter: null,
            },
          ],
        ]);
      });
    });
  });

  describe('no credits banner', () => {
    describe.each`
      creditsAvailable | shouldShow
      ${true}          | ${false}
      ${false}         | ${true}
    `('when creditsAvailable is $creditsAvailable', ({ creditsAvailable, shouldShow }) => {
      beforeEach(() => {
        createWrapper({ provide: { creditsAvailable } });
      });

      it(`renders the banner: ${shouldShow}`, () => {
        expect(findNoCreditsBanner().exists()).toBe(shouldShow);
      });
    });

    describe('when billing is forbidden', () => {
      beforeEach(() => {
        createWrapper({ provide: { creditsAvailable: false, billingForbidden: true } });
      });

      it('does not render the no credits banner', () => {
        expect(findNoCreditsBanner().exists()).toBe(false);
      });
    });
  });

  describe('usage billing forbidden banner', () => {
    describe('when credits are available', () => {
      beforeEach(() => {
        createWrapper({ provide: { creditsAvailable: true, billingForbidden: true } });
      });

      it('does not render', () => {
        expect(findUsageBillingForbiddenBanner().exists()).toBe(false);
      });
    });

    describe('when billing is not forbidden', () => {
      beforeEach(() => {
        createWrapper({ provide: { creditsAvailable: false, billingForbidden: false } });
      });

      it('does not render', () => {
        expect(findUsageBillingForbiddenBanner().exists()).toBe(false);
      });
    });

    describe('when credits are unavailable and billing is forbidden', () => {
      beforeEach(() => {
        createWrapper({ provide: { creditsAvailable: false, billingForbidden: true } });
      });

      it('renders', () => {
        expect(findUsageBillingForbiddenBanner().exists()).toBe(true);
      });
    });
  });
});

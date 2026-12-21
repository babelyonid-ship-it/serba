import Vue, { nextTick, reactive } from 'vue';
import VueApollo from 'vue-apollo';
import {
  GlAlert,
  GlDashboardLayout,
  GlEmptyState,
  GlExperimentBadge,
  GlLink,
  GlSprintf,
  GlTabs,
  GlTab,
} from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import setWindowLocation from 'helpers/set_window_location_helper';
import { stubComponent } from 'helpers/stub_component';
import { TEST_HOST } from 'helpers/test_constants';
import ExploreAnalyticsDashboard from '~/explore/analytics_dashboards/pages/details.vue';
import DashboardFilters from 'ee_else_ce/explore/analytics_dashboards/components/dashboard_filters.vue';
import DashboardLoader from '~/explore/analytics_dashboards/components/dashboard_loader.vue';
import SectionHeader from '~/explore/analytics_dashboards/components/section_header.vue';
import AnalyticsDashboardPanel from '~/explore/analytics_dashboards/components/analytics_dashboard_panel.vue';
import { createAlert } from '~/alert';
import {
  EXPLORE_DASHBOARD_MARK_PANELS_IN_VIEW_LOADED,
  EXPLORE_DASHBOARD_MARK_SCOPE_SET,
  EXPLORE_DASHBOARD_MEASURE_PANELS_IN_VIEW,
} from '~/performance/constants';
import { markLoadStep, PanelsInViewTimer } from '~/explore/analytics_dashboards/load_performance';
import getDashboardQuery from '~/explore/analytics_dashboards/graphql/get_dashboard.query.graphql';
import {
  EVENT_VIEW_DASHBOARD,
  EVENT_VIEW_DASHBOARD_BY_ORGANIZATION,
  trackDashboardEvent,
  trackOrganizationDashboardEvent,
} from '~/explore/analytics_dashboards/tracking';
import {
  mockCustomDashboard,
  mockDashboardResponse,
  mockDashboardWithPanelViewsResponse,
  mockPanelWithViews,
} from '../mock_data';

Vue.use(VueApollo);

jest.mock('~/alert');
jest.mock('~/explore/analytics_dashboards/tracking', () => ({
  ...jest.requireActual('~/explore/analytics_dashboards/tracking'),
  trackDashboardEvent: jest.fn(),
  trackOrganizationDashboardEvent: jest.fn(),
}));
jest.mock('~/explore/analytics_dashboards/load_performance');

describe('ExploreAnalyticsDashboardDetails', () => {
  let wrapper;

  const mockBreadcrumbState = { name: '', slug: '', update: jest.fn() };

  const mockResolvedQuery = (queryResponse = mockDashboardResponse) =>
    createMockApollo([[getDashboardQuery, jest.fn().mockResolvedValue({ data: queryResponse })]]);

  const createComponent = ({
    requestHandlers,
    routeParams = { slug: '3' },
    stubs = {},
    scopedSlots = {},
    glFeatures = {},
  } = {}) => {
    wrapper = shallowMountExtended(ExploreAnalyticsDashboard, {
      apolloProvider: requestHandlers || mockResolvedQuery(),
      provide: {
        breadcrumbState: mockBreadcrumbState,
        exploreAnalyticsDashboardsPath: '/explore/analytics_dashboards',
        glFeatures,
      },
      mocks: { $route: { params: routeParams } },
      stubs: { DashboardLoader, ...stubs },
      scopedSlots,
    });
  };

  const findDashboardLayout = () => wrapper.findComponent(GlDashboardLayout);
  const findDashboardLoader = () => wrapper.findComponent(DashboardLoader);
  const findDashboardFilters = () => wrapper.findComponent(DashboardFilters);
  const findViewsTabs = () => wrapper.findComponent(GlTabs);
  const findViewTabs = () => wrapper.findAllComponents(GlTab);
  const findEmptyState = () => wrapper.findComponent(GlEmptyState);
  const findResetButton = () => wrapper.findComponentByTestId('dashboard-filters-reset');
  const findScopePaths = () => findDashboardFilters().props('scopePaths');
  const currentScopeParam = () => new URLSearchParams(window.location.search).get('scope');

  const mockGroup = { id: 1, name: 'GitLab.org', fullPath: 'gitlab-org', type: 'Group' };
  const mockOrganization = {
    id: null,
    name: 'Organization',
    fullPath: '@organization',
    type: 'Organization',
  };
  const mockProject = {
    id: 2,
    name: 'GitLab',
    fullPath: 'gitlab-org/gitlab',
    type: 'Project',
  };
  const mockOtherGroup = { id: 3, name: 'GitLab.com', fullPath: 'gitlab-com', type: 'Group' };

  const selectScope = async (...namespaces) => {
    findDashboardFilters().vm.$emit('set-scope', namespaces);
    await waitForPromises();
  };
  const selectGroup = () => selectScope(mockGroup);
  const clearScope = () => selectScope();

  // Emits `loaded` the way the real loader does, so the page seeds its filters from the
  // dashboard's own filter config.
  const filtersLoaderStubFor = (
    config = { panels: [] },
    errors = [],
    isSystemDashboard = true,
  ) => ({
    template: `
      <div>
        <slot name="dashboard" :config="dashboardConfig" :errors="errors" :cell-height="undefined" :min-cell-height="undefined" :has-panels="false" :is-system-dashboard="isSystemDashboard" />
      </div>
    `,
    data() {
      return { dashboardConfig: config, errors, isSystemDashboard };
    },
    mounted() {
      this.$emit('loaded', { config });
    },
  });

  const filtersLoaderStub = filtersLoaderStubFor();

  const filtersLayoutStub = {
    props: ['filters', 'filtersClass'],
    template: '<div><slot name="filters" /></div>',
  };

  const panelLayoutStub = {
    props: ['config'],
    // Like GlDashboardLayout, hands the slot a panel without its `gridAttributes`.
    methods: { slotPanel: ({ gridAttributes, ...panel }) => panel },
    template: `
        <div>
          <slot name="filters" />
          <slot name="panel" v-if="config.panels.length" :panel="slotPanel(config.panels[0])" />
        </div>
      `,
  };

  const createWithFilters = async (
    loaderStub = filtersLoaderStub,
    { stubs = {}, ...options } = {},
  ) => {
    createComponent({
      stubs: { DashboardLoader: loaderStub, GlDashboardLayout: filtersLayoutStub, ...stubs },
      ...options,
    });
    await waitForPromises();
  };

  const currentDateRangeParams = () => {
    const params = new URLSearchParams(window.location.search);
    return {
      dateRangeOption: params.get('date_range'),
      startDate: params.get('start_date'),
      endDate: params.get('end_date'),
    };
  };

  const selectDateRange = async (dateRange) => {
    findDashboardFilters().vm.$emit('set-date-range', dateRange);
    await waitForPromises();
  };

  // Every window asserted here runs between UTC midnights, so the bounds are given as plain
  // `yyyy-mm-dd` and the helper fills in the time.
  const expectFilterDates = (start, end) => {
    const { startDate, endDate } = findDashboardLayout().props('filters');

    expect([startDate.toISOString(), endDate.toISOString()]).toEqual([
      `${start}T00:00:00.000Z`,
      `${end}T00:00:00.000Z`,
    ]);
  };

  describe('invalid dashboard configuration', () => {
    const errors = [
      "property '/panels/0' is missing required keys: visualization",
      'root is missing required keys: title',
    ];
    const alertStub = stubComponent(GlAlert, { template: '<div><slot></slot></div>' });
    const findInvalidConfigAlert = () =>
      wrapper.findComponentByTestId('dashboard-invalid-config-alert');

    it('renders a non-dismissible danger alert listing every error', async () => {
      await createWithFilters(filtersLoaderStubFor({ panels: [] }, errors), {
        stubs: { GlAlert: alertStub },
      });

      expect(findInvalidConfigAlert().props()).toMatchObject({
        variant: 'danger',
        dismissible: false,
        title: 'Invalid dashboard configuration',
        primaryButtonText: 'Learn more',
        primaryButtonLink: '/help/user/analytics/analytics_dashboards',
      });
      expect(
        findInvalidConfigAlert()
          .findAll('li')
          .wrappers.map((li) => li.text()),
      ).toEqual(errors);
    });

    it('keeps rendering the dashboard layout under the alert', async () => {
      await createWithFilters(filtersLoaderStubFor({ panels: [] }, errors));

      expect(findDashboardLayout().exists()).toBe(true);
    });

    it('leaves the tile of a panel without a visualization empty once a group is selected', async () => {
      const panels = [
        { title: 'No visualization', gridAttributes: { xPos: 0, yPos: 0, width: 6, height: 10 } },
      ];
      await createWithFilters(filtersLoaderStubFor({ panels }, errors), {
        stubs: { GlDashboardLayout: panelLayoutStub },
      });
      await selectGroup();

      expect(findInvalidConfigAlert().exists()).toBe(true);
      expect(wrapper.findComponent(AnalyticsDashboardPanel).exists()).toBe(false);
      expect(wrapper.findComponent(SectionHeader).exists()).toBe(false);
    });

    it('renders no alert for a valid dashboard', async () => {
      await createWithFilters();

      expect(findInvalidConfigAlert().exists()).toBe(false);
    });
  });

  describe('dashboard filters', () => {
    beforeEach(() => createWithFilters());

    it('scopes the sticky filter bar page styles to the dashboard layout', () => {
      expect(findDashboardLayout().classes()).toContain('explore-analytics-dashboard');
    });

    it('marks the filters wrapper with the class the sticky styles target', () => {
      expect(findDashboardLayout().props('filtersClass')).toBe('explore-dashboard-filters');
    });

    describe('when filters change', () => {
      let layoutBefore;
      let filterBarBefore;

      beforeEach(async () => {
        layoutBefore = findDashboardLayout().element;
        filterBarBefore = findDashboardFilters().element;
        await selectScope(mockGroup);
        findDashboardFilters().vm.$emit('set-date-range', { dateRangeOption: '7d' });
        await waitForPromises();
      });

      // A remount would reset the scroll position, defeating the sticky filter bar.
      it('keeps the layout and filter bar mounted', () => {
        expect(findDashboardLayout().element).toBe(layoutBefore);
        expect(findDashboardFilters().element).toBe(filterBarBefore);
      });
    });

    // The picker renders its default without emitting it, so the page seeds the filters
    // to match. A panel would otherwise resolve a window the picker does not name.
    it('seeds the dashboard layout filters with the default date range', () => {
      expect(findDashboardLayout().props('filters')).toMatchObject({ dateRangeOption: '30d' });
      expectFilterDates('2020-06-06', '2020-07-06');
    });

    describe('when dashboard-filters emits set-scope with a group', () => {
      beforeEach(() => selectScope(mockGroup));

      it('passes the selected group full path to the dashboard layout filters', () => {
        expect(findDashboardLayout().props('filters')).toMatchObject({
          groups: [mockGroup.fullPath],
          projects: [],
        });
      });
    });

    describe('when dashboard-filters emits set-scope with the organization', () => {
      beforeEach(() => selectScope(mockOrganization));

      it('sets the organization, and no group or project', () => {
        expect(findDashboardLayout().props('filters')).toMatchObject({
          groups: [],
          projects: [],
          organization: true,
        });
      });

      it('counts as a selected scope, so panels render', () => {
        expect(findEmptyState().exists()).toBe(false);
      });

      it('leaves the reset button disabled, as the organization is the default', () => {
        expect(findResetButton().props('disabled')).toBe(true);
      });

      it('tracks the organization event rather than a namespace one', () => {
        expect(trackOrganizationDashboardEvent).toHaveBeenCalledWith(
          EVENT_VIEW_DASHBOARD_BY_ORGANIZATION,
          expect.anything(),
        );
        expect(trackDashboardEvent).not.toHaveBeenCalled();
      });
    });

    describe('when dashboard-filters emits set-scope with a project', () => {
      beforeEach(() => selectScope(mockProject));

      it('passes the project as the scope, and no group', () => {
        expect(findDashboardLayout().props('filters')).toMatchObject({
          groups: [],
          projects: [mockProject.fullPath],
        });
      });
    });

    describe('when dashboard-filters emits set-scope with groups and projects together', () => {
      beforeEach(() => selectScope(mockGroup, mockProject, mockOtherGroup));

      // Panels read the two separately, so each pick lands in the list its type names.
      it('splits them into the two lists, keeping the order they were picked in', () => {
        expect(findDashboardLayout().props('filters')).toMatchObject({
          groups: [mockGroup.fullPath, mockOtherGroup.fullPath],
          projects: [mockProject.fullPath],
        });
      });
    });

    describe('when dashboard-filters emits set-scope with nothing selected', () => {
      beforeEach(async () => {
        await selectScope(mockProject);
        await clearScope();
      });

      it('clears both on the dashboard layout filters', () => {
        expect(findDashboardLayout().props('filters')).toMatchObject({
          groups: [],
          projects: [],
        });
      });
    });

    describe('when dashboard-filters emits set-date-range', () => {
      const dateRange = {
        dateRangeOption: 'custom',
        startDate: new Date('2026-01-01'),
        endDate: new Date('2026-01-31'),
      };

      beforeEach(async () => {
        findDashboardFilters().vm.$emit('set-date-range', dateRange);
        await waitForPromises();
      });

      it('passes the date range to the dashboard layout filters', () => {
        expect(findDashboardLayout().props('filters')).toMatchObject(dateRange);
      });
    });
  });

  describe('the filter-actions slot', () => {
    const findSlotProbe = () => wrapper.findByTestId('filter-actions-probe');

    beforeEach(() =>
      createWithFilters(undefined, {
        scopedSlots: {
          'filter-actions': `<span data-testid="filter-actions-probe">{{ (props.filters.groups || []).join(',') }}|{{ (props.filters.projects || []).join(',') }}|{{ props.filters.dateRangeOption }}|{{ props.panels.length }}|{{ props.isSystemDashboard }}</span>`,
        },
      }),
    );

    it('exposes no scope before one is selected', () => {
      expect(findSlotProbe().text()).toBe('||30d|0|true');
    });

    it('exposes a selected group in the groups filter', async () => {
      await selectScope(mockGroup);

      expect(findSlotProbe().text()).toBe('gitlab-org||30d|0|true');
    });

    it('exposes a selected project in the projects filter', async () => {
      await selectScope(mockProject);

      expect(findSlotProbe().text()).toBe('|gitlab-org/gitlab|30d|0|true');
    });

    describe('when the scope is cleared', () => {
      beforeEach(async () => {
        await selectScope(mockGroup);
        await clearScope();
      });

      it('clears the scope', () => {
        expect(findSlotProbe().text()).toBe('||30d|0|true');
      });
    });

    describe('with a custom date range', () => {
      const findDateProbe = () => wrapper.findByTestId('filter-actions-date-probe');

      beforeEach(async () => {
        await createWithFilters(undefined, {
          scopedSlots: {
            'filter-actions': `<span data-testid="filter-actions-date-probe">{{ props.filters.startDate && props.filters.startDate.toISOString() }}|{{ props.filters.endDate && props.filters.endDate.toISOString() }}</span>`,
          },
        });
        // The picker hands over local midnight, which carries an offset outside GMT. The time
        // stands in for that offset, since the specs run in GMT.
        await selectDateRange({
          dateRangeOption: 'custom',
          startDate: new Date('2026-01-01T10:00:00Z'),
          endDate: new Date('2026-01-31T10:00:00Z'),
        });
      });

      it('exposes the range in whole UTC days, as the panels query it', () => {
        expect(findDateProbe().text()).toBe('2026-01-01T00:00:00.000Z|2026-01-31T00:00:00.000Z');
      });
    });
  });

  describe('the description-append slot', () => {
    const config = { title: 'Dashboard', description: 'What this dashboard shows.', panels: [] };
    const findDescription = () => wrapper.findByTestId('description');
    // Like GlDashboardLayout, falls back to the plain description when the slot is not filled.
    const descriptionLayoutStub = {
      props: ['config'],
      template: `<div><slot name="description"><p data-testid="description">{{ config.description }}</p></slot></div>`,
    };

    const createWithDescription = (options) =>
      createWithFilters(filtersLoaderStubFor(config), {
        stubs: { GlDashboardLayout: descriptionLayoutStub },
        ...options,
      });

    it('renders its content after the description', async () => {
      await createWithDescription({
        scopedSlots: { 'description-append': '<a href="/credits">Credits</a>' },
      });

      expect(findDescription().text()).toMatch(/^What this dashboard shows.\s+Credits$/);
      expect(findDescription().find('a').attributes('href')).toBe('/credits');
    });

    describe('when the slot is not provided', () => {
      beforeEach(async () => {
        await createWithDescription();
      });

      it('renders the plain description', () => {
        expect(findDescription().text()).toBe('What this dashboard shows.');
      });
    });
  });

  describe('the description link', () => {
    const description = 'What this dashboard shows.';
    const findDescription = () => wrapper.findByTestId('description');
    const findDescriptionLink = () => wrapper.findComponent(GlLink);
    const descriptionLayoutStub = {
      props: ['config'],
      template: `<div><slot name="description"><p data-testid="description">{{ config.description }}</p></slot></div>`,
    };

    const createWithDescriptionLink = (descriptionLink, options) =>
      createWithFilters(
        filtersLoaderStubFor({ title: 'Dashboard', description, descriptionLink, panels: [] }),
        { stubs: { GlDashboardLayout: descriptionLayoutStub, GlSprintf }, ...options },
      );

    afterEach(() => {
      window.gon.relative_url_root = '';
    });

    it('renders the docs link after the description', async () => {
      await createWithDescriptionLink({ text: 'Learn more', url: '/help/user/analytics' });

      expect(findDescription().text()).toMatch(/^What this dashboard shows.\s+Learn more$/);
      expect(findDescriptionLink().props('href')).toBe('/help/user/analytics');
    });

    it('prefixes the docs link with the relative URL root', async () => {
      window.gon.relative_url_root = '/gitlab';
      await createWithDescriptionLink({ text: 'Learn more', url: '/help/user/analytics' });

      expect(findDescriptionLink().props('href')).toBe('/gitlab/help/user/analytics');
    });

    it('opens an absolute link in a new tab, without the relative URL root', async () => {
      window.gon.relative_url_root = '/gitlab';
      await createWithDescriptionLink({ text: 'Learn more', url: 'https://docs.gitlab.com' });

      expect(findDescriptionLink().props()).toMatchObject({
        href: 'https://docs.gitlab.com',
        target: '_blank',
        showExternalIcon: true,
      });
    });

    it('joins the link and the description-append slot with "and"', async () => {
      await createWithDescriptionLink(
        { text: 'Learn more', url: '/help/user/analytics' },
        { scopedSlots: { 'description-append': '<a href="/credits">Credits</a>' } },
      );

      expect(findDescription().text()).toMatch(
        /^What this dashboard shows.\s+Learn more\s+and\s+Credits$/,
      );
    });

    describe('when the dashboard has no description link', () => {
      beforeEach(async () => {
        await createWithDescriptionLink(undefined);
      });

      it('renders no link', () => {
        expect(findDescription().text()).toBe(description);
        expect(findDescriptionLink().exists()).toBe(false);
      });
    });
  });

  describe('the status badge', () => {
    const findTitle = () => wrapper.findByTestId('title');
    const findStatusBadge = () => wrapper.findComponent(GlExperimentBadge);
    // Like GlDashboardLayout, falls back to the plain title when the slot is not filled.
    const titleLayoutStub = {
      props: ['config'],
      template: `<div><slot name="title"><h2 data-testid="title">{{ config.title }}</h2></slot></div>`,
    };

    const createWithStatus = ({ status, isSystemDashboard = true } = {}) =>
      createWithFilters(
        filtersLoaderStubFor({ title: 'Dashboard', status, panels: [] }, [], isSystemDashboard),
        { stubs: { GlDashboardLayout: titleLayoutStub } },
      );

    it.each(['beta', 'experiment'])(
      'renders a %s badge next to the title of a system dashboard',
      async (status) => {
        await createWithStatus({ status });

        expect(findTitle().text()).toBe('Dashboard');
        expect(findStatusBadge().props('type')).toBe(status);
      },
    );

    it('does not render a badge for a system dashboard without a status', async () => {
      await createWithStatus();

      expect(findTitle().text()).toBe('Dashboard');
      expect(findStatusBadge().exists()).toBe(false);
    });

    it('does not render a badge for a custom dashboard', async () => {
      await createWithStatus({ status: 'beta', isSystemDashboard: false });

      expect(findTitle().text()).toBe('Dashboard');
      expect(findStatusBadge().exists()).toBe(false);
    });
  });

  describe('the filter-actions slot duoPrompts', () => {
    const findPromptsProbe = () => wrapper.findByTestId('duo-prompts-probe');
    const promptsProbeSlot = {
      'filter-actions': `<span data-testid="duo-prompts-probe">{{ props.duoPrompts.join(',') }}</span>`,
    };

    it('exposes dashboard-level prompts', async () => {
      await createWithFilters(filtersLoaderStubFor({ panels: [], duoPrompts: ['Dash prompt'] }), {
        scopedSlots: promptsProbeSlot,
      });

      expect(findPromptsProbe().text()).toBe('Dash prompt');
    });

    it('prefers the active view prompts over dashboard-level ones', async () => {
      await createWithFilters(
        filtersLoaderStubFor({
          panels: [],
          duoPrompts: ['Dash prompt'],
          views: [{ title: 'Adoption', panels: [], duoPrompts: ['View prompt'] }],
        }),
        { scopedSlots: promptsProbeSlot },
      );

      expect(findPromptsProbe().text()).toBe('View prompt');
    });

    describe('when the view defines no prompts', () => {
      beforeEach(async () => {
        await createWithFilters(
          filtersLoaderStubFor({
            panels: [],
            duoPrompts: ['Dash prompt'],
            views: [{ title: 'Adoption', panels: [] }],
          }),
          { scopedSlots: promptsProbeSlot },
        );
      });

      it('falls back to dashboard-level prompts', () => {
        expect(findPromptsProbe().text()).toBe('Dash prompt');
      });
    });

    describe('when the config defines no prompts', () => {
      beforeEach(async () => {
        await createWithFilters(undefined, { scopedSlots: promptsProbeSlot });
      });

      it('exposes an empty list', () => {
        expect(findPromptsProbe().text()).toBe('');
      });
    });
  });

  describe('the seeded default date range', () => {
    const configWithDateRange = (dateRange) => ({ panels: [], filters: { dateRange } });

    it('follows the option the dashboard configures', async () => {
      await createWithFilters(
        filtersLoaderStubFor(configWithDateRange({ enabled: true, defaultOption: '7d' })),
      );

      expect(findDashboardLayout().props('filters')).toMatchObject({ dateRangeOption: '7d' });
      expectFilterDates('2020-06-29', '2020-07-06');
    });

    it('falls back to the last 30 days for an unknown option', async () => {
      await createWithFilters(
        filtersLoaderStubFor(
          configWithDateRange({ enabled: true, defaultOption: 'last-fortnight' }),
        ),
      );

      expect(findDashboardLayout().props('filters')).toMatchObject({ dateRangeOption: '30d' });
    });

    it('keeps the reset button disabled for an unknown option', async () => {
      await createWithFilters(
        filtersLoaderStubFor(
          configWithDateRange({ enabled: true, defaultOption: 'last-fortnight' }),
        ),
      );

      expect(findResetButton().props('disabled')).toBe(true);
    });

    describe('when the dashboard turns the filter off', () => {
      beforeEach(async () => {
        await createWithFilters(filtersLoaderStubFor(configWithDateRange({ enabled: false })));
      });

      it('seeds nothing', () => {
        expect(findDashboardLayout().props('filters')).toEqual({});
      });
    });
  });

  describe('resetting filters', () => {
    const group = { id: 1, fullPath: 'gitlab-org' };

    it('renders a disabled reset button', async () => {
      await createWithFilters();

      expect(findResetButton().text()).toBe('Reset');
      expect(findResetButton().attributes('aria-label')).toBe('Reset filters');
      expect(findResetButton().props('disabled')).toBe(true);
    });

    it.each([
      ['set-scope', [mockGroup]],
      ['set-scope', [mockGroup, mockProject]],
      ['set-date-range', { dateRangeOption: '7d' }],
      ['set-search-filters', { author: [{ value: 'root', operator: '=' }] }],
    ])('enables the reset button after dashboard-filters emits %s', async (event, payload) => {
      await createWithFilters();

      findDashboardFilters().vm.$emit(event, payload);
      await waitForPromises();

      expect(findResetButton().props('disabled')).toBe(false);
    });

    it('keeps the reset button disabled for the configured default date range', async () => {
      await createWithFilters();

      findDashboardFilters().vm.$emit('set-date-range', { dateRangeOption: '30d' });
      await waitForPromises();

      expect(findResetButton().props('disabled')).toBe(true);
    });

    describe('when the scope is cleared', () => {
      beforeEach(async () => {
        await createWithFilters();
        await selectScope(mockGroup);
        await clearScope();
      });

      it('disables the reset button again', () => {
        expect(findResetButton().props('disabled')).toBe(true);
      });
    });

    describe('when the reset button is clicked', () => {
      let buttonBefore;
      let filtersBefore;

      beforeEach(async () => {
        await createWithFilters();

        await selectGroup(group);
        findDashboardFilters().vm.$emit('set-date-range', { dateRangeOption: '7d' });
        await waitForPromises();

        buttonBefore = findResetButton().element;
        filtersBefore = findDashboardFilters().element;

        findResetButton().vm.$emit('click');
        await waitForPromises();
      });

      it('disables the reset button', () => {
        expect(findResetButton().props('disabled')).toBe(true);
      });

      it('remounts the filter bar', () => {
        expect(findDashboardFilters().element).not.toBe(filtersBefore);
      });

      it('keeps the reset button mounted', () => {
        expect(findResetButton().element).toBe(buttonBefore);
      });
    });
  });

  describe('the scope URL param', () => {
    afterEach(() => setWindowLocation(TEST_HOST));

    describe('when the param is absent', () => {
      beforeEach(async () => {
        await createWithFilters();
      });

      it('starts the picker with no selection', () => {
        expect(findScopePaths()).toEqual([]);
      });
    });

    describe('when the param is empty', () => {
      beforeEach(async () => {
        setWindowLocation('?scope=');
        await createWithFilters();
      });

      it('starts the picker with no selection', () => {
        expect(findScopePaths()).toEqual([]);
      });
    });

    it('hands the param to the picker on load, so a shared URL opens already scoped', async () => {
      setWindowLocation('?scope=gitlab-org/gitlab');

      await createWithFilters();

      expect(findScopePaths()).toEqual(['gitlab-org/gitlab']);
    });

    it('splits a list of paths, keeping the order the URL gave them', async () => {
      setWindowLocation('?scope=gitlab-org/gitlab,gitlab-com,gitlab-org');

      await createWithFilters();

      expect(findScopePaths()).toEqual(['gitlab-org/gitlab', 'gitlab-com', 'gitlab-org']);
    });

    it('leaves the param out for the organization, which a blank scope already means', async () => {
      setWindowLocation('?scope=gitlab-org');
      await createWithFilters();

      await selectScope(mockOrganization);

      expect(currentScopeParam()).toBe(null);
      expect(findScopePaths()).toEqual([]);
    });

    it('writes the selected path to the param', async () => {
      await createWithFilters();

      await selectScope(mockProject);

      expect(currentScopeParam()).toBe(mockProject.fullPath);
    });

    it('writes every selected path to the param, in the order they were picked', async () => {
      await createWithFilters();

      await selectScope(mockProject, mockGroup);

      expect(currentScopeParam()).toBe(`${mockProject.fullPath},${mockGroup.fullPath}`);
    });

    describe('when the scope is cleared', () => {
      beforeEach(async () => {
        setWindowLocation('?scope=gitlab-org/gitlab');
        await createWithFilters();
        await clearScope();
      });

      it('drops the param', () => {
        expect(currentScopeParam()).toBeNull();
      });
    });

    it('adds no history entry, a filter change not being a place to go back to', async () => {
      await createWithFilters();
      const before = window.history.length;

      await selectScope(mockGroup);

      expect(window.history).toHaveLength(before);
    });

    // Switching views remounts the filter bar along with the rest of the layout, so the path
    // handed to the fresh picker has to be the current selection, not the page-load value.
    it('tracks the selection, so a remounted picker keeps it rather than reverting', async () => {
      setWindowLocation('?scope=gitlab-org');
      await createWithFilters();

      await selectScope(mockProject, mockGroup);

      expect(findScopePaths()).toEqual([mockProject.fullPath, mockGroup.fullPath]);
    });

    describe('when the filters are reset', () => {
      beforeEach(async () => {
        setWindowLocation('?scope=gitlab-org');
        await createWithFilters();

        await selectScope(mockProject);

        findResetButton().vm.$emit('click');
        await waitForPromises();
      });

      it('drops the param', () => {
        expect(currentScopeParam()).toBeNull();
      });

      it('starts the remounted picker with no selection', () => {
        expect(findScopePaths()).toEqual([]);
      });
    });
  });

  describe('the workforce units URL param', () => {
    const unitGid = (id) => `gid://gitlab/Workforce::Unit/${id}`;
    const config = { panels: [], filters: { workforceUnit: { enabled: true } } };
    const currentUnitsParam = () =>
      new URLSearchParams(window.location.search).get('workforce_units');
    const findUnits = () => findDashboardFilters().props('workforceUnits');
    const panelFilters = () => findDashboardLayout().props('filters');
    const knownIds = [74, 5, 7, 9].map((id) => unitGid(id));
    const reportAvailability = async (available, unitIds = available ? knownIds : []) => {
      const units = unitIds.map((id) => ({ id }));
      findDashboardFilters().vm.$emit('workforce-units-ready', available, units);
      await waitForPromises();
    };

    afterEach(() => setWindowLocation(TEST_HOST));

    describe('when the param is absent', () => {
      beforeEach(async () => {
        await createWithFilters(filtersLoaderStubFor(config));
        await reportAvailability(true);
      });

      it('starts with no units', () => {
        expect(findUnits()).toEqual([]);
        expect(panelFilters()).not.toHaveProperty('workforceUnits');
      });
    });

    describe('before the picker reports', () => {
      beforeEach(async () => {
        setWindowLocation('?workforce_units=74');
        await createWithFilters(filtersLoaderStubFor(config));
      });

      it('gives the panels no workforce unit binding', () => {
        expect(panelFilters()).not.toHaveProperty('workforceUnits');
      });

      it('holds the panels back', async () => {
        await createWithFilters(
          filtersLoaderStubFor({
            filters: config.filters,
            panels: [{ title: 'Panel', visualization: { type: 'glql', slug: 'panel' } }],
          }),
          { stubs: { GlDashboardLayout: panelLayoutStub } },
        );
        await selectGroup();

        expect(wrapper.findComponent(AnalyticsDashboardPanel).exists()).toBe(false);

        await reportAvailability(true);

        expect(wrapper.findComponent(AnalyticsDashboardPanel).exists()).toBe(true);
      });
    });

    describe('when the picker reports it is available', () => {
      beforeEach(async () => {
        setWindowLocation('?workforce_units=74,x,5');
        await createWithFilters(filtersLoaderStubFor(config));
        await reportAvailability(true);
      });

      it('turns the numeric ids of the param into GIDs, ignoring anything else', () => {
        expect(findUnits()).toEqual([unitGid(74), unitGid(5)]);
        expect(panelFilters().workforceUnits).toEqual([unitGid(74), unitGid(5)]);
      });

      it('writes the numeric ids to the param and passes the GIDs to the panels', async () => {
        findDashboardFilters().vm.$emit('set-workforce-units', [unitGid(7), unitGid(9)]);
        await waitForPromises();

        expect(currentUnitsParam()).toBe('7,9');
        expect(panelFilters().workforceUnits).toEqual([unitGid(7), unitGid(9)]);
      });

      describe('when the selection is cleared', () => {
        beforeEach(async () => {
          findDashboardFilters().vm.$emit('set-workforce-units', []);
          await waitForPromises();
        });

        it('drops the param', () => {
          expect(currentUnitsParam()).toBeNull();
          expect(panelFilters()).not.toHaveProperty('workforceUnits');
        });
      });
    });

    describe('when the param names units the user cannot read', () => {
      beforeEach(async () => {
        setWindowLocation('?workforce_units=74,999&view=0');
        await createWithFilters(filtersLoaderStubFor(config));
        await reportAvailability(true, [unitGid(74), unitGid(5)]);
      });

      it('keeps only the units the filter found', () => {
        expect(findUnits()).toEqual([unitGid(74)]);
        expect(panelFilters().workforceUnits).toEqual([unitGid(74)]);
      });

      it('rewrites the param and keeps the others', () => {
        expect(currentUnitsParam()).toBe('74');
        expect(new URLSearchParams(window.location.search).get('view')).toBe('0');
      });
    });

    describe('when another dashboard is loaded in place, as from the Apollo cache', () => {
      const panelConfig = {
        filters: config.filters,
        panels: [{ title: 'Panel', visualization: { type: 'glql', slug: 'panel' } }],
      };
      const loaderStub = filtersLoaderStubFor(panelConfig);
      let routeParams;
      const openDashboard = async (search, slug) => {
        setWindowLocation(search);
        routeParams.slug = slug;
        wrapper.findComponent(loaderStub).vm.$emit('loaded', { config: panelConfig });
        await waitForPromises();
      };

      const findFilterKey = () => findDashboardFilters().props('workforceUnitFilterKey');
      const findPanel = () => wrapper.findComponent(AnalyticsDashboardPanel);

      beforeEach(async () => {
        routeParams = reactive({ slug: 'dap_impact' });
        setWindowLocation('?workforce_units=74');
        await createWithFilters(loaderStub, {
          routeParams,
          stubs: { GlDashboardLayout: panelLayoutStub },
        });
        await selectGroup();
        await reportAvailability(true);
      });

      describe('with a URL that names other units', () => {
        beforeEach(() => openDashboard('?workforce_units=5,999', 'other_dashboard'));

        it('remounts the unit filter to check them', () => {
          expect(findFilterKey()).toBe(1);
          expect(findUnits()).toEqual([unitGid(5), unitGid(999)]);
        });

        it('holds the panels back until the filter reports', async () => {
          expect(findPanel().exists()).toBe(false);

          await reportAvailability(true, [unitGid(5)]);

          expect(findPanel().props('filters').workforceUnits).toEqual([unitGid(5)]);
          expect(currentUnitsParam()).toBe('5');
        });
      });

      it('keeps the unit filter for a URL that names the same units', async () => {
        await openDashboard('?workforce_units=74', 'other_dashboard');

        expect(findFilterKey()).toBe(0);
        expect(findPanel().props('filters').workforceUnits).toEqual([unitGid(74)]);
      });

      it('clears the units for a URL that names none, keeping the unit filter', async () => {
        await openDashboard(TEST_HOST, 'other_dashboard');

        expect(findFilterKey()).toBe(0);
        expect(findUnits()).toEqual([]);
        expect(findPanel().props('filters')).not.toHaveProperty('workforceUnits');
      });
    });

    describe('when the picker reports it is unavailable', () => {
      beforeEach(async () => {
        setWindowLocation('?workforce_units=74&view=0');
        await createWithFilters(filtersLoaderStubFor(config));
        await reportAvailability(false);
      });

      it('drops the ids from the panel filters', () => {
        expect(panelFilters()).not.toHaveProperty('workforceUnits');
        expect(findUnits()).toEqual([]);
      });

      it('removes the stray param and keeps the others', () => {
        expect(currentUnitsParam()).toBeNull();
        expect(new URLSearchParams(window.location.search).get('view')).toBe('0');
      });

      it('does not count a hidden selection as an active filter', () => {
        expect(findResetButton().props('disabled')).toBe(true);
      });
    });

    it('never binds units on a dashboard without the workforce unit filter', async () => {
      setWindowLocation('?workforce_units=74');

      await createWithFilters();
      await reportAvailability(true);

      expect(panelFilters()).not.toHaveProperty('workforceUnits');
    });

    describe('when the units fail to load', () => {
      const panelConfig = {
        filters: config.filters,
        panels: [{ title: 'Panel', visualization: { type: 'glql', slug: 'panel' } }],
      };

      beforeEach(async () => {
        setWindowLocation('?workforce_units=74');
        await createWithFilters(filtersLoaderStubFor(panelConfig), {
          stubs: { GlDashboardLayout: panelLayoutStub },
        });
        await selectGroup();

        findDashboardFilters().vm.$emit('workforce-units-error', new Error('boom'));
        await waitForPromises();
      });

      it('keeps the selection in the URL for the next visit', () => {
        expect(currentUnitsParam()).toBe('74');
        expect(findUnits()).toEqual([unitGid(74)]);
      });

      it('renders the panels without the workforce unit binding', () => {
        const panel = wrapper.findComponent(AnalyticsDashboardPanel);

        expect(panel.exists()).toBe(true);
        expect(panel.props('filters')).not.toHaveProperty('workforceUnits');
      });
    });

    describe('when the filter reports a failure after it reported the selection', () => {
      const error = new Error('boom');
      const reportFailure = async (isSelectionChecked) => {
        findDashboardFilters().vm.$emit('workforce-units-error', error, isSelectionChecked);
        await waitForPromises();
      };

      beforeEach(async () => {
        setWindowLocation('?workforce_units=74');
        await createWithFilters(filtersLoaderStubFor(config));
        await reportAvailability(true);
      });

      describe('with the selection checked before the failure', () => {
        beforeEach(() => reportFailure(true));

        it('keeps the selection applied', () => {
          expect(panelFilters().workforceUnits).toEqual([unitGid(74)]);
        });

        it('tells the user', () => {
          expect(createAlert).toHaveBeenCalledWith({
            message: 'Failed to load workforce units. Please try again.',
            error,
            captureError: false,
          });
        });
      });

      describe('with a selection that could not be checked again', () => {
        beforeEach(() => reportFailure(false));

        it('takes the selection away from the panels and keeps it in the URL', () => {
          expect(panelFilters()).not.toHaveProperty('workforceUnits');
          expect(currentUnitsParam()).toBe('74');
        });
      });
    });

    describe('while the panels wait for the picker', () => {
      const layoutWithEmptyState = {
        ...panelLayoutStub,
        template: `
          <div>
            <slot name="filters" />
            <slot name="empty-state" />
          </div>
        `,
      };
      const findLoading = () => wrapper.find('[data-testid="workforce-units-loading"]');

      beforeEach(async () => {
        setWindowLocation('?workforce_units=74');
        await createWithFilters(filtersLoaderStubFor(config), {
          stubs: { GlDashboardLayout: layoutWithEmptyState },
        });
        await selectGroup();
      });

      it('shows a loading state instead of a blank area', () => {
        expect(findLoading().exists()).toBe(true);
      });

      it('replaces it once the picker reports', async () => {
        await reportAvailability(true);

        expect(findLoading().exists()).toBe(false);
      });

      describe('when the load fails', () => {
        beforeEach(async () => {
          findDashboardFilters().vm.$emit('workforce-units-error', new Error('boom'));
          await waitForPromises();
        });

        it('replaces it', () => {
          expect(findLoading().exists()).toBe(false);
        });
      });
    });

    it('tells the user that the units failed to load', async () => {
      const error = new Error('boom');
      await createWithFilters(filtersLoaderStubFor(config));

      findDashboardFilters().vm.$emit('workforce-units-error', error);
      await waitForPromises();

      expect(createAlert).toHaveBeenCalledWith({
        message: 'Failed to load workforce units. Please try again.',
        error,
        captureError: false,
      });
    });

    describe('when the scope and the units both fail to load', () => {
      let scopeAlert;

      beforeEach(async () => {
        scopeAlert = { dismiss: jest.fn() };
        createAlert.mockReturnValueOnce(scopeAlert).mockReturnValueOnce({ dismiss: jest.fn() });
        await createWithFilters(filtersLoaderStubFor(config));
        findDashboardFilters().vm.$emit('error', new Error('scope'));
        findDashboardFilters().vm.$emit('workforce-units-error', new Error('units'));
        await waitForPromises();
      });

      it('keeps a scope load error visible', () => {
        expect(createAlert).toHaveBeenCalledTimes(2);
        expect(scopeAlert.dismiss).not.toHaveBeenCalled();
      });
    });

    describe('reset', () => {
      beforeEach(async () => {
        setWindowLocation('?workforce_units=7&view=0');
        await createWithFilters(filtersLoaderStubFor(config));
      });

      it('is disabled while the selection is not yet known to be usable', () => {
        expect(findResetButton().props('disabled')).toBe(true);
      });

      it('is enabled by the unit selection alone', async () => {
        await reportAvailability(true);

        expect(findResetButton().props('disabled')).toBe(false);
      });

      it('hands the units the filter listed back to the remounted filter instead of refetching', async () => {
        const listed = knownIds.map((id) => ({ id }));
        findDashboardFilters().vm.$emit('workforce-units-loaded', listed);
        await reportAvailability(true);

        findResetButton().vm.$emit('click');
        await waitForPromises();

        expect(findDashboardFilters().props('workforceUnitsLoaded')).toEqual(listed);
      });

      it('clears the units and keeps the other params', async () => {
        await reportAvailability(true);

        findResetButton().vm.$emit('click');
        await waitForPromises();

        expect(currentUnitsParam()).toBeNull();
        expect(findUnits()).toEqual([]);
        expect(new URLSearchParams(window.location.search).get('view')).toBe('0');
      });
    });
  });

  describe('the date range URL params', () => {
    const configWithDateRange = (dateRange) => ({ panels: [], filters: { dateRange } });
    const customRange = {
      dateRangeOption: 'custom',
      startDate: new Date('2020-05-05T00:00:00.000Z'),
      endDate: new Date('2020-06-30T00:00:00.000Z'),
    };

    afterEach(() => setWindowLocation(TEST_HOST));

    describe('on load', () => {
      it('restores a named option from the params, so a shared URL opens on that range', async () => {
        setWindowLocation('?date_range=90d');

        await createWithFilters();

        expect(findDashboardLayout().props('filters')).toMatchObject({ dateRangeOption: '90d' });
        expectFilterDates('2020-04-07', '2020-07-06');
      });

      it('hands the restored range to the filter bar, so the picker agrees with the URL', async () => {
        setWindowLocation('?date_range=90d');

        await createWithFilters();

        expect(findDashboardFilters().props('dateRangeFilter')).toMatchObject({
          dateRangeOption: '90d',
        });
      });

      it('restores both bounds of a custom range', async () => {
        setWindowLocation('?date_range=custom&start_date=2020-05-05&end_date=2020-06-30');

        await createWithFilters();

        expect(findDashboardLayout().props('filters')).toMatchObject({
          dateRangeOption: 'custom',
        });
        expectFilterDates('2020-05-05', '2020-06-30');
      });

      describe('when the params name no range', () => {
        beforeEach(async () => {
          await createWithFilters(
            filtersLoaderStubFor(configWithDateRange({ enabled: true, defaultOption: '7d' })),
          );
        });

        it('falls back to the configured default', () => {
          expect(findDashboardLayout().props('filters')).toMatchObject({ dateRangeOption: '7d' });
        });
      });

      // The dashboard's day limit applies to the options it lists, so an option outside that
      // list would query a window past the limit.
      it('ignores an option the dashboard does not offer', async () => {
        setWindowLocation('?date_range=365d');

        await createWithFilters(
          filtersLoaderStubFor(
            configWithDateRange({ enabled: true, defaultOption: '30d', options: ['7d', '30d'] }),
          ),
        );

        expect(findDashboardLayout().props('filters')).toMatchObject({ dateRangeOption: '30d' });
      });

      it('ignores a custom range longer than the dashboard allows', async () => {
        setWindowLocation('?date_range=custom&start_date=2019-01-01&end_date=2020-07-01');

        await createWithFilters(
          filtersLoaderStubFor(
            configWithDateRange({ enabled: true, defaultOption: '30d', numberOfDaysLimit: 180 }),
          ),
        );

        expect(findDashboardLayout().props('filters')).toMatchObject({ dateRangeOption: '30d' });
      });

      it('ignores a custom range ending after today', async () => {
        setWindowLocation('?date_range=custom&start_date=2020-07-01&end_date=2020-07-07');

        await createWithFilters(
          filtersLoaderStubFor(configWithDateRange({ enabled: true, defaultOption: '30d' })),
        );

        expect(findDashboardLayout().props('filters')).toMatchObject({ dateRangeOption: '30d' });
      });

      describe('when the dashboard turns the filter off', () => {
        beforeEach(async () => {
          setWindowLocation('?date_range=90d');

          await createWithFilters(filtersLoaderStubFor(configWithDateRange({ enabled: false })));
        });

        it('seeds nothing, params or not', () => {
          expect(findDashboardLayout().props('filters')).toEqual({});
        });
      });
    });

    describe('when the date range changes', () => {
      beforeEach(() => createWithFilters());

      it('writes the selected option to the params', async () => {
        await selectDateRange({
          dateRangeOption: '90d',
          startDate: new Date('2020-04-07T00:00:00.000Z'),
          endDate: new Date('2020-07-06T00:00:00.000Z'),
        });

        expect(currentDateRangeParams()).toEqual({
          dateRangeOption: '90d',
          startDate: null,
          endDate: null,
        });
      });

      it('writes both bounds of a custom range', async () => {
        await selectDateRange(customRange);

        expect(currentDateRangeParams()).toEqual({
          dateRangeOption: 'custom',
          startDate: '2020-05-05',
          endDate: '2020-06-30',
        });
      });

      it('writes the day the picker names and queries it in UTC', async () => {
        await selectDateRange({
          dateRangeOption: 'custom',
          startDate: new Date('2020-05-05T13:45:00.000Z'),
          endDate: new Date('2020-06-30T13:45:00.000Z'),
        });

        expect(currentDateRangeParams()).toMatchObject({
          startDate: '2020-05-05',
          endDate: '2020-06-30',
        });
        expectFilterDates('2020-05-05', '2020-06-30');
      });

      it('drops the bounds again on returning to a named option', async () => {
        await selectDateRange(customRange);
        await selectDateRange({ dateRangeOption: '30d' });

        expect(currentDateRangeParams()).toEqual({
          dateRangeOption: '30d',
          startDate: null,
          endDate: null,
        });
      });

      it('adds no history entry, a filter change not being a place to go back to', async () => {
        const before = window.history.length;

        await selectDateRange({ dateRangeOption: '90d' });

        expect(window.history).toHaveLength(before);
      });
    });

    describe('when the filters are reset', () => {
      it('clears the params rather than pinning the default', async () => {
        await createWithFilters();
        await selectDateRange(customRange);

        findResetButton().vm.$emit('click');
        await waitForPromises();

        expect(currentDateRangeParams()).toEqual({
          dateRangeOption: null,
          startDate: null,
          endDate: null,
        });
      });
    });
  });

  describe('the filtered search tokens', () => {
    const filteredSearchConfig = {
      panels: [],
      filters: { filteredSearch: { enabled: true, options: [{ token: 'target_branch' }] } },
    };
    const mainBranch = { 'target-branch': [{ value: 'main', operator: '=' }] };

    const createWithFilteredSearch = (config = filteredSearchConfig) =>
      createWithFilters(filtersLoaderStubFor(config));

    const selectTokens = async (searchFilters) => {
      findDashboardFilters().vm.$emit('set-search-filters', searchFilters);
      await waitForPromises();
    };

    afterEach(() => setWindowLocation(TEST_HOST));

    it('restores the tokens from the params on load', async () => {
      setWindowLocation('?target-branch[]=main');

      await createWithFilteredSearch();

      expect(findDashboardFilters().props('searchFilters')).toEqual(mainBranch);
      expect(findDashboardLayout().props('filters')).toMatchObject({ searchFilters: mainBranch });
    });

    it('ignores the params of tokens and operators the dashboard does not offer', async () => {
      setWindowLocation('?author[]=root&not[label][]=bug&not[target-branch][]=main');

      await createWithFilteredSearch();

      expect(findDashboardLayout().props('filters')).toMatchObject({ searchFilters: {} });
    });

    describe('when the dashboard has no filtered search', () => {
      beforeEach(async () => {
        setWindowLocation('?target-branch[]=main');
        await createWithFilteredSearch({ panels: [] });
      });

      it('ignores token params', () => {
        expect(findDashboardLayout().props('filters')).not.toHaveProperty('searchFilters');
      });
    });

    it('tells the filters whether a namespace is selected', async () => {
      await createWithFilteredSearch();

      expect(findDashboardFilters().props('hasNamespace')).toBe(false);

      await selectGroup();

      expect(findDashboardFilters().props('hasNamespace')).toBe(true);
    });

    describe('when the tokens change', () => {
      beforeEach(async () => {
        setWindowLocation('?scope=gitlab-org');
        await createWithFilteredSearch();
        await selectTokens(mainBranch);
      });

      it('hands them to the panels', () => {
        expect(findDashboardLayout().props('filters')).toMatchObject({ searchFilters: mainBranch });
      });

      it('writes them to the params, keeping the others', () => {
        expect(window.location.search).toBe('?scope=gitlab-org&target-branch%5B%5D=main');
      });

      it('clears the param of a removed token', async () => {
        await selectTokens({});

        expect(window.location.search).toBe('?scope=gitlab-org');
      });
    });

    describe('when the params name a token without brackets', () => {
      beforeEach(async () => {
        setWindowLocation('?scope=gitlab-org&target-branch=main');
        await createWithFilteredSearch();
      });

      describe('when the token is removed', () => {
        beforeEach(async () => {
          await selectTokens({});
        });

        it('clears it', () => {
          expect(window.location.search).toBe('?scope=gitlab-org');
        });
      });

      describe('when the tokens change', () => {
        it('rewrites it with brackets', async () => {
          await selectTokens({ 'target-branch': [{ value: 'develop', operator: '=' }] });

          expect(window.location.search).toBe('?scope=gitlab-org&target-branch%5B%5D=develop');
        });
      });
    });

    describe('when the filters are reset', () => {
      beforeEach(async () => {
        await createWithFilteredSearch();
        await selectTokens(mainBranch);

        findResetButton().vm.$emit('click');
        await waitForPromises();
      });

      it('clears the tokens', () => {
        expect(findDashboardFilters().props('searchFilters')).toEqual({});
      });

      it('clears the params', () => {
        expect(window.location.search).toBe('');
      });
    });
  });

  describe('filters do not override each other in the URL', () => {
    const visualization = { slug: 'line_chart', type: 'LineChart' };
    const viewsConfig = {
      panels: [],
      views: [
        { title: 'Overview', panels: [{ id: 'panel-1', title: 'Overview panel', visualization }] },
        { title: 'Details', panels: [{ id: 'panel-2', title: 'Details panel', visualization }] },
      ],
    };

    const findPanel = () => wrapper.findComponent(AnalyticsDashboardPanel);

    // Panels only render for a selected namespace, so the scope param is written on the way in.
    const createWithViewPanels = async () => {
      createComponent({
        stubs: {
          DashboardLoader: filtersLoaderStubFor(viewsConfig),
          GlDashboardLayout: panelLayoutStub,
        },
      });

      await waitForPromises();
      await selectScope(mockGroup);
    };

    afterEach(() => setWindowLocation(TEST_HOST));

    describe('when the scope changes', () => {
      beforeEach(async () => {
        setWindowLocation('?view=1&date_range=90d');
        await createWithFilters();
        await selectScope(mockGroup);
      });

      it('keeps the view and date range params', () => {
        expect(window.location.search).toBe(`?view=1&date_range=90d&scope=${mockGroup.fullPath}`);
      });
    });

    describe('when the date range changes', () => {
      it('keeps the view and scope params', async () => {
        setWindowLocation('?view=1&scope=gitlab-org');
        await createWithFilters();

        await selectDateRange({ dateRangeOption: '90d' });

        expect(window.location.search).toBe('?view=1&scope=gitlab-org&date_range=90d');
      });
    });

    describe('when the view changes', () => {
      beforeEach(async () => {
        setWindowLocation('?date_range=90d');
        await createWithViewPanels();
        findPanel().vm.$emit('select-dashboard-view', 1);
        await waitForPromises();
      });

      it('keeps the scope and date range params', () => {
        expect(window.location.search).toBe('?date_range=90d&scope=gitlab-org&view=1');
      });
    });
  });

  describe('dashboard views', () => {
    const overviewPanels = [{ id: 'panel-1', title: 'Overview panel' }];
    const detailsPanels = [
      { id: 'panel-2', title: 'Details panel one' },
      { id: 'panel-3', title: 'Details panel two' },
    ];
    const configWithViews = {
      panels: [],
      views: [
        { title: 'Overview', panels: overviewPanels },
        { title: 'Details', panels: detailsPanels },
      ],
    };

    const dashboardLoaderSlotStub = (config) =>
      stubComponent(DashboardLoader, {
        data() {
          return { slotConfig: config };
        },
        created() {
          // Mirrors the real loader, which emits `loaded` before the dashboard
          // slot first renders.
          this.$emit('loaded', { config: this.slotConfig });
        },
        template: `
          <div>
            <slot name="dashboard" :config="slotConfig" :cell-height="undefined" :min-cell-height="undefined" />
          </div>
        `,
      });

    const filtersSlotStub = {
      props: ['config'],
      template: '<div><slot name="filters" /></div>',
    };

    // Panels only render once a namespace is chosen, so these specs select a
    // group before asserting on them.
    const createWithConfig = async (config, { scopedSlots } = {}) => {
      createComponent({
        stubs: {
          DashboardLoader: dashboardLoaderSlotStub(config),
          GlDashboardLayout: filtersSlotStub,
        },
        scopedSlots,
      });

      await waitForPromises();
      await selectGroup();
    };

    describe('when the dashboard defines views', () => {
      let filterActionsProps;

      beforeEach(() =>
        createWithConfig(configWithViews, {
          scopedSlots: {
            'filter-actions': (props) => {
              filterActionsProps = props;
            },
          },
        }),
      );

      it('renders a tab for each view', () => {
        expect(findViewsTabs().exists()).toBe(true);
        expect(findViewTabs().wrappers.map((tab) => tab.attributes('title'))).toEqual([
          'Overview',
          'Details',
        ]);
      });

      it('feeds the first view panels to the layout by default', () => {
        expect(findDashboardLayout().props('config').panels).toEqual(overviewPanels);
      });

      describe('when switching views', () => {
        // The trigger stays in each test: the specs check the state across ticks.
        it('feeds the selected view panels to the layout', async () => {
          findViewsTabs().vm.$emit('input', 1);
          await waitForPromises();

          expect(findDashboardLayout().props('config').panels).toEqual(detailsPanels);
        });

        it('withholds the panels from the layout for a tick', async () => {
          findViewsTabs().vm.$emit('input', 1);
          await nextTick();

          expect(findDashboardLayout().props('config').panels).toEqual([]);

          await waitForPromises();

          expect(findDashboardLayout().props('config').panels).toEqual(detailsPanels);
        });

        it('keeps the panels in the filter-actions slot', async () => {
          findViewsTabs().vm.$emit('input', 1);
          await nextTick();

          expect(filterActionsProps.panels).toEqual(detailsPanels);
        });
      });

      it('syncs the active view tab with the view query param', () => {
        expect(findViewsTabs().props('syncActiveTabWithQueryParams')).toBe(true);
        expect(findViewsTabs().props('queryParamName')).toBe('view');
      });

      describe('when the filters are reset', () => {
        beforeEach(async () => {
          findViewsTabs().vm.$emit('input', 1);
          await waitForPromises();
          findResetButton().vm.$emit('click');
          await waitForPromises();
        });

        // Resetting clears the namespace, so the layout drops its panels. The
        // tab selection is what must survive.
        it('keeps the active view', () => {
          expect(findViewsTabs().props('value')).toBe(1);
        });
      });
    });

    describe('when the URL contains a view query param', () => {
      beforeEach(() => {
        setWindowLocation('?view=1');
        return createWithConfig(configWithViews);
      });

      it('feeds the deep-linked view panels to the layout', () => {
        expect(findDashboardLayout().props('config').panels).toEqual(detailsPanels);
      });
    });

    describe('when the URL contains an invalid view query param', () => {
      describe.each(['2', '-1', 'abc', '01', ''])('with the param "%s"', (view) => {
        beforeEach(async () => {
          setWindowLocation(`?view=${view}`);
          await createWithConfig(configWithViews);
        });

        it('falls back to the first view', () => {
          expect(findDashboardLayout().props('config').panels).toEqual(overviewPanels);
        });
      });
    });

    describe('when navigating to a different dashboard', () => {
      beforeEach(async () => {
        setWindowLocation('?view=1');
        await createWithConfig(configWithViews);

        // Router navigation to another dashboard drops the query string, then
        // the loader re-emits `loaded` with the new dashboard's config.
        setWindowLocation(TEST_HOST);
        findDashboardLoader().vm.$emit('loaded', { config: configWithViews });
        await waitForPromises();
      });

      it('resets to the first view', () => {
        expect(findDashboardLayout().props('config').panels).toEqual(overviewPanels);
      });
    });

    describe('when the dashboard has no views', () => {
      beforeEach(() => createWithConfig({ panels: overviewPanels }));

      it('does not render the views tabs', () => {
        expect(findViewsTabs().exists()).toBe(false);
      });

      it('passes the dashboard config through to the layout unchanged', () => {
        expect(findDashboardLayout().props('config').panels).toEqual(overviewPanels);
      });
    });

    describe('when the dashboard has no views and the URL contains a view query param', () => {
      beforeEach(() => {
        setWindowLocation('?view=1');
        return createWithConfig({ panels: overviewPanels });
      });

      it('ignores the param and renders the dashboard panels', () => {
        expect(findViewsTabs().exists()).toBe(false);
        expect(findDashboardLayout().props('config').panels).toEqual(overviewPanels);
      });
    });
  });

  describe('empty state', () => {
    const panels = [{ id: 'panel-1', title: 'Overview panel' }];

    const emptyStateSlotStub = {
      props: ['config'],
      template: '<div><slot name="filters" /><slot name="empty-state" /></div>',
    };

    const dashboardLoaderSlotStub = stubComponent(DashboardLoader, {
      data() {
        return { slotConfig: { panels } };
      },
      template: `
        <div>
          <slot name="dashboard" :config="slotConfig" :cell-height="undefined" :min-cell-height="undefined" />
        </div>
      `,
    });

    beforeEach(async () => {
      createComponent({
        stubs: {
          DashboardLoader: dashboardLoaderSlotStub,
          GlDashboardLayout: emptyStateSlotStub,
        },
      });
      await waitForPromises();
    });

    it('does not render before the scope picker is ready', () => {
      expect(findEmptyState().exists()).toBe(false);
    });

    describe('once the scope picker is ready', () => {
      beforeEach(async () => {
        findDashboardFilters().vm.$emit('ready');
        await nextTick();
      });

      describe('when no group or project is selected', () => {
        it('renders', () => {
          expect(findEmptyState().props('title')).toBe('Select a group or project');
        });
      });

      describe('when the scope picker has no qualifying group to offer', () => {
        beforeEach(async () => {
          findDashboardFilters().vm.$emit('no-qualifying-groups');
          await nextTick();
        });

        it('explains why, in place of asking for a group or project', () => {
          expect(findEmptyState().props()).toMatchObject({
            title: 'No groups available',
            description:
              'This dashboard needs a group where GitLab Duo Agent Platform is turned on and you can view AI analytics.',
          });
        });
      });

      describe('when the selected group is cleared', () => {
        beforeEach(async () => {
          await selectGroup();
          await clearScope();
        });

        it('returns to the empty state', () => {
          expect(findEmptyState().exists()).toBe(true);
          expect(findDashboardLayout().props('config').panels).toEqual([]);
        });
      });

      describe('when the filters are reset', () => {
        beforeEach(async () => {
          await selectGroup();
          findResetButton().vm.$emit('click');
          await waitForPromises();
        });

        it('does not render until the remounted scope picker is ready', () => {
          expect(findEmptyState().exists()).toBe(false);
          expect(findDashboardLayout().props('config').panels).toEqual([]);
        });

        it('returns to the empty state once the remounted scope picker is ready', async () => {
          findDashboardFilters().vm.$emit('ready');
          await nextTick();

          expect(findEmptyState().exists()).toBe(true);
        });
      });
    });

    it('withholds the panels from the layout', () => {
      expect(findDashboardLayout().props('config').panels).toEqual([]);
    });

    describe('once a group is selected', () => {
      beforeEach(() => selectGroup());

      it('hides the empty state', () => {
        expect(findEmptyState().exists()).toBe(false);
      });

      it('passes the panels to the layout', () => {
        expect(findDashboardLayout().props('config').panels).toEqual(panels);
      });
    });

    describe('once a project is selected', () => {
      beforeEach(() => selectScope(mockProject));

      it('hides the empty state', () => {
        expect(findEmptyState().exists()).toBe(false);
      });

      it('passes the panels to the layout', () => {
        expect(findDashboardLayout().props('config').panels).toEqual(panels);
      });
    });
  });

  describe('switching views', () => {
    const gridPanel = (id) => ({ id, title: id, gridAttributes: { width: 6, height: 2 } });
    const configWithViews = {
      panels: [],
      views: [
        { title: 'Overview', panels: [gridPanel('panel-1')] },
        { title: 'Details', panels: [gridPanel('panel-2')] },
      ],
    };

    const findGrid = () => wrapper.findComponent({ name: 'GlGridLayout' });
    const switchView = async () => {
      findViewsTabs().vm.$emit('input', 1);
      await waitForPromises();
    };

    beforeEach(async () => {
      await createWithFilters(filtersLoaderStubFor(configWithViews), {
        stubs: { GlDashboardLayout },
      });
      await selectGroup();
    });

    it('does not re-render the filters', async () => {
      const filterBarBefore = findDashboardFilters().element;

      await switchView();

      expect(findDashboardFilters().element).toBe(filterBarBefore);
    });

    it('re-renders the dashboard content', async () => {
      const gridBefore = findGrid().element;

      await switchView();

      expect(findGrid().element).not.toBe(gridBefore);
    });
  });

  describe('panel footers', () => {
    const footer = { dashboardViewLink: { text: 'View details', view: 1 } };

    // Renders the filters slot for selectGroup and the first panel, so the footer
    // config can be asserted on the panel component.
    const footerLayoutStub = {
      props: ['config'],
      template: `
        <div>
          <slot name="filters" />
          <slot name="panel" v-if="config.panels.length" :panel="config.panels[0]" />
        </div>
      `,
    };

    const loaderStub = (config) =>
      stubComponent(DashboardLoader, {
        data() {
          return { slotConfig: config };
        },
        created() {
          this.$emit('loaded', { config: this.slotConfig });
        },
        template: `
          <div>
            <slot name="dashboard" :config="slotConfig" :cell-height="undefined" :min-cell-height="undefined" />
          </div>
        `,
      });

    const visualization = { slug: 'line_chart', type: 'LineChart' };
    const detailsPanel = { id: 'panel-2', title: 'Details panel', visualization };

    const configWith = (panelFooter) => ({
      panels: [],
      views: [
        {
          title: 'Overview',
          panels: [{ id: 'panel-1', title: 'Overview panel', visualization, footer: panelFooter }],
        },
        { title: 'Details', panels: [detailsPanel] },
      ],
    });

    const createWithFooter = async (panelFooter) => {
      createComponent({
        stubs: {
          DashboardLoader: loaderStub(configWith(panelFooter)),
          GlDashboardLayout: footerLayoutStub,
        },
      });

      await waitForPromises();
      await selectGroup();
    };

    const findPanel = () => wrapper.findComponent(AnalyticsDashboardPanel);

    it('forwards the footer config to the panel', async () => {
      await createWithFooter(footer);

      expect(findPanel().props('footer')).toEqual(footer);
    });

    describe.each`
      case                        | panelFooter
      ${'points past the views'}  | ${{ dashboardViewLink: { text: 'View details', view: 2 } }}
      ${'has a non-integer view'} | ${{ dashboardViewLink: { text: 'View details', view: 'Details' } }}
    `('when the footer $case', ({ panelFooter }) => {
      it('does not forward it to the panel', async () => {
        await createWithFooter(panelFooter);

        expect(findPanel().props('footer')).toBe(null);
      });
    });

    describe('when the panel emits select-dashboard-view', () => {
      beforeEach(async () => {
        await createWithFooter(footer);
        findPanel().vm.$emit('select-dashboard-view', 1);
        await waitForPromises();
      });

      it('switches the layout to that view', () => {
        expect(findDashboardLayout().props('config').panels).toEqual([detailsPanel]);
      });

      // GlTabs only writes the query param from its own click handler, so the page
      // has to keep the URL in step itself. `createWithFooter` selects a group first,
      // so the scope param it wrote has to survive the view change.
      it('updates the view query param', () => {
        expect(window.location.search).toBe('?scope=gitlab-org&view=1');
      });
    });
  });

  describe('dashboard panels', () => {
    beforeEach(async () => {
      createComponent({
        requestHandlers: mockResolvedQuery(mockDashboardWithPanelViewsResponse),
        stubs: { GlDashboardLayout: panelLayoutStub },
      });

      await waitForPromises();
      await selectGroup();
    });

    it('forwards the panel views config to the panel component', () => {
      expect(wrapper.findComponent(AnalyticsDashboardPanel).props()).toMatchObject({
        views: mockPanelWithViews.views,
        filters: { groups: ['gitlab-org'], projects: [] },
      });
    });
  });

  describe('panel heading levels', () => {
    const sectionEntry = {
      id: 'section',
      section: { title: 'Adoption tiers' },
      gridAttributes: { xPos: 0, yPos: 1, width: 12, height: 1 },
    };
    const panelEntry = {
      id: 'panel',
      title: 'Active users',
      visualization: { type: 'SingleStat' },
    };

    beforeEach(async () => {
      const views = [
        {
          title: 'Overview',
          panels: [
            { ...panelEntry, gridAttributes: { xPos: 0, yPos: 0, width: 4, height: 1 } },
            sectionEntry,
          ],
        },
        {
          title: 'Details',
          panels: [
            { ...panelEntry, gridAttributes: { xPos: 0, yPos: 2, width: 4, height: 1 } },
            sectionEntry,
          ],
        },
        {
          title: 'Auto-positioned panel',
          panels: [{ ...panelEntry, gridAttributes: { width: 4, height: 1 } }, sectionEntry],
        },
      ];

      await createWithFilters(filtersLoaderStubFor({ views }), {
        stubs: { GlDashboardLayout: panelLayoutStub },
      });
      await selectGroup();
    });

    it('provides a page-level heading', () => {
      expect(wrapper.find('h1').text()).toBe('GitLab Intelligence');
    });

    it('uses a level 3 heading before the first section', () => {
      expect(wrapper.findComponent(AnalyticsDashboardPanel).props('titleTag')).toBe('h3');
    });

    describe('when the selected view places the panel under a section', () => {
      beforeEach(async () => {
        findViewsTabs().vm.$emit('input', 1);
        await waitForPromises();
      });

      it('uses a level 4 heading', () => {
        expect(wrapper.findComponent(AnalyticsDashboardPanel).props('titleTag')).toBe('h4');
      });
    });

    describe('when the grid places an auto-positioned panel after a section', () => {
      beforeEach(async () => {
        findViewsTabs().vm.$emit('input', 2);
        await waitForPromises();
      });

      it('uses a level 4 heading', () => {
        expect(wrapper.findComponent(AnalyticsDashboardPanel).props('titleTag')).toBe('h4');
      });
    });
  });

  describe('panel load priority', () => {
    // The first configured panel sits below the second, so its priority proves the order
    // comes from the grid position rather than the config order.
    const below = {
      ...mockPanelWithViews,
      title: 'Below',
      gridAttributes: { xPos: 0, yPos: 1, width: 3, height: 1 },
    };
    const top = {
      ...mockPanelWithViews,
      title: 'Top',
      gridAttributes: { xPos: 0, yPos: 0, width: 3, height: 1 },
    };

    beforeEach(async () => {
      createComponent({
        requestHandlers: mockResolvedQuery({
          customDashboard: {
            ...mockCustomDashboard,
            config: { ...mockCustomDashboard.config, panels: [below, top] },
          },
        }),
        stubs: { GlDashboardLayout: panelLayoutStub },
      });

      await waitForPromises();
      await selectGroup();
    });

    it('passes each panel its reading-order priority', () => {
      const panel = wrapper.findComponent(AnalyticsDashboardPanel);

      expect(panel.props('title')).toBe('Below');
      expect(panel.props('loadPriority')).toBe(1);
    });
  });

  describe('when the scope picker reports an error', () => {
    const error = new Error('oh no');

    beforeEach(async () => {
      await createWithFilters();
      findDashboardFilters().vm.$emit('error', error);
      await waitForPromises();
    });

    // The picker reports to Sentry itself, so this only has to reach the user. captureError is
    // off to avoid reporting the same failure twice.
    it('tells the user, rather than failing silently', () => {
      expect(createAlert).toHaveBeenCalledWith({
        message: 'Failed to load groups and projects. Please try again.',
        error,
        captureError: false,
      });
    });

    describe('when the page is torn down', () => {
      let dismiss;

      beforeEach(() => {
        dismiss = jest.fn();
        createAlert.mockReturnValue({ dismiss });
        findDashboardFilters().vm.$emit('error', error);
        wrapper.destroy();
      });

      // The flash container outlives this page, so an undismissed alert would follow the user to
      // the next dashboard.
      it('dismisses the alert', () => {
        expect(dismiss).toHaveBeenCalled();
      });
    });

    describe('when a second error arrives', () => {
      let dismiss;

      beforeEach(async () => {
        dismiss = jest.fn();
        createAlert.mockReturnValue({ dismiss });
        findDashboardFilters().vm.$emit('error', error);
        await waitForPromises();
        findDashboardFilters().vm.$emit('error', error);
      });

      // createAlert only detaches the element of the alert it replaces, so an undismissed
      // predecessor stays mounted with no handle left to reach it by.
      it('dismisses the previous alert', () => {
        expect(dismiss).toHaveBeenCalledTimes(1);
      });
    });
  });

  // Panels read the namespace from injection rather than props, so what the picker emits has to
  // end up here intact or they query nothing and spin.
  describe('what a panel is given for the selected scope', () => {
    const probe = {
      inject: ['namespaceFullPath', 'namespaceId', 'isProject'],
      template: '<div />',
    };

    const findProbe = () => wrapper.findComponent(probe);
    // Injected computed refs arrive unwrapped, so these read as plain values.
    const injected = () => {
      const { namespaceFullPath, namespaceId, isProject } = findProbe().vm;

      return { namespaceFullPath, namespaceId, isProject };
    };

    beforeEach(async () => {
      createComponent({
        requestHandlers: mockResolvedQuery(mockDashboardWithPanelViewsResponse),
        stubs: { GlDashboardLayout: panelLayoutStub, AnalyticsDashboardPanel: probe },
      });
      await waitForPromises();
    });

    it('hands a selected group straight through', async () => {
      await selectScope(mockGroup);

      expect(injected()).toEqual({
        namespaceFullPath: mockGroup.fullPath,
        namespaceId: mockGroup.id,
        isProject: false,
      });
    });

    it('hands a selected project through, marked as a project', async () => {
      await selectScope(mockProject);

      expect(injected()).toEqual({
        namespaceFullPath: mockProject.fullPath,
        namespaceId: mockProject.id,
        isProject: true,
      });
    });

    it('replaces a group with a project rather than keeping both', async () => {
      await selectScope(mockGroup);
      await selectScope(mockProject);

      expect(injected()).toMatchObject({
        namespaceFullPath: mockProject.fullPath,
        isProject: true,
      });
    });

    it('replaces a project with a group, clearing isProject', async () => {
      await selectScope(mockProject);
      await selectScope(mockGroup);

      expect(injected()).toMatchObject({
        namespaceFullPath: mockGroup.fullPath,
        isProject: false,
      });
    });

    // These values take a single namespace, so a multi-pick selection is narrowed to one of
    // them -- which one is not a promise. Panels that cover the whole scope read the path lists
    // off `filters` instead.
    describe('when several namespaces are selected', () => {
      beforeEach(() => selectScope(mockGroup, mockProject));

      it('narrows them to one namespace rather than none', () => {
        const { namespaceFullPath, namespaceId } = injected();

        expect([mockGroup.fullPath, mockProject.fullPath]).toContain(namespaceFullPath);
        expect([mockGroup.id, mockProject.id]).toContain(namespaceId);
      });
    });
  });

  describe('section entries', () => {
    const section = { title: 'Adoption tiers', description: 'How engagement is distributed' };
    const sectionPanel = {
      section,
      gridAttributes: { xPos: 0, yPos: 0, width: 12, height: 1 },
    };

    const loaderStub = (panels) =>
      stubComponent(DashboardLoader, {
        data() {
          return { slotConfig: { panels } };
        },
        created() {
          this.$emit('loaded', { config: this.slotConfig });
        },
        template: `
          <div>
            <slot name="dashboard" :config="slotConfig" :cell-height="undefined" :min-cell-height="undefined" />
          </div>
        `,
      });

    const createWithPanels = async (panels) => {
      createComponent({
        stubs: { DashboardLoader: loaderStub(panels), GlDashboardLayout: panelLayoutStub },
      });
      await waitForPromises();
      await selectGroup();
    };

    it('renders a section header for a section entry', async () => {
      await createWithPanels([sectionPanel]);

      expect(wrapper.findComponent(SectionHeader).props()).toMatchObject({
        title: section.title,
        description: section.description,
        tooltip: {},
      });
    });

    it('does not render an analytics panel for a section entry', async () => {
      await createWithPanels([sectionPanel]);

      expect(wrapper.findComponent(AnalyticsDashboardPanel).exists()).toBe(false);
    });

    it('renders an analytics panel for a normal entry', async () => {
      await createWithPanels([
        {
          title: 'Panel',
          visualization: { type: 'SingleStat' },
          gridAttributes: { xPos: 0, yPos: 0, width: 4, height: 1 },
        },
      ]);

      expect(wrapper.findComponent(SectionHeader).exists()).toBe(false);
      expect(wrapper.findComponent(AnalyticsDashboardPanel).exists()).toBe(true);
    });
  });
  describe('dashboard theme', () => {
    const themeClasses = () =>
      [...document.body.classList].filter((name) => name.startsWith('dashboard-theme-'));

    const loadDashboard = async ({ theme, glFeatures = {}, routeParams }) => {
      createComponent({ glFeatures, routeParams });
      await waitForPromises();
      findDashboardLoader().vm.$emit('loaded', {
        config: { ...mockCustomDashboard.config, theme },
      });
      await nextTick();
    };

    describe('when the flag is on', () => {
      beforeEach(async () => {
        await loadDashboard({ theme: 'modern', glFeatures: { analyticsDashboardThemes: true } });
      });

      it('uses the theme the dashboard names', () => {
        expect(themeClasses()).toEqual(['dashboard-theme-modern']);
      });
    });

    describe('when the flag is off', () => {
      beforeEach(async () => {
        await loadDashboard({ theme: 'modern' });
      });

      it('stays classic', () => {
        expect(themeClasses()).toEqual([]);
      });
    });

    describe('when the dashboard names no theme', () => {
      beforeEach(async () => {
        await loadDashboard({ theme: undefined, glFeatures: { analyticsDashboardThemes: true } });
      });

      it('stays classic', () => {
        expect(themeClasses()).toEqual([]);
      });
    });

    it('removes the theme from the page after the dashboard is left', async () => {
      await loadDashboard({ theme: 'modern', glFeatures: { analyticsDashboardThemes: true } });

      expect(themeClasses()).toEqual(['dashboard-theme-modern']);

      wrapper.destroy();

      expect(themeClasses()).toEqual([]);
    });

    describe('when switching to another dashboard', () => {
      let routeParams;

      beforeEach(async () => {
        routeParams = reactive({ slug: 'dap_impact' });
        await loadDashboard({
          theme: 'modern',
          glFeatures: { analyticsDashboardThemes: true },
          routeParams,
        });
      });

      it('drops the previous theme', async () => {
        expect(themeClasses()).toEqual(['dashboard-theme-modern']);

        routeParams.slug = 'duo_and_sdlc_trends';
        await nextTick();

        expect(themeClasses()).toEqual([]);
      });
    });

    describe('header', () => {
      // Like GlDashboardLayout: renders the description slot, or its own plain description.
      const headerLayoutStub = {
        props: ['config'],
        template: `
          <div>
            <slot name="description"><p data-testid="description">{{ config.description }}</p></slot>
            <slot name="filters" />
          </div>`,
      };
      const findDescription = () => wrapper.findByTestId('description');

      const loadHeader = ({ theme, glFeatures = {} }) =>
        createWithFilters(
          filtersLoaderStubFor({
            title: 'DAP Impact',
            description: 'See what your AI spend produced.',
            theme,
            panels: [],
            views: [
              { title: 'Overview', panels: [] },
              { title: 'Adoption', panels: [] },
            ],
          }),
          { stubs: { GlDashboardLayout: headerLayoutStub }, glFeatures },
        );

      it('quiets the description and turns the view tabs into a track in a theme', async () => {
        await loadHeader({ theme: 'modern', glFeatures: { analyticsDashboardThemes: true } });

        expect(findDescription().classes()).toContain('gl-text-subtle');
        expect(findViewsTabs().classes()).toContain('explore-dashboard-pill-tabs');
        expect(Object.values(findViewsTabs().props('navClass'))).toEqual([true]);
        findViewTabs().wrappers.forEach((tab) => {
          const [[classes, applied]] = Object.entries(tab.props('titleLinkClass'));

          expect(classes).toContain('explore-dashboard-pill-tab');
          expect(applied).toBe(true);
        });
      });

      describe('when the dashboard has no theme', () => {
        beforeEach(async () => {
          await loadHeader({ theme: 'modern' });
        });

        it('keeps the classic header', () => {
          expect(findDescription().classes()).not.toContain('gl-text-subtle');
          expect(findViewsTabs().classes()).not.toContain('explore-dashboard-pill-tabs');
          expect(Object.values(findViewsTabs().props('navClass'))).toEqual([false]);
          findViewTabs().wrappers.forEach((tab) => {
            expect(Object.values(tab.props('titleLinkClass'))).toEqual([false]);
          });
        });
      });
    });

    describe('reset button', () => {
      it.each`
        scenario                                        | theme        | glFeatures                            | category
        ${'drops the border on a themed dashboard'}     | ${'modern'}  | ${{ analyticsDashboardThemes: true }} | ${'tertiary'}
        ${'keeps the border when the flag is off'}      | ${'modern'}  | ${{}}                                 | ${'secondary'}
        ${'keeps the border without a dashboard theme'} | ${undefined} | ${{ analyticsDashboardThemes: true }} | ${'secondary'}
      `('$scenario', async ({ theme, glFeatures, category }) => {
        await createWithFilters(filtersLoaderStubFor({ panels: [], theme }), { glFeatures });

        expect(findResetButton().props('category')).toBe(category);
      });
    });
  });

  describe('usage tracking', () => {
    const FILTER_TRACKING_DEBOUNCE_MS = 1000;

    // The shared lodash mock runs debounce synchronously unless it is given a timeout.
    beforeEach(() => {
      global.JEST_DEBOUNCE_THROTTLE_TIMEOUT = FILTER_TRACKING_DEBOUNCE_MS;
    });

    afterEach(() => {
      global.JEST_DEBOUNCE_THROTTLE_TIMEOUT = undefined;
    });

    const configWithViews = {
      panels: [],
      views: [
        { title: 'Overview', panels: [] },
        { title: 'Work', panels: [] },
      ],
    };

    const switchView = async (index) => {
      findViewsTabs().vm.$emit('input', index);
      await waitForPromises();
    };

    const createTracked = (routeParams = { slug: 'dap_impact' }) =>
      createWithFilters(filtersLoaderStubFor(configWithViews), { routeParams });

    const unitGid = (id) => `gid://gitlab/Workforce::Unit/${id}`;
    const trackedProperties = (call = trackDashboardEvent.mock.calls.length - 1) =>
      trackDashboardEvent.mock.calls[call][2];

    describe('when the scope is first set', () => {
      beforeEach(async () => {
        await createTracked();
        await selectScope(mockGroup, mockProject);
      });

      it('tracks a view for every selected group and project', () => {
        expect(trackDashboardEvent.mock.calls).toEqual([
          [
            EVENT_VIEW_DASHBOARD,
            [mockGroup, mockProject],
            expect.objectContaining({
              label: 'dap_impact',
              property: 'Overview',
              trigger: 'scope',
              workforce_unit_count: 0,
            }),
          ],
        ]);
      });

      describe('when the user switches views', () => {
        beforeEach(async () => {
          await switchView(1);
        });

        it('tracks a view of the new view', () => {
          expect(trackDashboardEvent).toHaveBeenLastCalledWith(
            EVENT_VIEW_DASHBOARD,
            [mockGroup, mockProject],
            expect.objectContaining({ property: 'Work', trigger: 'view' }),
          );
        });
      });

      describe('when the user changes the scope', () => {
        beforeEach(async () => {
          await selectScope(mockProject);
        });

        it('tracks a view of the new scope', () => {
          expect(trackDashboardEvent).toHaveBeenLastCalledWith(
            EVENT_VIEW_DASHBOARD,
            [mockProject],
            expect.objectContaining({ property: 'Overview', trigger: 'scope' }),
          );
        });
      });

      describe('date range changes', () => {
        const range = {
          dateRangeOption: 'custom',
          startDate: new Date(2026, 0, 1),
          endDate: new Date(2026, 0, 30),
        };

        it('tracks nothing until the changes stop', async () => {
          await selectDateRange(range);
          jest.advanceTimersByTime(FILTER_TRACKING_DEBOUNCE_MS - 1);

          expect(trackDashboardEvent).toHaveBeenCalledTimes(1);
        });

        it('tracks the final range once with the number of days', async () => {
          await selectDateRange({ ...range, endDate: new Date(2026, 0, 10) });
          await selectDateRange(range);
          jest.advanceTimersByTime(FILTER_TRACKING_DEBOUNCE_MS);

          expect(trackDashboardEvent).toHaveBeenCalledTimes(2);
          expect(trackDashboardEvent).toHaveBeenLastCalledWith(
            EVENT_VIEW_DASHBOARD,
            [mockGroup, mockProject],
            expect.objectContaining({ trigger: 'date_range', date_range_days: 30 }),
          );
        });

        it('sends no day count while the range has no dates', async () => {
          await selectDateRange({ dateRangeOption: '90d' });
          jest.advanceTimersByTime(FILTER_TRACKING_DEBOUNCE_MS);

          expect(trackedProperties().date_range_days).toBeUndefined();
        });

        describe('when a scope change already reports the new range', () => {
          beforeEach(async () => {
            await selectDateRange(range);
            await selectScope(mockProject);
            jest.advanceTimersByTime(FILTER_TRACKING_DEBOUNCE_MS);
          });

          it('drops a pending change', () => {
            expect(trackDashboardEvent).toHaveBeenCalledTimes(2);
            expect(trackedProperties()).toMatchObject({ trigger: 'scope', date_range_days: 30 });
          });
        });

        describe('when a view switch already reports the new range', () => {
          beforeEach(async () => {
            await selectDateRange(range);
            await switchView(1);
            jest.advanceTimersByTime(FILTER_TRACKING_DEBOUNCE_MS);
          });

          it('drops a pending change', () => {
            expect(trackDashboardEvent).toHaveBeenCalledTimes(2);
            expect(trackedProperties()).toMatchObject({ trigger: 'view', date_range_days: 30 });
          });
        });

        describe('when the page is destroyed', () => {
          beforeEach(async () => {
            await selectDateRange(range);
            wrapper.destroy();
            jest.advanceTimersByTime(FILTER_TRACKING_DEBOUNCE_MS);
          });

          it('drops a pending change', () => {
            expect(trackDashboardEvent).toHaveBeenCalledTimes(1);
          });
        });
      });
    });

    describe('workforce unit changes', () => {
      const unitConfig = { ...configWithViews, filters: { workforceUnit: { enabled: true } } };
      const emitUnits = async (ids) => {
        findDashboardFilters().vm.$emit(
          'set-workforce-units',
          ids.map((id) => unitGid(id)),
        );
        await waitForPromises();
      };

      describe('with the filter enabled', () => {
        beforeEach(async () => {
          await createWithFilters(filtersLoaderStubFor(unitConfig), {
            routeParams: { slug: 'dap_impact' },
          });
          findDashboardFilters().vm.$emit('workforce-units-ready', true);
          await selectGroup();
        });

        it('sends one event with the count as soon as the units are picked', async () => {
          await emitUnits([7, 9, 11]);

          expect(trackDashboardEvent).toHaveBeenCalledTimes(2);
          expect(trackedProperties()).toMatchObject({
            trigger: 'workforce_unit',
            workforce_unit_count: 3,
          });
        });

        describe('when the page is destroyed right after the pick', () => {
          beforeEach(async () => {
            await emitUnits([7]);
            wrapper.destroy();
            jest.advanceTimersByTime(FILTER_TRACKING_DEBOUNCE_MS);
          });

          it('still sends the event', () => {
            expect(trackDashboardEvent).toHaveBeenCalledTimes(2);
          });
        });

        it('sends no unit IDs', async () => {
          await emitUnits([7, 9]);

          expect(JSON.stringify(trackedProperties())).not.toContain('Workforce');
        });

        describe('when a stale selection is dropped for a user without a hierarchy', () => {
          beforeEach(async () => {
            await emitUnits([7]);
            jest.advanceTimersByTime(FILTER_TRACKING_DEBOUNCE_MS);
            trackDashboardEvent.mockClear();
            findDashboardFilters().vm.$emit('workforce-units-ready', false);
            jest.advanceTimersByTime(FILTER_TRACKING_DEBOUNCE_MS);
          });

          it('tracks nothing', () => {
            expect(trackDashboardEvent).not.toHaveBeenCalled();
          });
        });

        describe('when selected units the user cannot list are dropped', () => {
          beforeEach(async () => {
            await emitUnits([7, 9]);
            jest.advanceTimersByTime(FILTER_TRACKING_DEBOUNCE_MS);
            trackDashboardEvent.mockClear();
            findDashboardFilters().vm.$emit('workforce-units-ready', true, [{ id: unitGid(7) }]);
            jest.advanceTimersByTime(FILTER_TRACKING_DEBOUNCE_MS);
          });

          it('tracks nothing', () => {
            expect(trackDashboardEvent).not.toHaveBeenCalled();
          });

          it('counts only the listed units on the next scope event', async () => {
            await selectScope(mockProject);

            expect(trackedProperties()).toMatchObject({ workforce_unit_count: 1 });
          });
        });

        it('sends a count of 0 once the units are cleared', async () => {
          await emitUnits([]);

          expect(trackedProperties()).toMatchObject({ workforce_unit_count: 0 });
        });
      });

      describe('when the dashboard has no workforce unit filter', () => {
        beforeEach(async () => {
          await createTracked();
          await selectGroup();
          await emitUnits([7]);
        });

        it('counts 0', () => {
          expect(trackedProperties()).toMatchObject({
            trigger: 'workforce_unit',
            workforce_unit_count: 0,
          });
        });
      });

      it('tracks nothing until a scope is selected', async () => {
        await createTracked();
        await emitUnits([7]);

        expect(trackDashboardEvent).not.toHaveBeenCalled();
      });

      describe('on a link that names workforce units', () => {
        beforeEach(async () => {
          setWindowLocation('?workforce_units=7,9');
          await createWithFilters(filtersLoaderStubFor(unitConfig), {
            routeParams: { slug: 'dap_impact' },
          });
          await selectGroup();
        });

        afterEach(() => setWindowLocation(TEST_HOST));

        it('waits for the unit filter before sending the scope event', () => {
          expect(trackDashboardEvent).not.toHaveBeenCalled();
        });

        it('sends the scope event with the loaded count once the filter reports', () => {
          findDashboardFilters().vm.$emit('workforce-units-ready', true, [
            { id: unitGid(7) },
            { id: unitGid(9) },
          ]);

          expect(trackDashboardEvent).toHaveBeenCalledTimes(1);
          expect(trackedProperties()).toMatchObject({ trigger: 'scope', workforce_unit_count: 2 });
        });

        it('counts only the units that survive the load', () => {
          findDashboardFilters().vm.$emit('workforce-units-ready', true, [{ id: unitGid(7) }]);

          expect(trackedProperties()).toMatchObject({ trigger: 'scope', workforce_unit_count: 1 });
        });

        describe('when the scope changes while waiting', () => {
          beforeEach(async () => {
            await selectScope(mockProject);
            findDashboardFilters().vm.$emit('workforce-units-ready', true, [{ id: unitGid(7) }]);
          });

          it('sends the scope event once', () => {
            expect(trackDashboardEvent).toHaveBeenCalledTimes(1);
          });
        });

        describe('when the units fail to load', () => {
          it('sends the scope event with a count of 0', () => {
            findDashboardFilters().vm.$emit('workforce-units-error', new Error('failed'));

            expect(trackedProperties()).toMatchObject({
              trigger: 'scope',
              workforce_unit_count: 0,
            });
          });
        });

        describe('when the date range or view changes while waiting', () => {
          const range = {
            dateRangeOption: 'custom',
            startDate: new Date(2026, 0, 1),
            endDate: new Date(2026, 0, 30),
          };
          const unitsReady = () =>
            findDashboardFilters().vm.$emit('workforce-units-ready', true, [
              { id: unitGid(7) },
              { id: unitGid(9) },
            ]);

          it('holds a date range event and sends it with the loaded count', async () => {
            await selectDateRange(range);
            jest.advanceTimersByTime(FILTER_TRACKING_DEBOUNCE_MS);

            expect(trackDashboardEvent).not.toHaveBeenCalled();

            unitsReady();

            expect(trackedProperties()).toMatchObject({ workforce_unit_count: 2 });
          });

          it('holds a view event and sends it with the loaded count', async () => {
            await switchView(1);

            expect(trackDashboardEvent).not.toHaveBeenCalled();

            unitsReady();

            expect(trackedProperties()).toMatchObject({ workforce_unit_count: 2 });
          });

          it('folds the change into the one scope event', async () => {
            await selectDateRange(range);
            await switchView(1);
            jest.advanceTimersByTime(FILTER_TRACKING_DEBOUNCE_MS);
            unitsReady();

            expect(trackDashboardEvent).toHaveBeenCalledTimes(1);
            expect(trackedProperties()).toMatchObject({
              trigger: 'scope',
              property: 'Work',
              workforce_unit_count: 2,
              date_range_days: 30,
            });
          });
        });

        describe('when the scope is cleared before the filter reports', () => {
          beforeEach(async () => {
            await clearScope();
            findDashboardFilters().vm.$emit('workforce-units-ready', true, [{ id: unitGid(7) }]);
          });

          it('sends nothing', () => {
            expect(trackDashboardEvent).not.toHaveBeenCalled();
          });
        });
      });
    });

    describe('when the organization is selected', () => {
      beforeEach(async () => {
        await createTracked();
        await selectScope(mockOrganization);
      });

      it('tracks a view of the organization', () => {
        expect(trackOrganizationDashboardEvent.mock.calls).toEqual([
          [
            EVENT_VIEW_DASHBOARD_BY_ORGANIZATION,
            expect.objectContaining({
              label: 'dap_impact',
              property: 'Overview',
              trigger: 'scope',
            }),
          ],
        ]);
      });

      describe('when the user switches views', () => {
        beforeEach(async () => {
          await switchView(1);
        });

        it('tracks a view of the new view', () => {
          expect(trackOrganizationDashboardEvent).toHaveBeenLastCalledWith(
            EVENT_VIEW_DASHBOARD_BY_ORGANIZATION,
            expect.objectContaining({ label: 'dap_impact', property: 'Work', trigger: 'view' }),
          );
        });
      });

      it('tracks the namespace event once the user picks a group instead', async () => {
        await selectGroup();

        expect(trackDashboardEvent).toHaveBeenCalledWith(
          EVENT_VIEW_DASHBOARD,
          [mockGroup],
          expect.anything(),
        );
        expect(trackOrganizationDashboardEvent).toHaveBeenCalledTimes(1);
      });
    });

    it('leaves the ID and view title of custom dashboards out', async () => {
      await createTracked({ slug: '3' });
      await selectGroup();

      expect(trackDashboardEvent.mock.calls[0][2]).toMatchObject({ label: 'custom', property: '' });
    });

    it('tracks nothing until a scope is selected', async () => {
      await createTracked();
      await switchView(1);

      expect(trackDashboardEvent).not.toHaveBeenCalled();
    });
  });

  describe('load performance', () => {
    const glqlPanel = (title) => ({ title, visualization: { type: 'Glql', slug: title } });
    const configFor = (overviewPanels) => ({
      panels: [],
      views: [
        { title: 'Overview', panels: overviewPanels },
        { title: 'Details', panels: [glqlPanel('details')] },
      ],
    });
    const config = configFor([
      glqlPanel('first'),
      glqlPanel('second'),
      { title: 'Chart', visualization: { type: 'LineChart', slug: 'chart' } },
      { section: { title: 'Section' } },
    ]);

    const findTimer = (index = 0) => PanelsInViewTimer.mock.instances[index];
    const findPanelLoad = () => wrapper.findComponent(AnalyticsDashboardPanel).vm.glqlPanelLoad;

    const createWithConfig = (dashboardConfig = config, slug = 'dap_impact') =>
      createWithFilters(filtersLoaderStubFor(dashboardConfig), {
        routeParams: { slug },
        stubs: {
          GlDashboardLayout: panelLayoutStub,
          AnalyticsDashboardPanel: stubComponent(AnalyticsDashboardPanel, {
            inject: ['glqlPanelLoad'],
          }),
        },
      });

    it('does not time anything before a scope is set', async () => {
      await createWithConfig();

      expect(markLoadStep).not.toHaveBeenCalled();
      expect(PanelsInViewTimer).not.toHaveBeenCalled();
    });

    it.each(['duo_and_sdlc_trends', '3'])(
      'does not time the %s dashboard, which is not on the list',
      async (slug) => {
        await createWithConfig(config, slug);
        await selectGroup();

        expect(markLoadStep).not.toHaveBeenCalled();
        expect(PanelsInViewTimer).not.toHaveBeenCalled();
      },
    );

    it('does not time a view without GLQL panels', async () => {
      await createWithConfig(configFor([{ title: 'Chart', visualization: { type: 'LineChart' } }]));
      await selectGroup();

      expect(markLoadStep).not.toHaveBeenCalled();
      expect(PanelsInViewTimer).not.toHaveBeenCalled();
    });

    describe('when a scope is set', () => {
      beforeEach(async () => {
        await createWithConfig();
        await selectGroup();
      });

      it('marks the scope being set', () => {
        expect(markLoadStep).toHaveBeenCalledWith({ mark: EXPLORE_DASHBOARD_MARK_SCOPE_SET });
      });

      it("waits for the active view's GLQL panels", () => {
        expect(PanelsInViewTimer).toHaveBeenCalledWith({
          expectedPanels: 2,
          onDone: expect.any(Function),
        });
      });

      it('passes panel loads on to the timer', () => {
        const el = document.createElement('div');

        findPanelLoad().register(el);
        findPanelLoad().settle(el);

        expect(findTimer().register).toHaveBeenCalledWith(el);
        expect(findTimer().settle).toHaveBeenCalledWith(el);
      });

      it('measures from the scope being set once the panels in view have loaded', () => {
        PanelsInViewTimer.mock.calls[0][0].onDone();

        expect(markLoadStep).toHaveBeenLastCalledWith({
          mark: EXPLORE_DASHBOARD_MARK_PANELS_IN_VIEW_LOADED,
          measure: EXPLORE_DASHBOARD_MEASURE_PANELS_IN_VIEW,
          start: EXPLORE_DASHBOARD_MARK_SCOPE_SET,
        });
      });

      describe('when the scope changes', () => {
        beforeEach(async () => {
          await selectScope(mockOtherGroup);
        });

        it('starts over', () => {
          expect(findTimer(0).cancel).toHaveBeenCalled();
          expect(PanelsInViewTimer).toHaveBeenCalledTimes(2);
        });
      });

      describe.each`
        change                 | act
        ${'the view switches'} | ${() => findViewsTabs().vm.$emit('input', 1)}
        ${'the scope clears'}  | ${() => clearScope()}
        ${'the filters reset'} | ${() => findResetButton().vm.$emit('click')}
        ${'the date range changes'} | ${() =>
          selectDateRange({
            dateRangeOption: '90d',
            startDate: new Date('2020-04-07T00:00:00.000Z'),
            endDate: new Date('2020-07-06T00:00:00.000Z'),
          })}
      `('when $change', ({ act }) => {
        beforeEach(async () => {
          await act();
          await waitForPromises();
        });

        it('stops timing', () => {
          expect(findTimer().cancel).toHaveBeenCalled();
          expect(PanelsInViewTimer).toHaveBeenCalledTimes(1);
        });
      });
    });

    describe('with workforce units in the URL', () => {
      const unitsConfig = { ...config, filters: { workforceUnit: { enabled: true } } };

      afterEach(() => setWindowLocation(TEST_HOST));

      beforeEach(async () => {
        setWindowLocation('?workforce_units=74');
        await createWithConfig(unitsConfig);
        await selectGroup();
      });

      it('does not time while the panels are held back', () => {
        expect(PanelsInViewTimer).not.toHaveBeenCalled();
      });

      it('times from the panels being released once the picker reports', async () => {
        findDashboardFilters().vm.$emit('workforce-units-ready', true, [
          { id: 'gid://gitlab/Workforce::Unit/74' },
        ]);
        await waitForPromises();

        expect(PanelsInViewTimer).toHaveBeenCalledTimes(1);
        expect(PanelsInViewTimer).toHaveBeenCalledWith({
          expectedPanels: 2,
          onDone: expect.any(Function),
        });
      });

      describe('when the units fail to load', () => {
        it('times from the panels being released', async () => {
          findDashboardFilters().vm.$emit('workforce-units-error', new Error('boom'));
          await waitForPromises();

          expect(PanelsInViewTimer).toHaveBeenCalledTimes(1);
        });
      });
    });

    describe('when the picker reports with nothing held back', () => {
      beforeEach(async () => {
        await createWithConfig({ ...config, filters: { workforceUnit: { enabled: true } } });
        await selectGroup();
        findDashboardFilters().vm.$emit('workforce-units-ready', true, []);
        await waitForPromises();
      });

      it('does not restart the timer', () => {
        expect(PanelsInViewTimer).toHaveBeenCalledTimes(1);
      });
    });
  });
});

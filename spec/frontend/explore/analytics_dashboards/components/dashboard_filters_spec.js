import { GlFormGroup } from '@gitlab/ui';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import DashboardFilters from '~/explore/analytics_dashboards/components/dashboard_filters.vue';
import FilteredSearchFilter from '~/explore/analytics_dashboards/components/filtered_search_filter.vue';
import {
  CHART_STYLER_INJECTION_KEY,
  CHART_STYLE_MODERN,
  createStyler,
} from '~/explore/analytics_dashboards/components/visualizations/chart_styles';

// Only resolved by the test that does not stub the filter, to simulate a failed chunk load.
jest.mock('ee_component/explore/analytics_dashboards/components/workforce_unit_filter.vue', () => {
  throw new Error('chunk failed');
});

describe('DashboardFilters', () => {
  let wrapper;

  const ScopePickerStub = {
    name: 'ScopePicker',
    props: {
      initialPaths: Array,
      multiSelect: Boolean,
      requirePermissions: Array,
      requireDuoAgentPlatform: Boolean,
      showOrganization: Boolean,
    },
    template: '<div />',
  };
  const DateRangeFilterStub = {
    name: 'DateRangeFilter',
    props: ['defaultOption', 'options', 'dateRangeLimit', 'startDate', 'endDate'],
    template: '<div />',
  };

  const WorkforceUnitFilterStub = {
    name: 'WorkforceUnitFilter',
    props: ['value', 'preloaded'],
    template: '<div />',
  };

  const createComponent = ({
    props = {},
    provide = {},
    stubs = { WorkforceUnitFilter: WorkforceUnitFilterStub },
    mountFn = shallowMountExtended,
  } = {}) => {
    wrapper = mountFn(DashboardFilters, {
      propsData: { ...props },
      provide,
      stubs: {
        GlFormGroup,
        ScopePicker: ScopePickerStub,
        DateRangeFilter: DateRangeFilterStub,
        ...stubs,
      },
    });
  };

  const findScopePicker = () => wrapper.findComponent(ScopePickerStub);
  const findWorkforceUnitFilter = () => wrapper.findComponent(WorkforceUnitFilterStub);
  const findDateRangeFilter = () => wrapper.findComponent(DateRangeFilterStub);
  const findFilteredSearch = () => wrapper.findComponent(FilteredSearchFilter);
  const findFiltersRow = () => wrapper.findByTestId('dashboard-filters-row');

  describe('workforce unit filter', () => {
    it('is hidden unless the dashboard enables it', () => {
      createComponent();

      expect(findWorkforceUnitFilter().exists()).toBe(false);
    });

    describe('when the dashboard disables it', () => {
      beforeEach(() => {
        createComponent({ props: { dashboardFilters: { workforceUnit: { enabled: false } } } });
      });

      it('is hidden', () => {
        expect(findWorkforceUnitFilter().exists()).toBe(false);
      });
    });

    describe('when the dashboard enables it', () => {
      const workforceUnits = ['gid://gitlab/Workforce::Unit/1'];

      beforeEach(() => {
        createComponent({
          props: { dashboardFilters: { workforceUnit: { enabled: true } }, workforceUnits },
        });
      });

      it('renders it with the current selection', () => {
        expect(findWorkforceUnitFilter().props('value')).toEqual(workforceUnits);
      });

      it('gives the filter the units a previous load listed', () => {
        const workforceUnitsLoaded = [{ id: 'gid://gitlab/Workforce::Unit/1' }];
        createComponent({
          props: {
            dashboardFilters: { workforceUnit: { enabled: true } },
            workforceUnitsLoaded,
          },
        });

        expect(findWorkforceUnitFilter().props('preloaded')).toEqual(workforceUnitsLoaded);
      });

      it('forwards a change as set-workforce-units', () => {
        const picked = ['gid://gitlab/Workforce::Unit/2'];
        findWorkforceUnitFilter().vm.$emit('input', picked);

        expect(wrapper.emitted('set-workforce-units')).toEqual([[picked]]);
      });

      it('forwards its availability as workforce-units-ready', () => {
        const units = [{ id: 'gid://gitlab/Workforce::Unit/1' }];
        findWorkforceUnitFilter().vm.$emit('ready', true, units);

        expect(wrapper.emitted('workforce-units-ready')).toEqual([
          [true, [{ id: 'gid://gitlab/Workforce::Unit/1' }]],
        ]);
        expect(wrapper.emitted('ready')).toBeUndefined();
      });

      it('forwards the units it listed as workforce-units-loaded', () => {
        const units = [{ id: 'gid://gitlab/Workforce::Unit/1' }];
        findWorkforceUnitFilter().vm.$emit('loaded', units);

        expect(wrapper.emitted('workforce-units-loaded')).toEqual([[units]]);
      });

      it('remounts it for a new key, so that it checks the selection again', async () => {
        const mounted = findWorkforceUnitFilter().vm;

        await wrapper.setProps({ workforceUnitFilterKey: 1 });

        expect(findWorkforceUnitFilter().vm).not.toBe(mounted);
      });

      it('forwards a load failure as workforce-units-error', () => {
        const error = new Error('boom');
        findWorkforceUnitFilter().vm.$emit('error', error, true);

        expect(wrapper.emitted('workforce-units-error')).toEqual([[error, true]]);
        expect(wrapper.emitted('error')).toBeUndefined();
      });
    });

    it('reports a failed chunk load as workforce-units-error', async () => {
      createComponent({
        props: { dashboardFilters: { workforceUnit: { enabled: true } } },
        stubs: {},
        mountFn: mountExtended,
      });
      await waitForPromises();

      expect(wrapper.emitted('workforce-units-error')).toEqual([[new Error('chunk failed')]]);
      expect(wrapper.emitted('workforce-units-ready')).toBeUndefined();
    });
  });

  describe('rendering', () => {
    beforeEach(() => createComponent());

    it('renders the filter region wrapper', () => {
      const region = wrapper.findByTestId('dashboard-filters');

      expect(region.exists()).toBe(true);
      expect(region.attributes('role')).toBe('group');
      expect(region.attributes('aria-label')).toBe('Dashboard filters');
    });

    it('renders a single-select scope picker', () => {
      expect(findScopePicker().exists()).toBe(true);
      expect(findScopePicker().props('multiSelect')).toBe(false);
    });

    describe('when the page passes no scope paths', () => {
      it('starts the scope picker with no selection', () => {
        expect(findScopePicker().props('initialPaths')).toEqual([]);
      });
    });

    it('defaults the date range filter to the last 30 days', () => {
      expect(findDateRangeFilter().exists()).toBe(true);
      expect(findDateRangeFilter().props('defaultOption')).toBe('30d');
    });
  });

  describe('dashboard-driven filter config', () => {
    it('applies the YAML defaultOption, options, and numberOfDaysLimit to the date range filter', () => {
      const dashboardFilters = {
        dateRange: {
          enabled: true,
          defaultOption: '365d',
          options: ['7d', '30d', '90d', '180d', '365d', 'custom'],
          numberOfDaysLimit: 365,
        },
      };

      createComponent({ props: { dashboardFilters } });

      expect(findDateRangeFilter().props('defaultOption')).toBe('365d');
      expect(findDateRangeFilter().props('options')).toEqual(dashboardFilters.dateRange.options);
      expect(findDateRangeFilter().props('dateRangeLimit')).toBe(365);
    });

    describe('when the YAML disables the date range filter', () => {
      beforeEach(() => {
        createComponent({
          props: { dashboardFilters: { dateRange: { enabled: false } } },
        });
      });

      it('hides the date range filter', () => {
        expect(findDateRangeFilter().exists()).toBe(false);
      });
    });

    describe('when the YAML disables the scope picker', () => {
      beforeEach(() => {
        createComponent({
          props: { dashboardFilters: { scope: { enabled: false } } },
        });
      });

      it('hides the scope picker', () => {
        expect(findScopePicker().exists()).toBe(false);
      });

      it('emits ready on mount', () => {
        expect(wrapper.emitted('ready')).toEqual([[]]);
      });
    });

    describe('when the scope picker is shown', () => {
      beforeEach(() => {
        createComponent();
      });

      it('leaves ready to the scope picker', () => {
        expect(wrapper.emitted('ready')).toBeUndefined();
      });
    });

    describe('when the YAML enables multiSelect', () => {
      beforeEach(() => {
        createComponent({
          props: { dashboardFilters: { scope: { enabled: true, multiSelect: true } } },
        });
      });

      it('makes the scope picker multi-select', () => {
        expect(findScopePicker().props('multiSelect')).toBe(true);
      });
    });

    it('hands the YAML requirePermissions to the scope picker', () => {
      createComponent({
        props: { dashboardFilters: { scope: { requirePermissions: ['readProAiAnalytics'] } } },
      });

      expect(findScopePicker().props('requirePermissions')).toEqual(['readProAiAnalytics']);
    });

    it('hands the YAML requireDuoAgentPlatform to the scope picker', () => {
      createComponent({
        props: { dashboardFilters: { scope: { requireDuoAgentPlatform: true } } },
      });

      expect(findScopePicker().props('requireDuoAgentPlatform')).toBe(true);
    });

    describe('when the YAML omits the filters section', () => {
      beforeEach(() => {
        createComponent({ props: { dashboardFilters: {} } });
      });

      it('falls back to the built-in defaults', () => {
        expect(findDateRangeFilter().props('defaultOption')).toBe('30d');
        expect(findDateRangeFilter().props('options')).toBeUndefined();
        expect(findDateRangeFilter().props('dateRangeLimit')).toBe(0);
        expect(findScopePicker().exists()).toBe(true);
        expect(findScopePicker().props('multiSelect')).toBe(false);
        expect(findScopePicker().props('requirePermissions')).toEqual([]);
        expect(findScopePicker().props('requireDuoAgentPlatform')).toBe(false);
      });
    });
  });

  describe('filtered search', () => {
    const options = [{ token: 'target_branch' }, { token: 'author', operator: 'is' }];
    const searchFilters = { 'target-branch': [{ value: 'main', operator: '=' }] };

    describe.each`
      filteredSearch
      ${undefined}
      ${{ options }}
      ${{ enabled: false, options }}
    `('when the YAML has $filteredSearch', ({ filteredSearch }) => {
      beforeEach(() => {
        createComponent({ props: { dashboardFilters: { filteredSearch }, hasNamespace: true } });
      });

      it('is hidden', () => {
        expect(findFilteredSearch().exists()).toBe(false);
      });
    });

    it('is hidden until a namespace is selected', () => {
      createComponent({
        props: { dashboardFilters: { filteredSearch: { enabled: true, options } } },
      });

      expect(findFilteredSearch().exists()).toBe(false);
    });

    describe('when the YAML enables it and a namespace is selected', () => {
      beforeEach(() => {
        createComponent({
          props: {
            dashboardFilters: { filteredSearch: { enabled: true, options } },
            searchFilters,
            hasNamespace: true,
          },
        });
      });

      it('renders it with the YAML token options and the tokens the page passes', () => {
        expect(findFilteredSearch().props()).toEqual({
          options,
          initialFilterValue: searchFilters,
          branchesFromMergeRequests: true,
        });
      });

      it('re-emits its change as set-search-filters', () => {
        findFilteredSearch().vm.$emit('change', searchFilters);

        expect(wrapper.emitted('set-search-filters')).toEqual([[searchFilters]]);
      });
    });
  });

  describe('when the page passes a date range, as it does from the URL params', () => {
    const dashboardFilters = { dateRange: { enabled: true, defaultOption: '30d' } };

    it('starts the filter on the option the page resolved, not the configured default', () => {
      createComponent({
        props: { dashboardFilters, dateRangeFilter: { dateRangeOption: '90d' } },
      });

      expect(findDateRangeFilter().props('defaultOption')).toBe('90d');
    });

    it('hands the filter both bounds of a custom range', () => {
      const startDate = new Date('2026-01-05T00:00:00.000Z');
      const endDate = new Date('2026-03-31T00:00:00.000Z');

      createComponent({
        props: {
          dashboardFilters,
          dateRangeFilter: { dateRangeOption: 'custom', startDate, endDate },
        },
      });

      expect(findDateRangeFilter().props()).toMatchObject({
        defaultOption: 'custom',
        startDate,
        endDate,
      });
    });

    describe('when the page resolved no option', () => {
      beforeEach(() => {
        createComponent({ props: { dashboardFilters, dateRangeFilter: {} } });
      });

      it('falls back to the configured default', () => {
        expect(findDateRangeFilter().props()).toMatchObject({
          defaultOption: '30d',
          startDate: null,
          endDate: null,
        });
      });
    });
  });

  describe('when the page passes scope paths, as it does from the URL param', () => {
    const scopePaths = ['gitlab-org', 'gitlab-org/gitlab'];

    beforeEach(() => createComponent({ props: { scopePaths } }));

    // Handed over whole: the picker is what caps the list, so the bar does not trim it here.
    it('hands them to the picker to start selected', () => {
      expect(findScopePicker().props('initialPaths')).toEqual(scopePaths);
    });
  });

  describe('event re-emission', () => {
    beforeEach(() => createComponent());

    it('re-emits the picker change as set-scope', () => {
      const payload = [
        { id: 1, fullPath: 'gitlab-org', type: 'Group' },
        { id: 2, fullPath: 'gitlab-org/gitlab', type: 'Project' },
      ];

      findScopePicker().vm.$emit('change', payload);

      expect(wrapper.emitted('set-scope')).toEqual([[payload]]);
    });

    it('re-emits a picker error, so the page can surface it', () => {
      const error = new Error('oh no');

      findScopePicker().vm.$emit('error', error);

      expect(wrapper.emitted('error')).toEqual([[error]]);
    });

    it('re-emits the scope picker ready event', () => {
      findScopePicker().vm.$emit('ready');

      expect(wrapper.emitted('ready')).toEqual([[]]);
    });

    it('re-emits the scope picker no-qualifying-groups event', () => {
      findScopePicker().vm.$emit('no-qualifying-groups');

      expect(wrapper.emitted('no-qualifying-groups')).toEqual([[]]);
    });

    it('re-emits date-range filter change as set-date-range', () => {
      const payload = {
        dateRangeOption: '30d',
        startDate: new Date('2026-04-11'),
        endDate: new Date('2026-05-11'),
      };

      findDateRangeFilter().vm.$emit('change', payload);

      expect(wrapper.emitted('set-date-range')).toEqual([[payload]]);
    });
  });

  describe('the Organization option', () => {
    it('is not offered by default', () => {
      createComponent();

      expect(findScopePicker().props('showOrganization')).toBe(false);
    });

    describe('when the page offers it', () => {
      beforeEach(() => {
        createComponent({ props: { showOrganization: true } });
      });

      it('is offered', () => {
        expect(findScopePicker().props('showOrganization')).toBe(true);
      });
    });
  });

  describe('theme', () => {
    it('labels the scope picker above it in the classic theme', () => {
      createComponent();

      expect(wrapper.findComponent(GlFormGroup).text()).toContain('Scope');
      expect(wrapper.findComponent(GlFormGroup).findComponent(ScopePickerStub).exists()).toBe(true);
      expect(findFiltersRow().classes()).not.toContain('dashboard-filter-group');
    });

    describe('in the modern theme', () => {
      beforeEach(() =>
        createComponent({
          provide: { [CHART_STYLER_INJECTION_KEY]: createStyler(CHART_STYLE_MODERN) },
        }),
      );

      it('drops the Scope label but keeps the picker', () => {
        expect(wrapper.findComponent(GlFormGroup).exists()).toBe(false);
        expect(wrapper.text()).not.toContain('Scope');
        expect(findScopePicker().exists()).toBe(true);
      });

      it('lays the filters out as one group, so touching borders join', () => {
        expect(findFiltersRow().classes()).toContain('dashboard-filter-group');
      });
    });
  });
});

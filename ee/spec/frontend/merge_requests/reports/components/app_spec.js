import Vue from 'vue';
import VueRouter from 'vue-router';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import MRWidgetService from 'ee_else_ce/vue_merge_request_widget/services/mr_widget_service';
import App from '~/merge_requests/reports/components/app.vue';
import routes from '~/merge_requests/reports/routes';
import { resetMergeRequestData } from '~/merge_requests/reports/merge_request_data';
import { checkEeMrWidgetData } from 'ee_jest/vue_merge_request_widget/mock_data';

jest.mock('ee_else_ce/vue_merge_request_widget/services/mr_widget_service', () => ({
  fetchInitialData: jest.fn().mockReturnValue(new Promise(() => {})),
}));

Vue.use(VueRouter);

describe('Merge request reports App component', () => {
  let wrapper;

  const findSecurityScansProvider = () => wrapper.findComponent({ name: 'SecurityScansProvider' });
  const findLicenseComplianceNavItem = () =>
    wrapper.findComponent({ name: 'LicenseComplianceNavItem' });
  const findLoadPerformanceNavItem = () =>
    wrapper.findComponent({ name: 'LoadPerformanceNavItem' });
  const findMetricsNavItem = () => wrapper.findComponent({ name: 'MetricsNavItem' });
  const findBrowserPerformanceNavItem = () =>
    wrapper.findComponent({ name: 'BrowserPerformanceNavItem' });

  const findStatusChecksNavItem = () => wrapper.findComponent({ name: 'StatusChecksNavItem' });

  const createComponent = ({
    mrWidgetData = {},
    pipeline = { active: false, iid: 1, details: { status: {} } },
  } = {}) => {
    gl.mrWidgetData = checkEeMrWidgetData({
      merge_request_cached_widget_path: '/',
      merge_request_widget_path: '/',
      enabled_reports: { license_scanning: true },
      ...mrWidgetData,
    });

    MRWidgetService.fetchInitialData.mockResolvedValue({
      data: {
        current_user: {},
        pipeline,
      },
    });

    const router = new VueRouter({ mode: 'history', routes });
    wrapper = shallowMountExtended(App, {
      router,
      provide: { projectPath: 'gitlab-org/gitlab', iid: '1', basePath: '' },
      stubs: {
        SecurityScansProvider: { name: 'SecurityScansProvider', template: '<div><slot /></div>' },
        LicenseComplianceProvider: {
          name: 'LicenseComplianceProvider',
          template: '<div><slot /></div>',
        },
        LicenseComplianceNavItem: { name: 'LicenseComplianceNavItem', template: '<div></div>' },
        LoadPerformanceProvider: {
          name: 'LoadPerformanceProvider',
          template: '<div><slot /></div>',
        },
        LoadPerformanceNavItem: { name: 'LoadPerformanceNavItem', template: '<div></div>' },
        MetricsProvider: { name: 'MetricsProvider', template: '<div><slot /></div>' },
        MetricsNavItem: { name: 'MetricsNavItem', template: '<div></div>' },
        BrowserPerformanceProvider: {
          name: 'BrowserPerformanceProvider',
          template: '<div><slot /></div>',
        },
        BrowserPerformanceNavItem: {
          name: 'BrowserPerformanceNavItem',
          template: '<div></div>',
        },
        StatusChecksProvider: { name: 'StatusChecksProvider', template: '<div><slot /></div>' },
        StatusChecksNavItem: { name: 'StatusChecksNavItem', template: '<div></div>' },
      },
    });
  };

  afterEach(() => {
    resetMergeRequestData();
    gl.mrWidgetData = {};
  });

  describe('when enabled_reports allows license scanning', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
      findSecurityScansProvider().vm.$emit('enabled-scans-change', false);
      await waitForPromises();
    });

    it('renders the license compliance report', () => {
      expect(findLicenseComplianceNavItem().exists()).toBe(true);
      expect(wrapper.vm.$route.name).toBe('license-compliance');
    });
  });

  describe('when load_performance has a head path', () => {
    beforeEach(async () => {
      createComponent({ mrWidgetData: { load_performance: { head_path: '/head.json' } } });
      await waitForPromises();
      findSecurityScansProvider().vm.$emit('enabled-scans-change', false);
      await waitForPromises();
    });

    it('renders the load performance report', () => {
      expect(findLoadPerformanceNavItem().exists()).toBe(true);
    });
  });

  it('does not render the load performance report without the artifact', async () => {
    createComponent();
    await waitForPromises();
    findSecurityScansProvider().vm.$emit('enabled-scans-change', false);
    await waitForPromises();

    expect(findLoadPerformanceNavItem().exists()).toBe(false);
  });

  describe('when metrics_reports_path is present', () => {
    beforeEach(async () => {
      createComponent({ mrWidgetData: { metrics_reports_path: 'metrics_reports.json' } });
      await waitForPromises();
      findSecurityScansProvider().vm.$emit('enabled-scans-change', false);
      await waitForPromises();
    });

    it('renders the metrics report', () => {
      expect(findMetricsNavItem().exists()).toBe(true);
    });
  });

  describe('when browser_performance has head and base paths', () => {
    beforeEach(async () => {
      createComponent({
        mrWidgetData: { browser_performance: { head_path: '/head.json', base_path: '/base.json' } },
      });
      await waitForPromises();
      findSecurityScansProvider().vm.$emit('enabled-scans-change', false);
      await waitForPromises();
    });

    it('renders the browser performance report', () => {
      expect(findBrowserPerformanceNavItem().exists()).toBe(true);
    });
  });

  it('does not render the browser performance report without the artifact', async () => {
    createComponent();
    await waitForPromises();
    findSecurityScansProvider().vm.$emit('enabled-scans-change', false);
    await waitForPromises();

    expect(findBrowserPerformanceNavItem().exists()).toBe(false);
  });

  describe('when api_status_checks_path is present', () => {
    beforeEach(async () => {
      createComponent({ mrWidgetData: { api_status_checks_path: '/status_checks' } });
      await waitForPromises();
      findSecurityScansProvider().vm.$emit('enabled-scans-change', false);
      await waitForPromises();
    });

    it('renders the status checks report', () => {
      expect(findStatusChecksNavItem().exists()).toBe(true);
    });
  });

  describe('when the pipeline is not complete', () => {
    beforeEach(async () => {
      createComponent({
        mrWidgetData: { api_status_checks_path: '/status_checks' },
        pipeline: { active: true, iid: 1, details: { status: {} } },
      });
      await waitForPromises();
    });

    it('renders and routes to the status checks report', () => {
      expect(findStatusChecksNavItem().exists()).toBe(true);
      expect(wrapper.vm.$route.name).toBe('status-checks');
    });
  });
});

import Vue from 'vue';
import MockAdapter from 'axios-mock-adapter';
import VueApollo from 'vue-apollo';
import axios from '~/lib/utils/axios_utils';
import { HTTP_STATUS_OK } from '~/lib/utils/http_status';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import createMockApollo from 'helpers/mock_apollo_helper';
import App from 'ee/vue_merge_request_widget/components/widget/app.vue';
import MrSecurityWidgetEE from 'ee/vue_merge_request_widget/widgets/security_reports/mr_widget_security_reports.vue';
import MrSecurityWidgetCE from '~/vue_merge_request_widget/widgets/security_reports/mr_widget_security_reports.vue';
import MrTestReportWidget from '~/vue_merge_request_widget/widgets/test_report/index.vue';
import MrMetricsWidget from 'ee/vue_merge_request_widget/widgets/metrics/index.vue';
import MrCodeQualityWidget from '~/vue_merge_request_widget/widgets/code_quality/index.vue';
import MrTerraformWidget from '~/vue_merge_request_widget/widgets/terraform/index.vue';
import MrStatusChecksWidget from 'ee/vue_merge_request_widget/widgets/status_checks/index.vue';
import MrBrowserPerformanceWidget from 'ee/vue_merge_request_widget/widgets/browser_performance/index.vue';
import MrLoadPerformanceWidget from 'ee/vue_merge_request_widget/widgets/load_performance/index.vue';
import MrLicenseComplianceWidget from 'ee/vue_merge_request_widget/widgets/license_compliance/index.vue';

Vue.use(VueApollo);

describe('MR Widget App', () => {
  let wrapper;
  let mock;
  let mockApollo;

  const createComponent = ({ mr = {} } = {}) => {
    mockApollo = createMockApollo();

    wrapper = shallowMountExtended(App, {
      apolloProvider: mockApollo,
      propsData: {
        mr: {
          sourceProjectFullPath: 'namespace/project',
          pipeline: {
            path: '/path/to/pipeline',
          },
          ...mr,
        },
      },
    });
  };

  beforeEach(() => {
    mock = new MockAdapter(axios);
  });

  afterEach(() => {
    mockApollo = null;
    mock.restore();
  });

  describe('MRSecurityWidget', () => {
    describe('when user has necessary permissions', () => {
      beforeEach(async () => {
        createComponent({ mr: { canReadVulnerabilities: true } });
        await waitForPromises();
      });

      it('mounts MrSecurityWidgetEE', () => {
        expect(wrapper.findComponent(MrSecurityWidgetEE).exists()).toBe(true);
      });
    });

    describe('when user does not have necessary permissions', () => {
      beforeEach(async () => {
        createComponent({ mr: { canReadVulnerabilities: false } });
        await waitForPromises();
      });

      it('mounts MrSecurityWidgetCE', () => {
        expect(wrapper.findComponent(MrSecurityWidgetCE).exists()).toBe(true);
      });
    });
  });

  describe('License Compliance Widget', () => {
    describe('when the report is enabled and endpoint is provided', () => {
      beforeEach(async () => {
        createComponent({
          mr: {
            enabledReports: { licenseScanning: true },
            licenseCompliance: { license_scanning: { full_report_path: 'full/report/path' } },
          },
        });
        await waitForPromises();
      });

      it('is mounted', () => {
        expect(wrapper.findComponent(MrLicenseComplianceWidget).exists()).toBe(true);
      });
    });

    describe('when the report is not enabled', () => {
      beforeEach(async () => {
        createComponent({ mr: { enabledReports: {} } });
        await waitForPromises();
      });

      it('is not mounted', () => {
        expect(wrapper.findComponent(MrLicenseComplianceWidget).exists()).toBe(false);
      });
    });
  });

  describe.each`
    widgetName                    | widget                        | endpoint
    ${'testReportWidget'}         | ${MrTestReportWidget}         | ${'testResultsPath'}
    ${'metricsWidget'}            | ${MrMetricsWidget}            | ${'metricsReportsPath'}
    ${'codeQualityWidget'}        | ${MrCodeQualityWidget}        | ${'codequalityReportsPath'}
    ${'terraformPlansWidget'}     | ${MrTerraformWidget}          | ${'terraformReportsPath'}
    ${'statusChecksWidget'}       | ${MrStatusChecksWidget}       | ${'apiStatusChecksPath'}
    ${'browserPerformanceWidget'} | ${MrBrowserPerformanceWidget} | ${'browserPerformance'}
    ${'loadPerformanceWidget'}    | ${MrLoadPerformanceWidget}    | ${'loadPerformance'}
  `('$widgetName', ({ widget, endpoint }) => {
    beforeEach(() => {
      mock.onGet(endpoint).reply(HTTP_STATUS_OK);
    });

    describe('when the endpoint is defined', () => {
      beforeEach(async () => {
        createComponent({ mr: { [endpoint]: `path/to/${endpoint}` } });

        await waitForPromises();
        jest.advanceTimersByTime(1);
      });

      it('is mounted', () => {
        expect(wrapper.findComponent(widget).exists()).toBe(true);
      });
    });

    describe('when the endpoint is not defined', () => {
      beforeEach(async () => {
        createComponent();

        await waitForPromises();
        jest.advanceTimersByTime(1);
      });

      it('is not mounted', () => {
        expect(wrapper.findComponent(widget).exists()).toBe(false);
      });
    });
  });
});

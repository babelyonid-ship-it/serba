import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import SecurityNavItem from 'ee/merge_requests/reports/security_scans/security_nav_item.vue';
import ReportListItem from '~/merge_requests/reports/components/report_list_item.vue';

describe('SecurityNavItem', () => {
  let wrapper;

  const findReportListItem = () => wrapper.findComponent(ReportListItem);

  const createComponent = ({ provide = {} } = {}) => {
    wrapper = shallowMountExtended(SecurityNavItem, {
      provide: {
        isLoadingScans: false,
        statusIconName: 'success',
        ...provide,
      },
    });
  };

  describe('ReportListItem', () => {
    it('renders with correct route', () => {
      createComponent();

      expect(findReportListItem().props('to')).toBe('security-scan');
    });

    it('renders "Security scan" text', () => {
      createComponent();

      expect(findReportListItem().text()).toBe('Security scan');
    });

    describe('when isLoadingScans is true', () => {
      beforeEach(() => {
        createComponent({ provide: { isLoadingScans: true } });
      });

      it('passes isLoading true', () => {
        expect(findReportListItem().props('isLoading')).toBe(true);
      });
    });

    describe('when isLoadingScans is false', () => {
      beforeEach(() => {
        createComponent();
      });

      it('passes isLoading false', () => {
        expect(findReportListItem().props('isLoading')).toBe(false);
      });
    });
  });

  describe('statusIconName', () => {
    it('passes statusIconName to ReportListItem', () => {
      createComponent({ provide: { statusIconName: 'error' } });

      expect(findReportListItem().props('statusIcon')).toBe('error');
    });

    it('passes warning icon', () => {
      createComponent({ provide: { statusIconName: 'warning' } });

      expect(findReportListItem().props('statusIcon')).toBe('warning');
    });

    it('passes success icon by default', () => {
      createComponent();

      expect(findReportListItem().props('statusIcon')).toBe('success');
    });
  });
});

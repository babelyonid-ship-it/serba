import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import StatusChecksContent from 'ee/merge_requests/reports/status_checks/status_checks_content.vue';
import ReportSection from '~/merge_requests/reports/components/report_section.vue';

describe('StatusChecksContent', () => {
  let wrapper;

  const MOCK_SECTIONS = [{ children: [{ text: 'Foo: http://foo' }] }];
  const ERROR_MESSAGE = 'Failed to load status checks';

  const makeChecks = (approved = 0, pending = 0, failed = 0) => ({
    approved: Array(approved).fill({}),
    pending: Array(pending).fill({}),
    failed: Array(failed).fill({}),
  });

  const DEFAULT_PROVIDE = {
    isStatusChecksLoading: false,
    errorMessage: '',
    checks: makeChecks(2, 0, 0),
    statusIconName: 'success',
    sections: MOCK_SECTIONS,
    retryFetch: jest.fn(),
  };

  const findReportSection = () => wrapper.findComponent(ReportSection);

  const createComponent = ({ provide = {} } = {}) => {
    wrapper = shallowMountExtended(StatusChecksContent, {
      provide: {
        ...DEFAULT_PROVIDE,
        ...provide,
      },
    });
  };

  describe('summary text', () => {
    describe('when there are approved checks and no pending or failed checks', () => {
      beforeEach(() => {
        createComponent();
      });

      it('shows "all passed"', () => {
        expect(findReportSection().props('summary').title).toBe('Status checks all passed');
      });
    });

    it('joins the failed and pending counts', () => {
      createComponent({ provide: { checks: makeChecks(0, 1, 1) } });

      const { subtitle } = findReportSection().props('summary');

      expect(subtitle).toContain('1 failed');
      expect(subtitle).toContain('1 pending');
    });

    describe('when there are no checks and no error', () => {
      beforeEach(() => {
        createComponent({ provide: { checks: makeChecks(0, 0, 0) } });
      });

      it('shows a default title', () => {
        expect(findReportSection().props('summary').title).toBe('Status checks');
      });
    });

    describe('when errorMessage is set', () => {
      beforeEach(() => {
        createComponent({ provide: { errorMessage: ERROR_MESSAGE, statusIconName: 'error' } });
      });

      it('shows the error message', () => {
        expect(findReportSection().props('summary').title).toBe(ERROR_MESSAGE);
      });
    });
  });

  describe('action buttons', () => {
    it('passes no action buttons by default', () => {
      createComponent();

      expect(findReportSection().props('actionButtons')).toEqual([]);
    });

    describe('when errorMessage is set', () => {
      beforeEach(() => {
        createComponent({ provide: { errorMessage: ERROR_MESSAGE } });
      });

      it('passes a retry action button', () => {
        const [actionButton] = findReportSection().props('actionButtons');

        expect(actionButton.text).toBe('Retry');

        actionButton.onClick();

        expect(DEFAULT_PROVIDE.retryFetch).toHaveBeenCalled();
      });
    });
  });
});

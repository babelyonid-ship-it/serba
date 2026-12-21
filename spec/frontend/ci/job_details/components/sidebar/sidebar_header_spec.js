import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import SidebarHeader from '~/ci/job_details/components/sidebar/sidebar_header.vue';
import JobRetryButton from '~/ci/job_details/components/sidebar/job_sidebar_retry_button.vue';

describe('Sidebar Header', () => {
  let wrapper;

  const createComponent = ({ props = {}, restJob = {} } = {}) => {
    wrapper = shallowMountExtended(SidebarHeader, {
      propsData: {
        ...props,
        restJob: {
          name: 'My job',
          status: {
            action: {
              confirmation_message: null,
            },
          },
          ...restJob,
        },
      },
    });
  };

  const findCancelButton = () => wrapper.findByTestId('cancel-button');
  const findForceCancelButton = () => wrapper.findByTestId('force-cancel-button');
  const findEraseButton = () => wrapper.findByTestId('job-log-erase-link');
  const findTerminalLink = () => wrapper.findByTestId('terminal-link');
  const findRetryButton = () => wrapper.findComponent(JobRetryButton);

  describe('rendering contents', () => {
    it('does not render buttons with no paths', () => {
      createComponent();
      expect(findCancelButton().exists()).toBe(false);
      expect(findEraseButton().exists()).toBe(false);
      expect(findRetryButton().exists()).toBe(false);
      expect(findTerminalLink().exists()).toBe(false);
    });

    it('renders a retry button with a path', () => {
      createComponent({ restJob: { retry_path: 'retry/path' } });
      expect(findRetryButton().exists()).toBe(true);
    });

    it('renders a cancel button with a path', () => {
      createComponent({ restJob: { cancel_path: 'cancel/path' } });
      expect(findCancelButton().exists()).toBe(true);
    });

    it('renders an erase button with a path', () => {
      createComponent({ restJob: { erase_path: 'erase/path' } });
      expect(findEraseButton().exists()).toBe(true);
    });

    it('should render terminal link', () => {
      createComponent({ restJob: { terminal_path: 'terminal/path' } });
      expect(findTerminalLink().attributes('href')).toBe('terminal/path');
    });

    describe(`a build with force_cancel_path`, () => {
      beforeEach(() => {
        createComponent({ restJob: { force_cancel_path: 'force_cancel/path' } });
      });

      it('renders a force cancel button with flag', () => {
        expect(findForceCancelButton().exists()).toBe(true);
        expect(findForceCancelButton().attributes('href')).toBe('force_cancel/path');
      });
    });
  });

  describe('retry button for manual jobs', () => {
    describe.each`
      manualJob | isManualJob
      ${true}   | ${true}
      ${false}  | ${false}
      ${null}   | ${false}
    `('when manualJob is $manualJob', ({ manualJob, isManualJob }) => {
      beforeEach(() => {
        createComponent({ props: { manualJob }, restJob: { retry_path: 'retry/path' } });
      });

      it(`passes isManualJob as ${isManualJob}`, () => {
        expect(findRetryButton().props('isManualJob')).toBe(isManualJob);
      });
    });
  });

  describe('retry button with inputs', () => {
    describe('when job has no inputs', () => {
      beforeEach(() => {
        createComponent({ restJob: { retry_path: 'retry/path' } });
      });

      it('passes hasInputs as false', () => {
        expect(findRetryButton().props('hasInputs')).toBe(false);
      });
    });

    describe('when job has inputs', () => {
      beforeEach(() => {
        createComponent({
          props: { inputsSpec: [{ name: 'test' }] },
          restJob: { retry_path: 'retry/path' },
        });
      });

      it('passes hasInputs as true', () => {
        expect(findRetryButton().props('hasInputs')).toBe(true);
      });
    });
  });

  describe('retry button variant', () => {
    it.each`
      recoverable  | variant      | description
      ${false}     | ${'default'} | ${'an unrecoverable failure'}
      ${true}      | ${'confirm'} | ${'a recoverable failure'}
      ${undefined} | ${'confirm'} | ${'a job that is not a failure, where recoverable is absent'}
    `(
      'passes the $variant variant to the retry button for $description',
      ({ recoverable, variant }) => {
        createComponent({
          restJob: { retry_path: 'retry/path', ...(recoverable !== undefined && { recoverable }) },
        });

        expect(findRetryButton().props('variant')).toBe(variant);
      },
    );
  });
});

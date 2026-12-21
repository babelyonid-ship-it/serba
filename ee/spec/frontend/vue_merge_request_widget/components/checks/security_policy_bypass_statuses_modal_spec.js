import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { GlAlert, GlModal, GlFormTextarea } from '@gitlab/ui';
import createMockApollo from 'helpers/mock_apollo_helper';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import SecurityPolicyBypassStatusesModal from 'ee/vue_merge_request_widget/components/checks/security_policy_bypass_statuses_modal.vue';
import bypassSecurityPolicyExceptionViolations from 'ee/vue_merge_request_widget/components/checks/queries/bypass_security_policy_exception_violation.mutation.graphql';
import { mockBypassStatus } from '../../mock_data';

jest.mock('~/sentry/sentry_browser_wrapper');

Vue.use(VueApollo);

const mockBypassSecurityPolicyExceptionViolationsResponses = {
  success: jest.fn().mockResolvedValue({
    data: {
      mergeRequestBypassSecurityPolicy: {
        errors: [],
        typename: '__MergeRequestBypassSecurityPolicyPayload',
      },
    },
  }),
  successWithErrors: jest.fn().mockResolvedValue({
    data: {
      mergeRequestBypassSecurityPolicy: {
        errors: ['no policies'],
        typename: '__MergeRequestBypassSecurityPolicyPayload',
      },
    },
  }),
  failure: jest.fn().mockRejectedValue(),
};

describe('SecurityPolicyBypassStatusesModal', () => {
  let wrapper;

  const findModal = () => wrapper.findComponent(GlModal);
  const findAlert = () => wrapper.findComponent(GlAlert);

  const findPolicySelector = () => wrapper.findComponentByTestId('policy-selector');
  const findReasonSelector = () => wrapper.findComponentByTestId('reason-selector');
  const findBypassTextarea = () => wrapper.findComponent(GlFormTextarea);
  const findBypassButton = () => wrapper.findByTestId('bypass-policy-violations-button');
  const findModalContent = () => wrapper.findByTestId('modal-content');
  const findErrorMessage = () => wrapper.findByTestId('error-message');

  const createComponent = ({
    mutationExceptionQuery = bypassSecurityPolicyExceptionViolations,
    mutationExceptionResult = mockBypassSecurityPolicyExceptionViolationsResponses.success,
    props = {},
  } = {}) => {
    wrapper = shallowMountExtended(SecurityPolicyBypassStatusesModal, {
      apolloProvider: createMockApollo([[mutationExceptionQuery, mutationExceptionResult]]),
      propsData: {
        policies: [mockBypassStatus],
        visible: true,
        mr: {
          iid: 123,
          targetProjectFullPath: 'test/project',
        },
        ...props,
      },
      stubs: {
        GlModal,
      },
    });
  };

  const fillFormWithData = async () => {
    await findPolicySelector().vm.$emit('select', [1]);
    await findReasonSelector().vm.$emit('select', ['POLICY_FALSE_POSITIVE']);
    await findBypassTextarea().vm.$emit('input', 'Valid bypass reason');
  };

  describe('form validation', () => {
    beforeEach(() => {
      createComponent({});
    });

    describe('when form is invalid', () => {
      it('disables bypass button', () => {
        expect(findBypassButton().attributes().disabled).toBe('true');
      });
    });

    describe('when all fields are filled', () => {
      beforeEach(async () => {
        await fillFormWithData();
      });

      it('enables bypass button', () => {
        expect(findBypassButton().attributes().disabled).toBeUndefined();
      });
    });

    describe('when policies are not selected', () => {
      beforeEach(async () => {
        await findReasonSelector().vm.$emit('select', ['POLICY_FALSE_POSITIVE']);
        await findBypassTextarea().vm.$emit('input', 'Valid bypass reason');
      });

      it('disables bypass button', () => {
        expect(findBypassButton().attributes().disabled).toBe('true');
      });
    });

    describe('when reasons are not selected', () => {
      beforeEach(async () => {
        await findPolicySelector().vm.$emit('select', [1]);
        await findBypassTextarea().vm.$emit('input', 'Valid bypass reason');
      });

      it('disables bypass button', () => {
        expect(findBypassButton().attributes().disabled).toBe('true');
      });
    });

    describe('when bypass reason is empty', () => {
      beforeEach(async () => {
        await findPolicySelector().vm.$emit('select', [1]);
        await findReasonSelector().vm.$emit('select', ['POLICY_FALSE_POSITIVE']);
      });

      it('disables bypass button', () => {
        expect(findBypassButton().attributes().disabled).toBe('true');
      });
    });

    describe('when bypass reason is only whitespace', () => {
      beforeEach(async () => {
        await findPolicySelector().vm.$emit('select', [1]);
        await findReasonSelector().vm.$emit('select', ['POLICY_FALSE_POSITIVE']);
        await findBypassTextarea().vm.$emit('input', '   ');
      });

      it('disables bypass button', () => {
        expect(findBypassButton().attributes().disabled).toBe('true');
      });
    });

    it('shows bypass reason text area with validation on dirty', async () => {
      const textArea = findBypassTextarea();
      expect(textArea.attributes('state')).toBe('true');
      await findBypassTextarea().vm.$emit('input', 'Valid bypass reason');
      expect(textArea.attributes('state')).toBe('true');
      await findBypassTextarea().vm.$emit('input', '');
      expect(textArea.attributes('state')).toBe(undefined);
      await findBypassTextarea().vm.$emit('input', 'Valid bypass reason');
      expect(textArea.attributes('state')).toBe('true');
    });
  });

  describe('modal structure', () => {
    beforeEach(() => {
      createComponent({});
    });

    it('renders the alert', () => {
      expect(findAlert().exists()).toBe(true);
      expect(findModalContent().exists()).toBe(true);
    });

    it('renders policy selector with correct props', () => {
      const selector = findPolicySelector();
      expect(selector.props('items')).toEqual([
        expect.objectContaining({
          value: mockBypassStatus.id,
          text: mockBypassStatus.name,
        }),
      ]);
      expect(selector.props('multiple')).toBe(true);
    });

    it('renders reason selector with bypass reasons', () => {
      expect(findReasonSelector().props('multiple')).toBe(false);
      expect(findReasonSelector().props('items')).toEqual([
        { text: 'Emergency production issue', value: 'emergency' },
        { text: 'Critical business deadline', value: 'critical' },
        { text: 'Technical limitation', value: 'technical' },
        {
          text: 'Authorized business risk acceptance',
          value: 'authorized_risk',
        },
        { text: 'Other', value: 'other' },
      ]);
    });
  });

  describe('toggle text computation', () => {
    beforeEach(() => {
      createComponent({});
    });

    describe('when no policies are selected', () => {
      it('shows placeholder text', () => {
        expect(findPolicySelector().props('toggleText')).toBe('Select policies');
      });
    });

    describe('when no reasons are selected', () => {
      it('shows placeholder text', () => {
        expect(findReasonSelector().props('toggleText')).toBe('Select bypass reasons');
      });
    });

    describe('when policies are selected', () => {
      beforeEach(async () => {
        await findPolicySelector().vm.$emit('select', [mockBypassStatus.id]);
      });

      it('updates toggle text', () => {
        expect(findPolicySelector().props('toggleText')).toBe(mockBypassStatus.name);
      });
    });

    describe('when reasons are selected', () => {
      beforeEach(async () => {
        await findReasonSelector().vm.$emit('select', 'emergency');
      });

      it('updates toggle text', () => {
        expect(findReasonSelector().props('toggleText')).toContain('Emergency production issue');
      });
    });
  });

  describe('modal events', () => {
    describe('close', () => {
      describe('when cancel button is clicked', () => {
        beforeEach(async () => {
          createComponent({});
          await findModal().vm.$emit('cancel');
        });

        it('emits close event', () => {
          expect(wrapper.emitted('close')).toHaveLength(1);
        });
      });
    });

    describe('primary', () => {
      describe('modal visibility', () => {
        it('closes the modal after the `bypassSecurityPolicyViolations` query succeeds', async () => {
          createComponent();
          await fillFormWithData();
          await findModal().vm.$emit('primary', { preventDefault: jest.fn() });
          expect(mockBypassSecurityPolicyExceptionViolationsResponses.success).toHaveBeenCalled();
          await waitForPromises();
          expect(wrapper.emitted('close')).toEqual([[]]);
          expect(wrapper.emitted('saved')).toEqual([[]]);
        });

        it('does not close the modal if the `bypassSecurityPolicyViolations` query fails with errors', async () => {
          createComponent({
            mutationExceptionResult:
              mockBypassSecurityPolicyExceptionViolationsResponses.successWithErrors,
          });
          await fillFormWithData();
          await findModal().vm.$emit('primary', { preventDefault: jest.fn() });
          expect(
            mockBypassSecurityPolicyExceptionViolationsResponses.successWithErrors,
          ).toHaveBeenCalled();
          await waitForPromises();
          expect(wrapper.emitted('close')).toBe(undefined);
          expect(wrapper.emitted('saved')).toEqual(undefined);
        });

        it('does not close the modal if the `bypassSecurityPolicyViolations` query fails', async () => {
          createComponent({
            mutationExceptionResult: mockBypassSecurityPolicyExceptionViolationsResponses.failure,
          });
          await fillFormWithData();
          await findModal().vm.$emit('primary', { preventDefault: jest.fn() });
          expect(mockBypassSecurityPolicyExceptionViolationsResponses.failure).toHaveBeenCalled();
          await waitForPromises();
          expect(wrapper.emitted('close')).toBe(undefined);
        });

        it('does not display error alert initially', () => {
          createComponent();
          const alerts = wrapper.findAllComponents(GlAlert);
          expect(alerts).toHaveLength(1); // Only the info alert
          expect(alerts.at(0).props('variant')).toBe('info');
        });
      });

      describe('success', () => {
        it('calls mutation with correct variables on successful bypass', async () => {
          createComponent({});
          await fillFormWithData();
          await findModal().vm.$emit('primary', { preventDefault: jest.fn() });

          expect(mockBypassSecurityPolicyExceptionViolationsResponses.success).toHaveBeenCalledWith(
            {
              reason: 'POLICY_FALSE_POSITIVE:Valid bypass reason',
              iid: '123',
              projectPath: 'test/project',
              securityPolicyIds: [1],
            },
          );
        });

        it('sets loading state during mutation execution', async () => {
          let resolvePromise;
          const pendingPromise = new Promise((resolve) => {
            resolvePromise = resolve;
          });
          createComponent({
            mutationResult: jest.fn().mockReturnValue(pendingPromise),
          });

          await fillFormWithData();
          expect(findBypassButton().attributes('loading')).toBeUndefined();

          await findModal().vm.$emit('primary', { preventDefault: jest.fn() });

          expect(findBypassButton().attributes('loading')).toBe('true');

          resolvePromise({
            data: { dismissPolicyViolations: { errors: [] } },
          });
          await waitForPromises();

          expect(findBypassButton().attributes('loading')).toBeUndefined();
        });
      });

      describe('failure', () => {
        it('handles mutation response with errors', async () => {
          createComponent({
            mutationExceptionResult:
              mockBypassSecurityPolicyExceptionViolationsResponses.successWithErrors,
          });
          await fillFormWithData();
          await findModal().vm.$emit('primary', { preventDefault: jest.fn() });
          await waitForPromises();

          expect(findErrorMessage().exists()).toBe(true);
          expect(Sentry.captureException).toHaveBeenCalledWith(new Error('no policies'));
        });

        it('handles network errors', async () => {
          const networkError = new Error('Network error');
          createComponent({
            mutationExceptionResult: jest.fn().mockRejectedValue(networkError),
          });
          await fillFormWithData();
          await findModal().vm.$emit('primary', { preventDefault: jest.fn() });
          await waitForPromises();

          expect(Sentry.captureException).toHaveBeenCalledWith(networkError);
          const errorAlert = wrapper.findAllComponents(GlAlert).at(1);
          expect(errorAlert.exists()).toBe(true);
          expect(errorAlert.props('variant')).toBe('danger');
          expect(errorAlert.props('title')).toBe('Policy bypass failed');
          expect(errorAlert.text()).toContain(
            'An error occurred while attempting to bypass policies. Please refresh the page and try again.',
          );
        });
      });
    });
  });

  describe('visibility prop', () => {
    it('passes visible prop to modal', () => {
      createComponent({ props: { visible: true } });
      expect(findModal().props('visible')).toBe(true);
    });
  });
});

import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlModal } from '@gitlab/ui';
import CreateSpendProfileModal from 'ee/usage_quotas/wallet_agnostic_credits_dashboard/credit_caps/components/create_spend_profile_modal.vue';
import createSpendProfileMutation from 'ee/usage_quotas/wallet_agnostic_credits_dashboard/credit_caps/graphql/create_spend_profile.mutation.graphql';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import createMockApollo from 'helpers/mock_apollo_helper';
import { logError } from '~/lib/logger';
import { captureException } from '~/sentry/sentry_browser_wrapper';
import toast from '~/vue_shared/plugins/global_toast';
import {
  mockCreateSpendProfileSuccess,
  mockCreateSpendProfileErrors,
  mockCreateSpendProfileMultipleErrors,
} from 'ee_jest/usage_quotas/wallet_agnostic_credits_dashboard/credit_caps/mock_data';

jest.mock('~/lib/logger');
jest.mock('~/sentry/sentry_browser_wrapper');
jest.mock('~/vue_shared/plugins/global_toast');

Vue.use(VueApollo);

describe('CreditCapsCreateSpendProfileModal', () => {
  /** @type {import('helpers/vue_test_utils_helper').ExtendedWrapper} */
  let wrapper;
  /** @type {jest.Mock} */
  let createSpendProfileHandler;

  const createComponent = ({ provide = {} } = {}) => {
    const apolloProvider = createMockApollo([
      [createSpendProfileMutation, createSpendProfileHandler],
    ]);

    wrapper = shallowMountExtended(CreateSpendProfileModal, {
      apolloProvider,
      propsData: { visible: true },
      provide: { namespacePath: null, organizationId: null, ...provide },
      stubs: { GlModal },
    });
  };

  const findModal = () => wrapper.findComponent(GlModal);
  const findNameInput = () => wrapper.findComponentByTestId('create-spend-profile-name-input');
  const findErrorAlert = () => wrapper.findByTestId('create-spend-profile-error-alert');
  const findForm = () => wrapper.find('form');

  const triggerSubmit = () => findForm().trigger('submit');
  const triggerHidden = () => findModal().vm.$emit('hidden');
  const enterName = (name = 'Engineering') => findNameInput().vm.$emit('input', name);

  beforeEach(() => {
    createSpendProfileHandler = jest.fn().mockResolvedValue(mockCreateSpendProfileSuccess);
  });

  describe('rendering', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders the modal', () => {
      expect(findModal().props('title')).toBe('New spend profile');
    });

    it('starts with an empty name', () => {
      expect(findNameInput().props('value')).toBe('');
    });

    it('marks the name as required', () => {
      expect(findNameInput().attributes('required')).toBeDefined();
    });

    it('does not show the error alert', () => {
      expect(findErrorAlert().exists()).toBe(false);
    });

    it('disables the submit button while the name is blank', () => {
      expect(findModal().props('actionPrimary').attributes.disabled).toBe(true);
    });

    it('keeps the submit button disabled for a whitespace-only name', async () => {
      enterName('   ');
      await nextTick();

      expect(findModal().props('actionPrimary').attributes.disabled).toBe(true);
    });

    it('enables the submit button once a name is entered', async () => {
      enterName();
      await nextTick();

      expect(findModal().props('actionPrimary').attributes.disabled).toBe(false);
    });
  });

  describe('when the modal is dismissed without saving', () => {
    it('emits hidden and resets the form', async () => {
      createComponent();
      enterName();
      triggerHidden();
      await nextTick();

      expect(wrapper.emitted('hidden')).toHaveLength(1);
      expect(findNameInput().props('value')).toBe('');
    });
  });

  describe('when the modal is dismissed during saving', () => {
    beforeEach(async () => {
      createSpendProfileHandler = jest.fn(() => new Promise(() => {}));
      createComponent();
      enterName();
      triggerSubmit();
      await nextTick();
      triggerHidden();
      await nextTick();
    });

    it('emits hidden', () => {
      expect(wrapper.emitted('hidden')).toHaveLength(1);
    });

    it('preserves the form state', () => {
      expect(findNameInput().props('value')).toBe('Engineering');
    });

    it('shows a background saving toast', () => {
      expect(toast).toHaveBeenCalledWith('Saving in the background.');
    });
  });

  describe('when the modal is dismissed during saving and the save then fails', () => {
    beforeEach(async () => {
      createSpendProfileHandler = jest.fn().mockRejectedValue(new Error('Network error'));
      createComponent();
      enterName();
      triggerSubmit();
      await nextTick();
      triggerHidden();
      await wrapper.setProps({ visible: false });
      await waitForPromises();
    });

    it('shows a generic error toast', () => {
      expect(toast).toHaveBeenCalledWith('An error occurred while creating the spend profile.');
    });

    describe('when the modal reopens', () => {
      beforeEach(async () => {
        await wrapper.setProps({ visible: true });
      });

      it('shows the error alert', () => {
        expect(findErrorAlert().text()).toBe('Network error');
      });
    });
  });

  describe('when the modal is dismissed during saving and the save then succeeds', () => {
    beforeEach(async () => {
      createComponent();
      enterName();
      triggerSubmit();
      await nextTick();
      triggerHidden();
      await wrapper.setProps({ visible: false });
      await waitForPromises();
    });

    it('emits saved to trigger the list refetch', () => {
      expect(wrapper.emitted('saved')).toHaveLength(1);
    });

    it('resets the form', () => {
      expect(findNameInput().props('value')).toBe('');
    });
  });

  describe('submit', () => {
    describe('when the name is blank', () => {
      it('does not call the mutation', async () => {
        createComponent();
        triggerSubmit();
        await waitForPromises();

        expect(createSpendProfileHandler).not.toHaveBeenCalled();
      });
    });

    describe('when already saving', () => {
      it('does not call the mutation again', async () => {
        createComponent();
        enterName();
        triggerSubmit();
        triggerSubmit();
        await waitForPromises();

        expect(createSpendProfileHandler).toHaveBeenCalledTimes(1);
      });
    });

    describe('with a namespacePath', () => {
      it('passes namespacePath to the mutation', async () => {
        createComponent({ provide: { namespacePath: 'my-group' } });
        enterName();
        triggerSubmit();
        await waitForPromises();

        expect(createSpendProfileHandler).toHaveBeenCalledWith({
          input: expect.objectContaining({ namespacePath: 'my-group', organizationId: null }),
        });
      });
    });

    describe('with an organizationId', () => {
      const organizationId = 'gid://gitlab/Organizations::Organization/1';

      it('passes organizationId to the mutation', async () => {
        createComponent({ provide: { organizationId } });
        enterName();
        triggerSubmit();
        await waitForPromises();

        expect(createSpendProfileHandler).toHaveBeenCalledWith({
          input: expect.objectContaining({ namespacePath: null, organizationId }),
        });
      });
    });

    describe('when the mutation succeeds', () => {
      beforeEach(async () => {
        createComponent();
        enterName('  Engineering  ');
        triggerSubmit();
        await waitForPromises();
      });

      it('sends the trimmed name and sharedCapEnabled false', () => {
        expect(createSpendProfileHandler).toHaveBeenCalledWith({
          input: {
            namespacePath: null,
            organizationId: null,
            name: 'Engineering',
            sharedCapEnabled: false,
          },
        });
      });

      it('shows a success toast', () => {
        expect(toast).toHaveBeenCalledWith('Spend profile created.');
      });

      it('emits saved', () => {
        expect(wrapper.emitted('saved')).toHaveLength(1);
      });

      it('emits hidden to close the modal', () => {
        expect(wrapper.emitted('hidden')).toHaveLength(1);
      });

      it('resets the form', () => {
        expect(findNameInput().props('value')).toBe('');
      });
    });

    describe('when the mutation returns a payload error', () => {
      beforeEach(async () => {
        createSpendProfileHandler = jest.fn().mockResolvedValue(mockCreateSpendProfileErrors);
        createComponent();
        enterName();
        triggerSubmit();
        await waitForPromises();
      });

      it('shows the error message', () => {
        expect(findErrorAlert().text()).toBe('Name has already been taken');
      });

      it('keeps the entered name', () => {
        expect(findNameInput().props('value')).toBe('Engineering');
      });

      it('does not show a toast or emit saved', () => {
        expect(toast).not.toHaveBeenCalled();
        expect(wrapper.emitted('saved')).toBeUndefined();
      });

      it('logs the error and captures the exception', () => {
        expect(logError).toHaveBeenCalledWith(expect.any(Error));
        expect(captureException).toHaveBeenCalledWith(expect.any(Error));
      });
    });

    describe('when the mutation returns only empty payload errors', () => {
      beforeEach(async () => {
        createSpendProfileHandler = jest.fn().mockResolvedValue({
          data: {
            spendProfileCreate: {
              __typename: 'SpendProfileCreatePayload',
              spendProfile: null,
              errors: [''],
            },
          },
        });
        createComponent();
        enterName();
        triggerSubmit();
        await waitForPromises();
      });

      it('shows the generic error message', () => {
        expect(findErrorAlert().text()).toBe('An error occurred while creating the spend profile.');
      });
    });

    describe('when the mutation returns a null payload', () => {
      beforeEach(async () => {
        createSpendProfileHandler = jest
          .fn()
          .mockResolvedValue({ data: { spendProfileCreate: null } });
        createComponent();
        enterName();
        triggerSubmit();
        await waitForPromises();
      });

      it('shows the error message', () => {
        expect(findErrorAlert().text()).toBe('An error occurred while creating the spend profile.');
      });

      it('does not show a toast or emit saved', () => {
        expect(toast).not.toHaveBeenCalled();
        expect(wrapper.emitted('saved')).toBeUndefined();
      });
    });

    describe('when the mutation returns multiple payload errors', () => {
      beforeEach(async () => {
        createSpendProfileHandler = jest
          .fn()
          .mockResolvedValue(mockCreateSpendProfileMultipleErrors);
        createComponent();
        enterName();
        triggerSubmit();
        await waitForPromises();
      });

      it('shows the joined error messages', () => {
        expect(findErrorAlert().text()).toBe('First error Second error');
      });

      it('does not emit saved', () => {
        expect(wrapper.emitted('saved')).toBeUndefined();
      });
    });

    describe('when the mutation fails with a network error', () => {
      beforeEach(async () => {
        createSpendProfileHandler = jest.fn().mockRejectedValue(new Error('Network error'));
        createComponent();
        enterName();
        triggerSubmit();
        await waitForPromises();
      });

      it('shows the error message', () => {
        expect(findErrorAlert().text()).toBe('Network error');
      });

      it('does not show a toast or emit saved', () => {
        expect(toast).not.toHaveBeenCalled();
        expect(wrapper.emitted('saved')).toBeUndefined();
      });

      it('logs the error', () => {
        expect(logError).toHaveBeenCalledWith(expect.any(Error));
      });
    });
  });
});

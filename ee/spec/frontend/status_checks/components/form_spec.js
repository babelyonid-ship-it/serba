import { GlAlert, GlFormGroup, GlFormInput } from '@gitlab/ui';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import StatusCheckForm from 'ee/status_checks/components/status_check_form.vue';
import { NAME_TAKEN_SERVER_ERROR, URL_TAKEN_SERVER_ERROR } from 'ee/status_checks/constants';
import ProtectedBranchesSelector from 'ee/vue_shared/components/branches_selector/protected_branches_selector.vue';
import { stubComponent } from 'helpers/stub_component';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { TEST_PROTECTED_BRANCHES } from 'ee_jest/vue_shared/components/branches_selector/mock_data';

const projectId = '1';
const statusCheck = {
  protectedBranches: TEST_PROTECTED_BRANCHES,
  name: 'Foo',
  externalUrl: 'https://foo.com',
  sharedSecret: 'secret',
};
const sentryError = new Error('Network error');

describe('Status checks form', () => {
  let wrapper;

  const createWrapper = (props = {}) => {
    wrapper = shallowMountExtended(StatusCheckForm, {
      propsData: {
        projectId,
        ...props,
      },
      stubs: {
        GlFormGroup: stubComponent(GlFormGroup, {
          props: ['state', 'invalidFeedback'],
        }),
        GlFormInput: stubComponent(GlFormInput, {
          props: ['state', 'disabled', 'value'],
          template: `<input />`,
        }),
        BranchesSelect: stubComponent(ProtectedBranchesSelector),
      },
    });
  };

  const findForm = () => wrapper.find('form');
  const findNameInput = () => wrapper.findComponentByTestId('name');
  const findNameValidation = () => wrapper.findComponentByTestId('name-group');
  const findProtectedBranchesSelector = () => wrapper.findComponent(ProtectedBranchesSelector);
  const findUrlInput = () => wrapper.findComponentByTestId('url');
  const findUrlValidation = () => wrapper.findComponentByTestId('url-group');
  const findBranchesValidation = () => wrapper.findComponentByTestId('branches-group');
  const findSharedSecretInput = () => wrapper.findComponentByTestId('shared-secret');
  const findSharedSecretValidation = () => wrapper.findComponentByTestId('shared-secret');
  const findHmacEditButton = () => wrapper.findComponentByTestId('override-hmac');
  const findBranchesErrorAlert = () => wrapper.findComponent(GlAlert);

  const findValidations = () => [
    findNameValidation(),
    findUrlValidation(),
    findBranchesValidation(),
  ];
  const inputsAreValid = () => findValidations().every((x) => x.props('state'));

  describe('initialization', () => {
    describe('when no initial data is given', () => {
      beforeEach(() => {
        createWrapper();
      });

      it('shows empty inputs', () => {
        expect(inputsAreValid()).toBe(true);

        expect(findNameInput().props('value')).toBe('');

        expect(findProtectedBranchesSelector().props('selectedBranches')).toStrictEqual([]);

        expect(findProtectedBranchesSelector().props('multiple')).toBe(true);

        expect(findSharedSecretInput().exists()).toBe(true);

        expect(findUrlInput().props('value')).toBe('');

        expect(findHmacEditButton().exists()).toBe(false);
      });
    });

    describe('when initial data is given', () => {
      beforeEach(() => {
        createWrapper({ statusCheck });
      });

      it('shows filled inputs', () => {
        expect(inputsAreValid()).toBe(true);

        expect(findNameInput().props('value')).toBe(statusCheck.name);

        expect(findProtectedBranchesSelector().props('selectedBranches')).toStrictEqual(
          statusCheck.protectedBranches,
        );

        expect(findUrlInput().props('value')).toBe(statusCheck.externalUrl);
      });
    });
  });

  describe('validation', () => {
    it('shows the validation messages if invalid on submission', async () => {
      createWrapper({ branches: ['abc'] });

      await findForm().trigger('submit');

      expect(wrapper.emitted('submit')).toBe(undefined);
      expect(inputsAreValid()).toBe(false);
      expect(findNameValidation().props('invalidFeedback')).toBe('Please provide a name.');
      expect(findBranchesValidation().props('invalidFeedback')).toBe(
        'Select a valid target branch.',
      );
      expect(findUrlValidation().props('invalidFeedback')).toBe('Please provide a valid URL.');
    });

    describe.each`
      hmac     | description
      ${false} | ${'Provide a shared secret. This secret is used to authenticate requests for a status check using HMAC.'}
      ${true}  | ${'A secret is currently configured for this status check.'}
    `('when HMAC is $hmac', ({ hmac, description }) => {
      beforeEach(() => {
        createWrapper({
          statusCheck: { ...statusCheck, hmac },
        });
      });

      it('disables the HMAC secret field only if HMAC is enabled', () => {
        expect(Boolean(findSharedSecretInput().attributes('disabled'))).toBe(hmac);
        expect(findSharedSecretInput().attributes('description')).toBe(description);
      });
    });

    it('shows the invalid URL error if the URL is unsafe', async () => {
      createWrapper({
        statusCheck: { ...statusCheck, externalUrl: 'ftp://foo.com' },
      });

      await findForm().trigger('submit');

      expect(wrapper.emitted('submit')).toBe(undefined);
      expect(inputsAreValid()).toBe(false);
      expect(findUrlValidation().props('invalidFeedback')).toBe('Please provide a valid URL.');
    });

    it('shows the serverValidationErrors if given', async () => {
      createWrapper({
        serverValidationErrors: [NAME_TAKEN_SERVER_ERROR, URL_TAKEN_SERVER_ERROR],
        statusCheck,
      });

      await findForm().trigger('submit');

      expect(wrapper.emitted('submit')).toContainEqual([
        {
          branches: statusCheck.protectedBranches,
          name: statusCheck.name,
          url: statusCheck.externalUrl,
          sharedSecret: statusCheck.sharedSecret,
          overrideHmac: false,
        },
      ]);

      expect(inputsAreValid()).toBe(false);
      expect(findNameValidation().props('invalidFeedback')).toBe('Name is already taken.');
      expect(findUrlValidation().props('invalidFeedback')).toBe(
        'The specified external API is already in use by another status check.',
      );
    });

    it('does not show any errors if the values are valid', async () => {
      createWrapper({ statusCheck });

      await findForm().trigger('submit');

      expect(wrapper.emitted('submit')).toContainEqual([
        {
          branches: statusCheck.protectedBranches,
          name: statusCheck.name,
          url: statusCheck.externalUrl,
          sharedSecret: 'secret',
          overrideHmac: false,
        },
      ]);
      expect(inputsAreValid()).toBe(true);
    });
  });

  describe('branches error alert', () => {
    beforeEach(() => {
      jest.spyOn(Sentry, 'captureException');
      createWrapper();
    });

    it('sends the error to sentry', () => {
      findProtectedBranchesSelector().vm.$emit('api-error', {
        hasErrored: true,
        error: sentryError,
      });

      expect(Sentry.captureException.mock.calls[0][0]).toStrictEqual(sentryError);
    });

    it('shows the alert', async () => {
      expect(findBranchesErrorAlert().exists()).toBe(false);

      await findProtectedBranchesSelector().vm.$emit('api-error', {
        hasErrored: true,
        error: sentryError,
      });

      expect(findBranchesErrorAlert().exists()).toBe(true);
    });

    it('hides the alert if the apiError is reset', async () => {
      await findProtectedBranchesSelector().vm.$emit('api-error', {
        hasErrored: true,
        error: sentryError,
      });
      expect(findBranchesErrorAlert().exists()).toBe(true);

      await findProtectedBranchesSelector().vm.$emit('api-error', { hasErrored: false });
      expect(findBranchesErrorAlert().exists()).toBe(false);
    });

    it('only calls sentry once while the branches api is failing', () => {
      findProtectedBranchesSelector().vm.$emit('api-error', {
        hasErrored: true,
        error: sentryError,
      });
      findProtectedBranchesSelector().vm.$emit('api-error', {
        hasErrored: true,
        error: sentryError,
      });

      expect(Sentry.captureException.mock.calls).toEqual([[sentryError]]);
    });
  });

  describe('override hmac secret', () => {
    it('overrides existing shared secret', async () => {
      createWrapper({ statusCheck: { ...statusCheck, hmac: true } });

      expect(findHmacEditButton().exists()).toBe(true);
      expect(Boolean(findSharedSecretInput().attributes('disabled'))).toBe(true);
      expect(findHmacEditButton().props('disabled')).toBe(false);
      expect(findHmacEditButton().attributes('title')).toBe(
        'Enter a new value to overwrite the current secret.',
      );

      await findHmacEditButton().vm.$emit('click');

      expect(findHmacEditButton().props('disabled')).toBe(true);
      expect(Boolean(findSharedSecretInput().attributes('disabled'))).toBe(false);
      expect(findSharedSecretInput().attributes('description')).toBe(
        'Enter a new value to overwrite the current secret.',
      );

      await findForm().trigger('submit');

      expect(wrapper.emitted('submit')).toContainEqual([
        {
          branches: statusCheck.protectedBranches,
          name: statusCheck.name,
          url: statusCheck.externalUrl,
          sharedSecret: 'secret',
          overrideHmac: true,
        },
      ]);
    });

    it('validates shared secret with override enabled', async () => {
      createWrapper({ statusCheck: { ...statusCheck, sharedSecret: '', hmac: true } });

      await findForm().trigger('submit');

      expect(wrapper.emitted('submit')).toContainEqual([
        {
          branches: statusCheck.protectedBranches,
          name: statusCheck.name,
          url: statusCheck.externalUrl,
          sharedSecret: '',
          overrideHmac: false,
        },
      ]);
      expect(wrapper.emitted('submit')).toHaveLength(1);
      expect(findSharedSecretInput().props('state')).toBe(true);

      await findHmacEditButton().vm.$emit('click');

      await findForm().trigger('submit');

      expect(wrapper.emitted('submit')).toHaveLength(1);
      expect(findSharedSecretInput().props('state')).toBe(false);
    });
  });

  describe('shared secret validation', () => {
    describe('when shared secret exceeds 255 characters', () => {
      beforeEach(async () => {
        const longSecret = 'a'.repeat(256);

        createWrapper({
          statusCheck: { ...statusCheck, sharedSecret: longSecret },
        });

        await findForm().trigger('submit');
      });

      it('shows error', () => {
        expect(wrapper.emitted('submit')).toBe(undefined);

        expect(findSharedSecretValidation().props('state')).toBe(false);

        expect(findSharedSecretValidation().props('invalidFeedback')).toBe(
          'Shared secret cannot be longer than 255 characters.',
        );
      });
    });

    it('allows shared secret with exactly 255 characters', async () => {
      const validSecret = 'a'.repeat(255);
      createWrapper({
        statusCheck: { ...statusCheck, sharedSecret: validSecret },
      });

      await findForm().trigger('submit');

      expect(wrapper.emitted('submit')).toContainEqual([
        {
          branches: statusCheck.protectedBranches,
          name: statusCheck.name,
          url: statusCheck.externalUrl,
          sharedSecret: validSecret,
          overrideHmac: false,
        },
      ]);
      expect(findSharedSecretValidation().props('state')).toBe(true);
    });

    describe('when editing existing HMAC with secret exceeding 255 characters', () => {
      beforeEach(async () => {
        const longSecret = 'a'.repeat(256);

        createWrapper({
          statusCheck: { ...statusCheck, sharedSecret: longSecret, hmac: true },
        });

        await findHmacEditButton().vm.$emit('click');

        await findForm().trigger('submit');
      });

      it('shows length error', () => {
        expect(wrapper.emitted('submit')).toBe(undefined);

        expect(findSharedSecretValidation().props('state')).toBe(false);

        expect(findSharedSecretValidation().props('invalidFeedback')).toBe(
          'Shared secret cannot be longer than 255 characters.',
        );
      });
    });

    describe('when overriding HMAC with empty shared secret', () => {
      beforeEach(async () => {
        createWrapper({
          statusCheck: { ...statusCheck, sharedSecret: '', hmac: true },
        });

        await findHmacEditButton().vm.$emit('click');

        await findForm().trigger('submit');
      });

      it('shows error', () => {
        expect(wrapper.emitted('submit')).toBe(undefined);

        expect(findSharedSecretValidation().props('state')).toBe(false);

        expect(findSharedSecretValidation().props('invalidFeedback')).toBe(
          'Please provide a shared secret.',
        );
      });
    });

    describe('when shared secret is empty and not overriding HMAC', () => {
      beforeEach(async () => {
        createWrapper({
          statusCheck: { ...statusCheck, sharedSecret: '' },
        });

        await findForm().trigger('submit');
      });

      it('does not show error', () => {
        expect(wrapper.emitted('submit')).toContainEqual([
          {
            branches: statusCheck.protectedBranches,
            name: statusCheck.name,
            url: statusCheck.externalUrl,
            sharedSecret: '',
            overrideHmac: false,
          },
        ]);

        expect(findSharedSecretValidation().props('state')).toBe(true);
      });
    });

    describe('when not overriding HMAC', () => {
      let validSecret;

      beforeEach(async () => {
        validSecret = 'Test';

        createWrapper({
          statusCheck: { ...statusCheck, sharedSecret: validSecret },
        });

        await findForm().trigger('submit');
      });

      it('allows valid shared secret', () => {
        expect(wrapper.emitted('submit')).toContainEqual([
          {
            branches: statusCheck.protectedBranches,
            name: statusCheck.name,
            url: statusCheck.externalUrl,
            sharedSecret: validSecret,
            overrideHmac: false,
          },
        ]);

        expect(findSharedSecretValidation().props('state')).toBe(true);
      });
    });
  });
});

import { GlModal, GlSprintf } from '@gitlab/ui';
import Vue from 'vue';
import VueApollo from 'vue-apollo';
import createMockApollo from 'helpers/mock_apollo_helper';
import { stubComponent } from 'helpers/stub_component';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import ErrorsAlert from '~/vue_shared/components/errors_alert.vue';
import { typePolicies as globalTypePolicies } from '~/lib/graphql';
import { typePolicies } from 'ee/packages_and_registries/artifact_registry/graphql/cache_config';
import updateRepositoryMutation from 'ee/packages_and_registries/artifact_registry/graphql/mutations/update_repository.mutation.graphql';
import getRepositoryDetailQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_repository_detail.query.graphql';
import SigningKeyRotationActionModal from 'ee/packages_and_registries/artifact_registry/repositories/detail/signing_key_rotation_action_modal.vue';
import {
  ORGANIZATION_GID,
  mockDetailRepository,
  mockRepository,
  mockRepositoryPermissions,
  mockRepositoryResponse,
  mockUpdateRepositoryResponse,
  mockWrittenRepository,
} from '../../mock_data';

jest.mock('~/sentry/sentry_browser_wrapper');

Vue.use(VueApollo);

describe('ArtifactRegistrySigningKeyRotationActionModal', () => {
  let wrapper;
  let updateHandler;
  let detailHandler;

  const mockToast = { show: jest.fn() };
  const SETTINGS = {
    signingKeyId: 'key-a',
    signingKeyFingerprint: '0123456789ABCDEF0123456789ABCDEF6F093D8A',
    secondarySigningKeyId: 'key-b',
    secondarySigningKeyFingerprint: 'FEDCBA9876543210FEDCBA9876543210C4E08B27',
  };

  const createComponent = ({ action = 'swap', format = 'RPM', handler } = {}) => {
    updateHandler =
      handler ??
      jest
        .fn()
        .mockResolvedValue(mockUpdateRepositoryResponse({ repository: mockWrittenRepository() }));

    detailHandler = jest.fn().mockResolvedValue(
      mockRepositoryResponse(
        mockDetailRepository(mockRepository.format, {
          ...mockRepository,
          settings: null,
          rpmSettings: null,
          debianSettings: null,
          userPermissions: mockRepositoryPermissions(),
        }),
      ),
    );
    const mockApollo = createMockApollo(
      [
        [updateRepositoryMutation, updateHandler],
        [getRepositoryDetailQuery, detailHandler],
      ],
      {},
      { typePolicies: { ...globalTypePolicies, ...typePolicies } },
    );
    // The page keeps this read active; the swap refetches it in place.
    mockApollo.clients.defaultClient
      .watchQuery({
        query: getRepositoryDetailQuery,
        variables: { organizationId: ORGANIZATION_GID, name: mockRepository.name },
      })
      .subscribe(() => {});

    wrapper = shallowMountExtended(SigningKeyRotationActionModal, {
      apolloProvider: mockApollo,
      propsData: { action, repository: { name: 'rpm-releases', format }, settings: SETTINGS },
      mocks: { $toast: mockToast },
      stubs: { GlModal: stubComponent(GlModal), GlSprintf },
    });

    return waitForPromises();
  };

  const findModal = () => wrapper.findComponent(GlModal);
  const findBody = () => wrapper.findByTestId('signing-key-rotation-action-body');
  const findImpact = () => wrapper.findByTestId('signing-key-rotation-action-impact');
  const findErrors = () => wrapper.findComponent(ErrorsAlert);
  const confirm = async () => {
    findModal().vm.$emit('primary', { preventDefault: jest.fn() });
    await waitForPromises();
  };
  const sentInput = () => updateHandler.mock.calls[0][0].input;
  const isLoading = () => findModal().props('actionPrimary').attributes.loading;

  describe.each`
    format      | settingsField       | secondarySigningKeyId | body                                                                                                                                       | impact
    ${'RPM'}    | ${'rpmSettings'}    | ${'key-a'}            | ${'The registry signs new metadata with the key ending in 76543210C4E08B27. The key ending in 89ABCDEF6F093D8A becomes the secondary key'} | ${'You can swap back at any time.'}
    ${'DEBIAN'} | ${'debianSettings'} | ${null}               | ${'The registry signs every suite with the key ending in 76543210C4E08B27 only, and the rotation ends.'}                                   | ${'To undo, start a new rotation back to it.'}
  `(
    'swapping the keys of a $format repository',
    ({ format, settingsField, secondarySigningKeyId, body, impact }) => {
      beforeEach(async () => {
        await createComponent({ format });
      });

      it('asks to confirm with a confirm-variant action', () => {
        expect(findModal().props()).toMatchObject({
          visible: true,
          title: 'Swap signing keys?',
          actionPrimary: { text: 'Swap signing keys', attributes: { variant: 'confirm' } },
          actionCancel: { text: 'Cancel' },
        });
      });

      it('names the keys by the end of their fingerprints', () => {
        expect(findBody().text()).toContain(body);
        expect(findImpact().text()).toContain(impact);
      });

      describe('on confirm', () => {
        beforeEach(async () => {
          await confirm();
        });

        it('signs with the secondary key and sets the secondary for the format', () => {
          expect(sentInput()).toEqual({
            name: 'rpm-releases',
            [settingsField]: { signingKeyId: 'key-b', secondarySigningKeyId },
          });
        });

        it('refetches the repository read instead of evicting it', () => {
          expect(detailHandler).toHaveBeenCalledTimes(2);
        });

        it('reports the swap and closes', () => {
          expect(mockToast.show).toHaveBeenCalledWith('Signing keys swapped.');
          expect(wrapper.emitted('change')).toEqual([[null]]);
        });
      });
    },
  );

  describe('removing the secondary key', () => {
    beforeEach(async () => {
      await createComponent({ action: 'remove' });
    });

    it('asks to confirm with a confirm-variant action', () => {
      expect(findModal().props()).toMatchObject({
        title: 'Remove secondary key?',
        actionPrimary: { text: 'Remove secondary key', attributes: { variant: 'confirm' } },
      });
    });

    it('says the rotation ends and which key keeps signing', () => {
      expect(findBody().text()).toContain(
        'The key URL stops serving the key ending in 76543210C4E08B27, and the rotation ends. The registry keeps signing with the key ending in 89ABCDEF6F093D8A.',
      );
      expect(findImpact().text()).toContain(
        'Hosts that already imported both keys are not affected.',
      );
    });

    describe('on confirm', () => {
      beforeEach(async () => {
        await confirm();
      });

      it('clears the secondary key only', () => {
        expect(sentInput()).toEqual({
          name: 'rpm-releases',
          rpmSettings: { secondarySigningKeyId: null },
        });
      });

      it('reports the removal', () => {
        expect(mockToast.show).toHaveBeenCalledWith('Secondary key removed.');
      });
    });
  });

  describe('with no action', () => {
    beforeEach(async () => {
      await createComponent({ action: null });
    });

    it('hides the modal', () => {
      expect(findModal().props('visible')).toBe(false);
    });
  });

  describe('when the update returns errors', () => {
    beforeEach(async () => {
      await createComponent({
        handler: jest
          .fn()
          .mockResolvedValue(mockUpdateRepositoryResponse({ repository: null, errors: ['nope'] })),
      });
      await confirm();
    });

    it('does not re-read the repository, since nothing changed', () => {
      expect(detailHandler).toHaveBeenCalledTimes(1);
    });

    it('shows them in the modal and stays open, without reporting to Sentry', () => {
      expect(Sentry.captureException).not.toHaveBeenCalled();
      expect(findErrors().props('errors')).toEqual(['nope']);
      expect(wrapper.emitted('change')).toBeUndefined();
      expect(mockToast.show).not.toHaveBeenCalled();
    });

    it('stops loading', () => {
      expect(isLoading()).toBe(false);
    });

    describe('and the modal is reopened for another action', () => {
      beforeEach(async () => {
        await wrapper.setProps({ action: null });
        await wrapper.setProps({ action: 'remove' });
      });

      it('clears the earlier errors', () => {
        expect(findErrors().props('errors')).toEqual([]);
      });
    });
  });

  describe('when the update fails', () => {
    const failure = new Error('down');

    beforeEach(async () => {
      await createComponent({ handler: jest.fn().mockRejectedValue(failure) });
      await confirm();
    });

    it('reports the error to Sentry', () => {
      expect(Sentry.captureException).toHaveBeenCalledWith(
        expect.objectContaining({ message: expect.stringContaining('down') }),
      );
    });

    it('shows a generic message in the errors alert and stays open', () => {
      expect(findErrors().props('errors')).toEqual([
        'The signing keys could not be changed. Please try again.',
      ]);
      expect(wrapper.emitted('change')).toBeUndefined();
    });

    it('stops loading', () => {
      expect(isLoading()).toBe(false);
    });

    describe('and the modal is reopened for another action', () => {
      beforeEach(async () => {
        await wrapper.setProps({ action: null });
        await wrapper.setProps({ action: 'remove' });
      });

      it('clears the failure message', () => {
        expect(findErrors().props('errors')).toEqual([]);
      });
    });
  });

  describe('when the page re-read fails after a successful swap', () => {
    beforeEach(async () => {
      await createComponent();
      detailHandler.mockRejectedValue(new Error('read failed'));
      await confirm();
    });

    it('still reports the swap and closes, with no error and nothing sent to Sentry', () => {
      expect(detailHandler).toHaveBeenCalledTimes(2);
      expect(mockToast.show).toHaveBeenCalledWith('Signing keys swapped.');
      expect(wrapper.emitted('change')).toEqual([[null]]);
      expect(findErrors().props('errors')).toEqual([]);
      expect(Sentry.captureException).not.toHaveBeenCalled();
    });
  });

  describe('while the page re-reads the repository after a successful swap', () => {
    beforeEach(async () => {
      await createComponent();
      detailHandler.mockReturnValue(new Promise(() => {}));
      findModal().vm.$emit('primary', { preventDefault: jest.fn() });
      await waitForPromises();
    });

    it('keeps the confirm button loading and does not close yet', () => {
      expect(isLoading()).toBe(true);
      expect(mockToast.show).not.toHaveBeenCalled();
      expect(wrapper.emitted('change')).toBeUndefined();
    });
  });

  describe('while the update is pending', () => {
    let hideEvent;

    beforeEach(async () => {
      await createComponent({ handler: jest.fn().mockReturnValue(new Promise(() => {})) });
      findModal().vm.$emit('primary', { preventDefault: jest.fn() });
      findModal().vm.$emit('primary', { preventDefault: jest.fn() });
      hideEvent = { preventDefault: jest.fn() };
      findModal().vm.$emit('hide', hideEvent);
      await waitForPromises();
    });

    it('shows the primary action loading', () => {
      expect(isLoading()).toBe(true);
    });

    it('sends the update once', () => {
      expect(updateHandler).toHaveBeenCalledTimes(1);
    });

    it('keeps the modal open', () => {
      expect(hideEvent.preventDefault).toHaveBeenCalled();
    });
  });

  describe('as it closes after a Debian swap', () => {
    beforeEach(async () => {
      await createComponent({ format: 'DEBIAN' });
      await confirm();
      await wrapper.setProps({
        action: null,
        settings: {
          ...SETTINGS,
          signingKeyId: 'key-b',
          signingKeyFingerprint: SETTINGS.secondarySigningKeyFingerprint,
          secondarySigningKeyId: null,
          secondarySigningKeyFingerprint: null,
        },
      });
    });

    it('keeps the swap copy and keys it opened with through the fade-out', () => {
      expect(findModal().props()).toMatchObject({
        visible: false,
        title: 'Swap signing keys?',
        actionPrimary: { text: 'Swap signing keys' },
      });
      expect(findBody().text()).toContain(
        'The registry signs every suite with the key ending in 76543210C4E08B27 only',
      );
    });
  });

  describe('on dismissal', () => {
    beforeEach(async () => {
      await createComponent();
      findModal().vm.$emit('change', false);
    });

    it('clears the action', () => {
      expect(wrapper.emitted('change')).toEqual([[null]]);
    });
  });

  describe('once hidden', () => {
    beforeEach(async () => {
      await createComponent();
      findModal().vm.$emit('hidden');
    });

    it('passes hidden on, so the page can refocus the actions toggle', () => {
      expect(wrapper.emitted('hidden')).toHaveLength(1);
    });
  });
});

import { GlCollapsibleListbox, GlEmptyState, GlSkeletonLoader } from '@gitlab/ui';
import { MountingPortal } from 'portal-vue';
import Vue from 'vue';
import VueApollo from 'vue-apollo';
import createMockApollo from 'helpers/mock_apollo_helper';
import { stubComponent } from 'helpers/stub_component';
import waitForPromises from 'helpers/wait_for_promises';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import ErrorsAlert from '~/vue_shared/components/errors_alert.vue';
import updateRepositoryMutation from 'ee/packages_and_registries/artifact_registry/graphql/mutations/update_repository.mutation.graphql';
import getDebianSigningKeysQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_debian_signing_keys.query.graphql';
import getRepositoryDetailQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_repository_detail.query.graphql';
import getRpmSigningKeysQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_rpm_signing_keys.query.graphql';
import InstructionsDrawer from 'ee/packages_and_registries/artifact_registry/components/instructions_drawer.vue';
import SigningKeyRotationDrawer from 'ee/packages_and_registries/artifact_registry/repositories/detail/signing_key_rotation_drawer.vue';
import { createRouter } from 'ee/packages_and_registries/artifact_registry/router';
import {
  BASE_PATH,
  ORGANIZATION_GID,
  mockDebianSigningKey,
  mockDetailRepository,
  mockDebianSigningKeysResponse,
  mockRepositoryPermissions,
  mockRepositoryResponse,
  mockRpmSigningKey,
  mockRpmSigningKeysResponse,
  mockUpdateRepositoryResponse,
} from '../../mock_data';

jest.mock('~/sentry/sentry_browser_wrapper');

Vue.use(VueApollo);

describe('ArtifactRegistrySigningKeyRotationDrawer', () => {
  let wrapper;
  let rpmKeysHandler;
  let debianKeysHandler;
  let updateHandler;
  let detailHandler;
  const toast = { show: jest.fn() };

  const [RELEASE_KEY, LEGACY_KEY] =
    mockRpmSigningKeysResponse().data.organization.artifactCentral.rpmSigningKeys.nodes;
  const RPM_REPOSITORY = { name: 'rpm-releases', format: 'RPM' };

  const createComponent = ({
    open = true,
    repository = RPM_REPOSITORY,
    currentKeyId = RELEASE_KEY.id,
    rpmHandler = jest.fn().mockResolvedValue(mockRpmSigningKeysResponse()),
    debianHandler = jest.fn().mockResolvedValue(mockDebianSigningKeysResponse()),
    mutationHandler = jest.fn().mockResolvedValue(mockUpdateRepositoryResponse()),
  } = {}) => {
    rpmKeysHandler = rpmHandler;
    debianKeysHandler = debianHandler;
    updateHandler = mutationHandler;

    detailHandler = jest.fn().mockResolvedValue(
      mockRepositoryResponse(
        mockDetailRepository('RPM', {
          userPermissions: mockRepositoryPermissions(),
          settings: null,
          rpmSettings: null,
          debianSettings: null,
        }),
      ),
    );
    const apolloProvider = createMockApollo([
      [getRpmSigningKeysQuery, rpmKeysHandler],
      [getDebianSigningKeysQuery, debianKeysHandler],
      [updateRepositoryMutation, updateHandler],
      [getRepositoryDetailQuery, detailHandler],
    ]);
    // The repository page holds this read open, which is what a refetch re-runs.
    apolloProvider.clients.defaultClient
      .watchQuery({
        query: getRepositoryDetailQuery,
        variables: { organizationId: ORGANIZATION_GID, name: repository.name },
      })
      .subscribe(() => {});

    wrapper = mountExtended(SigningKeyRotationDrawer, {
      propsData: { open, repository, currentKeyId },
      apolloProvider,
      router: createRouter(BASE_PATH),
      provide: { organizationGid: ORGANIZATION_GID },
      mocks: { $toast: toast },
      stubs: {
        MountingPortal: stubComponent(MountingPortal, { name: 'MountingPortal' }),
      },
      attachTo: document.body,
    });
  };

  const findDrawer = () => wrapper.findComponent(InstructionsDrawer);
  const findContent = () => wrapper.findByTestId('signing-key-rotation-drawer');
  const findLoader = () => wrapper.findComponent(GlSkeletonLoader);
  const findUnavailable = () => wrapper.findByTestId('signing-key-rotation-unavailable');
  const findEmpty = () => wrapper.findComponent(GlEmptyState);
  const findSelect = () => wrapper.findComponent(GlCollapsibleListbox);
  const findStart = () => wrapper.findByTestId('signing-key-rotation-start');
  const findCancel = () => wrapper.findByTestId('signing-key-rotation-cancel');
  const findErrors = () => wrapper.findComponent(ErrorsAlert);
  const mutationInput = () => updateHandler.mock.calls[0][0].input;

  describe('while closed', () => {
    beforeEach(async () => {
      createComponent({ open: false });
      await waitForPromises();
    });

    it('renders no drawer content and reads no keys', () => {
      expect(findDrawer().props('open')).toBe(false);
      expect(findContent().exists()).toBe(false);
      expect(rpmKeysHandler).not.toHaveBeenCalled();
    });
  });

  describe('while the keys load', () => {
    beforeEach(() => {
      createComponent({ rpmHandler: jest.fn().mockReturnValue(new Promise(() => {})) });
    });

    it('names the drawer and shows a loader', () => {
      expect(findDrawer().props()).toMatchObject({ title: 'Rotate signing key', open: true });
      expect(findLoader().exists()).toBe(true);
      expect(findStart().exists()).toBe(false);
    });
  });

  describe('if the keys cannot be read', () => {
    beforeEach(async () => {
      createComponent({
        rpmHandler: jest
          .fn()
          .mockRejectedValueOnce(new Error('boom'))
          .mockReturnValue(new Promise(() => {})),
      });
      await waitForPromises();
    });

    it('says so and offers no start', () => {
      expect(findUnavailable().text()).toBe('Signing keys could not be loaded. Please try again.');
      expect(findStart().exists()).toBe(false);
    });

    describe('and the drawer is reopened to retry', () => {
      beforeEach(async () => {
        await wrapper.setProps({ open: false });
        await wrapper.setProps({ open: true });
        await waitForPromises();
      });

      it('shows the loader while the retry runs, not the old error', () => {
        expect(rpmKeysHandler).toHaveBeenCalledTimes(2);
        expect(findLoader().exists()).toBe(true);
        expect(findUnavailable().exists()).toBe(false);
      });
    });
  });

  describe('after a successful read, reopened and the read fails', () => {
    beforeEach(async () => {
      createComponent({
        rpmHandler: jest
          .fn()
          .mockResolvedValueOnce(mockRpmSigningKeysResponse())
          .mockRejectedValue(new Error('boom')),
      });
      await waitForPromises();
      await wrapper.setProps({ open: false });
      await wrapper.setProps({ open: true });
      await waitForPromises();
    });

    it('shows the error instead of the keys it read before', () => {
      expect(rpmKeysHandler).toHaveBeenCalledTimes(2);
      expect(findUnavailable().exists()).toBe(true);
      expect(findSelect().exists()).toBe(false);
    });
  });

  describe('after a successful read, reopened while it reads again', () => {
    beforeEach(async () => {
      createComponent({
        rpmHandler: jest
          .fn()
          .mockResolvedValueOnce(mockRpmSigningKeysResponse())
          .mockReturnValue(new Promise(() => {})),
      });
      await waitForPromises();
      await wrapper.setProps({ open: false });
      await wrapper.setProps({ open: true });
      await waitForPromises();
    });

    it('keeps showing the keys it has, with no loader', () => {
      expect(findLoader().exists()).toBe(false);
      expect(findSelect().exists()).toBe(true);
    });
  });

  describe('with only the current key', () => {
    beforeEach(async () => {
      createComponent({
        rpmHandler: jest
          .fn()
          .mockResolvedValue(mockRpmSigningKeysResponse({ nodes: [RELEASE_KEY] })),
      });
      await waitForPromises();
    });

    it('explains that a second key is needed and links to the Repositories page', () => {
      expect(findEmpty().props()).toMatchObject({
        compact: true,
        title: 'No other signing key',
        primaryButtonText: 'Go to Repositories',
        primaryButtonLink: `${BASE_PATH}/`,
      });
      expect(findEmpty().props('description')).toContain('you need a second signing key');
      expect(findSelect().exists()).toBe(false);
      expect(findStart().exists()).toBe(false);
    });
  });

  describe('with other keys', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('reads the keys of the repository format', () => {
      expect(rpmKeysHandler).toHaveBeenCalledWith({ organizationId: ORGANIZATION_GID, first: 20 });
      expect(debianKeysHandler).not.toHaveBeenCalled();
    });

    it('offers every key but the current one, preselecting the first', () => {
      expect(
        findSelect()
          .props('items')
          .map(({ value }) => value),
      ).toEqual([LEGACY_KEY.id]);
      expect(findSelect().props()).toMatchObject({
        selected: LEGACY_KEY.id,
        toggleText: 'legacy-key',
      });
    });

    describe('and Start rotation is selected', () => {
      beforeEach(async () => {
        await findStart().trigger('click');
        await waitForPromises();
      });

      it('refetches the repository the page reads', () => {
        expect(detailHandler).toHaveBeenCalledTimes(2);
      });

      it('sets the chosen key as the secondary key', () => {
        expect(mutationInput()).toEqual({
          name: 'rpm-releases',
          rpmSettings: { secondarySigningKeyId: LEGACY_KEY.id },
        });
      });

      it('confirms with a toast and reports the start', () => {
        expect(toast.show).toHaveBeenCalledWith('Key rotation started.');
        expect(wrapper.emitted('started')).toHaveLength(1);
      });
    });

    describe('and the registry refuses the key', () => {
      beforeEach(async () => {
        updateHandler.mockResolvedValue(
          mockUpdateRepositoryResponse({ repository: null, errors: ['signing key not found'] }),
        );
        await findStart().trigger('click');
        await waitForPromises();
      });

      it('shows the errors in the drawer and reports no start', () => {
        expect(findErrors().props('errors')).toEqual(['signing key not found']);
        expect(wrapper.emitted('started')).toBeUndefined();
        expect(toast.show).not.toHaveBeenCalled();
      });

      it('reports nothing to Sentry, since the registry answered', () => {
        expect(Sentry.captureException).not.toHaveBeenCalled();
      });

      it('does not re-read the repository, since nothing changed', () => {
        expect(detailHandler).toHaveBeenCalledTimes(1);
      });
    });

    describe('and the page re-read fails after the start', () => {
      beforeEach(async () => {
        detailHandler.mockRejectedValue(new Error('read failed'));
        await findStart().trigger('click');
        await waitForPromises();
      });

      it('still reports the start, with no error and nothing sent to Sentry', () => {
        expect(detailHandler).toHaveBeenCalledTimes(2);
        expect(toast.show).toHaveBeenCalledWith('Key rotation started.');
        expect(wrapper.emitted('started')).toHaveLength(1);
        expect(findErrors().props('errors')).toEqual([]);
        expect(Sentry.captureException).not.toHaveBeenCalled();
      });
    });

    describe('and the request fails', () => {
      beforeEach(async () => {
        updateHandler.mockRejectedValue(new Error('network'));
        await findStart().trigger('click');
        await waitForPromises();
      });

      it('shows the failure in the errors alert and reports no start', () => {
        expect(findErrors().props('errors')).toEqual([
          'The key rotation could not be started. Please try again.',
        ]);
        expect(wrapper.emitted('started')).toBeUndefined();
      });

      it('reports the error to Sentry', () => {
        expect(Sentry.captureException).toHaveBeenCalledTimes(1);
        expect(Sentry.captureException.mock.calls[0][0].message).toContain('network');
      });
    });

    describe('and the request is rate limited', () => {
      beforeEach(async () => {
        updateHandler.mockResolvedValue({
          errors: [{ message: 'Too many requests.', extensions: { retry_after: 30 } }],
        });
        await findStart().trigger('click');
        await waitForPromises();
      });

      it('shows the generic message and reports nothing to Sentry', () => {
        expect(findErrors().props('errors')).toEqual([
          'The key rotation could not be started. Please try again.',
        ]);
        expect(Sentry.captureException).not.toHaveBeenCalled();
      });
    });

    describe('while the rotation is starting', () => {
      beforeEach(async () => {
        updateHandler.mockReturnValue(new Promise(() => {}));
        await findStart().trigger('click');
      });

      it('shows Start as loading and disables Cancel', () => {
        expect(wrapper.findComponentByTestId('signing-key-rotation-start').props('loading')).toBe(
          true,
        );
        expect(wrapper.findComponentByTestId('signing-key-rotation-cancel').props('disabled')).toBe(
          true,
        );
      });
    });

    describe('while the page re-reads the repository after the start', () => {
      beforeEach(async () => {
        detailHandler.mockReturnValue(new Promise(() => {}));
        await findStart().trigger('click');
        await waitForPromises();
      });

      it('keeps Start loading and reports no start until the page has the new key', () => {
        expect(updateHandler).toHaveBeenCalledTimes(1);
        expect(wrapper.findComponentByTestId('signing-key-rotation-start').props('loading')).toBe(
          true,
        );
        expect(wrapper.emitted('started')).toBeUndefined();
      });
    });

    describe.each`
      case                         | settle                                                                                                         | expected
      ${'the registry refuses it'} | ${(resolve) => resolve(mockUpdateRepositoryResponse({ repository: null, errors: ['signing key not found'] }))} | ${'signing key not found'}
      ${'the request fails'}       | ${(resolve, reject) => reject(new Error('network'))}                                                           | ${'The key rotation could not be started. Please try again.'}
    `('if the drawer closes while starting and $case', ({ settle, expected }) => {
      beforeEach(async () => {
        let resolveUpdate;
        let rejectUpdate;
        updateHandler.mockReturnValue(
          new Promise((resolve, reject) => {
            resolveUpdate = resolve;
            rejectUpdate = reject;
          }),
        );
        await findStart().trigger('click');
        await wrapper.setProps({ open: false });
        settle(resolveUpdate, rejectUpdate);
        await waitForPromises();
      });

      it('reports the failure in a toast', () => {
        expect(toast.show.mock.calls).toEqual([[expected]]);
      });

      describe('and the drawer reopens', () => {
        beforeEach(async () => {
          await wrapper.setProps({ open: true });
        });

        it('shows no stale error', () => {
          expect(findErrors().props('errors')).toEqual([]);
        });
      });
    });

    describe('and Cancel is selected', () => {
      beforeEach(async () => {
        await findCancel().trigger('click');
      });

      it('asks to close without a request', () => {
        expect(wrapper.emitted('close')).toHaveLength(1);
        expect(updateHandler).not.toHaveBeenCalled();
      });
    });
  });

  describe('with several other keys', () => {
    const THIRD_KEY = mockRpmSigningKey({
      id: '01937b2e-0000-7000-8000-000000000903',
      name: 'third-key',
      fingerprint: '00112233445566778899AABBCCDDEEFF00112233',
      default: false,
    });

    beforeEach(async () => {
      createComponent({
        rpmHandler: jest
          .fn()
          .mockResolvedValue(
            mockRpmSigningKeysResponse({ nodes: [RELEASE_KEY, LEGACY_KEY, THIRD_KEY] }),
          ),
        mutationHandler: jest
          .fn()
          .mockResolvedValue(
            mockUpdateRepositoryResponse({ repository: null, errors: ['signing key not found'] }),
          ),
      });
      await waitForPromises();
      findSelect().vm.$emit('select', THIRD_KEY.id);
      await findStart().trigger('click');
      await waitForPromises();
    });

    it('keeps the choice and the errors while open', () => {
      expect(findSelect().props('selected')).toBe(THIRD_KEY.id);
      expect(findErrors().props('errors')).toEqual(['signing key not found']);
    });

    describe('and the drawer closes and reopens', () => {
      beforeEach(async () => {
        await wrapper.setProps({ open: false });
        await wrapper.setProps({ open: true });
        await waitForPromises();
      });

      it('clears the errors and preselects the first other key again', () => {
        expect(findErrors().props('errors')).toEqual([]);
        expect(findSelect().props('selected')).toBe(LEGACY_KEY.id);
      });
    });
  });

  describe('for a Debian repository', () => {
    beforeEach(async () => {
      createComponent({
        repository: { name: 'apt-releases', format: 'DEBIAN' },
        currentKeyId: mockDebianSigningKey().id,
        debianHandler: jest.fn().mockResolvedValue(
          mockDebianSigningKeysResponse({
            nodes: [
              mockDebianSigningKey(),
              mockDebianSigningKey({ id: 'debian-key-2', name: 'apt-key-2', default: false }),
              mockDebianSigningKey({ id: 'debian-key-3', name: 'apt-key-3', default: false }),
            ],
          }),
        ),
      });
      await waitForPromises();
      findSelect().vm.$emit('select', 'debian-key-3');
      await findStart().trigger('click');
      await waitForPromises();
    });

    it('reads Debian keys and sends debianSettings', () => {
      expect(rpmKeysHandler).not.toHaveBeenCalled();
      expect(mutationInput()).toEqual({
        name: 'apt-releases',
        debianSettings: { secondarySigningKeyId: 'debian-key-3' },
      });
    });
  });
});

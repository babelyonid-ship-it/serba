import { GlAlert, GlDisclosureDropdown, GlDisclosureDropdownItem } from '@gitlab/ui';
import { MountingPortal } from 'portal-vue';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import { stubComponent } from 'helpers/stub_component';
import waitForPromises from 'helpers/wait_for_promises';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import DynamicPanel from '~/vue_shared/components/dynamic_panel.vue';
import ErrorsAlert from '~/vue_shared/components/errors_alert.vue';
import SigningKeyForm from 'ee/packages_and_registries/artifact_registry/repositories/signing_keys/signing_key_form.vue';
import SigningKeyDeleteModal from 'ee/packages_and_registries/artifact_registry/repositories/signing_keys/signing_key_delete_modal.vue';
import SigningKeysPanel from 'ee/packages_and_registries/artifact_registry/repositories/signing_keys/signing_keys_panel.vue';
import getDebianSigningKeysQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_debian_signing_keys.query.graphql';
import getRpmSigningKeysQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_rpm_signing_keys.query.graphql';
import createDebianSigningKeyMutation from 'ee/packages_and_registries/artifact_registry/graphql/mutations/create_debian_signing_key.mutation.graphql';
import createRpmSigningKeyMutation from 'ee/packages_and_registries/artifact_registry/graphql/mutations/create_rpm_signing_key.mutation.graphql';
import deleteDebianSigningKeyMutation from 'ee/packages_and_registries/artifact_registry/graphql/mutations/delete_debian_signing_key.mutation.graphql';
import deleteRpmSigningKeyMutation from 'ee/packages_and_registries/artifact_registry/graphql/mutations/delete_rpm_signing_key.mutation.graphql';
import setDefaultDebianSigningKeyMutation from 'ee/packages_and_registries/artifact_registry/graphql/mutations/set_default_debian_signing_key.mutation.graphql';
import setDefaultRpmSigningKeyMutation from 'ee/packages_and_registries/artifact_registry/graphql/mutations/set_default_rpm_signing_key.mutation.graphql';
import {
  ORGANIZATION_GID,
  REGISTRY_ID,
  mockArtifactRegistryResponse,
  mockCreateDebianSigningKeyResponse,
  mockCreateRpmSigningKeyResponse,
  mockDebianSigningKey,
  mockDebianSigningKeysResponse,
  mockDeleteDebianSigningKeyResponse,
  mockDeleteRpmSigningKeyResponse,
  mockDeniedNamespacePermissions,
  mockNamespacePermissions,
  mockRpmSigningKey,
  mockRpmSigningKeysResponse,
  mockSetDefaultDebianSigningKeyResponse,
  mockSetDefaultRpmSigningKeyResponse,
} from '../../mock_data';

jest.mock('~/sentry/sentry_browser_wrapper');

Vue.use(VueApollo);

const FIRST_PAGE = { organizationId: ORGANIZATION_GID, first: 10 };

describe('ArtifactRegistrySigningKeysPanel', () => {
  let wrapper;
  let signingKeysHandler;
  let debianSigningKeysHandler;
  let setDefaultMutationHandler;
  let deleteMutationHandler;
  let debianSetDefaultMutationHandler;
  let debianDeleteMutationHandler;
  let mockApollo;
  const toast = { show: jest.fn() };

  const createComponent = ({
    open = true,
    permissions = null,
    addKeyFormat = null,
    formats = null,
    provide = {},
    glFeatures = { artifactRegistryGoDebianRpm: true },
    handler = jest.fn().mockResolvedValue(mockRpmSigningKeysResponse()),
    debianHandler = jest.fn().mockResolvedValue(mockDebianSigningKeysResponse()),
    setDefaultHandler = jest.fn().mockResolvedValue(mockSetDefaultRpmSigningKeyResponse()),
    deleteHandler = jest.fn().mockResolvedValue(mockDeleteRpmSigningKeyResponse()),
    debianSetDefaultHandler = jest.fn().mockResolvedValue(mockSetDefaultDebianSigningKeyResponse()),
    debianDeleteHandler = jest.fn().mockResolvedValue(mockDeleteDebianSigningKeyResponse()),
  } = {}) => {
    signingKeysHandler = handler;
    debianSigningKeysHandler = debianHandler;
    setDefaultMutationHandler = setDefaultHandler;
    deleteMutationHandler = deleteHandler;
    debianSetDefaultMutationHandler = debianSetDefaultHandler;
    debianDeleteMutationHandler = debianDeleteHandler;
    mockApollo = createControlledMockApollo([
      [getRpmSigningKeysQuery, signingKeysHandler],
      [getDebianSigningKeysQuery, debianSigningKeysHandler],
      [createRpmSigningKeyMutation, mockCreateRpmSigningKeyResponse()],
      [createDebianSigningKeyMutation, mockCreateDebianSigningKeyResponse()],
      [setDefaultRpmSigningKeyMutation, setDefaultMutationHandler],
      [deleteRpmSigningKeyMutation, deleteMutationHandler],
      [setDefaultDebianSigningKeyMutation, debianSetDefaultMutationHandler],
      [deleteDebianSigningKeyMutation, debianDeleteMutationHandler],
    ]);

    wrapper = mountExtended(SigningKeysPanel, {
      propsData: { open, permissions, addKeyFormat, formats },
      apolloProvider: mockApollo.apolloProvider,
      provide: { organizationGid: ORGANIZATION_GID, glFeatures, ...provide },
      mocks: { $toast: toast },
      stubs: {
        MountingPortal: stubComponent(MountingPortal, { name: 'MountingPortal' }),
        SigningKeyDeleteModal: stubComponent(SigningKeyDeleteModal),
      },
      attachTo: document.body,
    });
  };

  const findDynamicPanel = () => wrapper.findComponent(DynamicPanel);
  const findPanel = () => wrapper.findByTestId('signing-keys-panel');
  const findHeading = () => findPanel().find('h2');
  const findDescription = () => wrapper.findByTestId('signing-keys-description');
  const findCard = () => wrapper.findComponentByTestId('signing-keys-card');
  const findAlert = () => wrapper.findComponent(GlAlert);
  const findCloseButton = () => wrapper.findByTestId('panel-close-button');
  const findPrevButton = () => wrapper.findByTestId('prevButton');
  const findNextButton = () => wrapper.findByTestId('nextButton');
  const findKeyNames = () =>
    wrapper.findAllByTestId('signing-key-name').wrappers.map((w) => w.text());

  const answerPendingRead = async (data) => {
    await waitForPromises();
    await mockApollo.resolveQuery(getRpmSigningKeysQuery, data);
  };
  const failPendingRead = async (error) => {
    await waitForPromises();
    await mockApollo.rejectQuery(getRpmSigningKeysQuery, error);
  };
  const reopen = async () => {
    await wrapper.setProps({ open: false });
    await wrapper.setProps({ open: true });
  };
  const findAddButton = () => wrapper.findByRole('button', { name: 'Add RPM key' });
  const findForm = () => wrapper.findComponent(SigningKeyForm);
  const pressEscape = () =>
    document.dispatchEvent(
      new KeyboardEvent('keydown', { key: 'Escape', keyCode: 27, bubbles: true }),
    );

  describe('when closed', () => {
    beforeEach(async () => {
      createComponent({ open: false });
      await waitForPromises();
    });

    it('renders no panel', () => {
      expect(findDynamicPanel().exists()).toBe(false);
    });

    it('does not query the keys', () => {
      expect(signingKeysHandler).not.toHaveBeenCalled();
    });

    it('ignores Escape', () => {
      pressEscape();

      expect(wrapper.emitted('close')).toBeUndefined();
    });
  });

  describe('while the keys load', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('renders the RPM card in its loading state', () => {
      expect(signingKeysHandler).toHaveBeenCalledTimes(1);
      expect(findCard().props()).toMatchObject({ title: 'RPM', isLoading: true });
      expect(findAlert().exists()).toBe(false);
    });
  });

  describe('when open with signing keys', () => {
    beforeEach(async () => {
      createComponent();
      await answerPendingRead();
    });

    it('is a region named by its heading', () => {
      expect(findHeading().text()).toBe('Signing keys');
      expect(findPanel().attributes('role')).toBe('region');
      expect(findPanel().attributes('aria-labelledby')).toBe(findHeading().attributes('id'));
    });

    it('queries the first page of keys of the organization', () => {
      expect(signingKeysHandler).toHaveBeenCalledWith(FIRST_PAGE);
    });

    it('describes what the keys are for', () => {
      expect(findDescription().text()).toBe(
        "Hosted repositories sign their metadata with a key for their format. New hosted repositories use that format's default key.",
      );
    });

    it('hands the keys to the RPM card', () => {
      expect(findCard().props()).toMatchObject({
        title: 'RPM',
        caption: 'RPM signing keys',
        emptyText: 'There are no RPM signing keys yet. Hosted RPM repositories need a signing key.',
        isLoading: false,
        signingKeys: mockRpmSigningKeysResponse().data.organization.artifactCentral.rpmSigningKeys,
      });
      expect(wrapper.findAllByTestId('signing-key-name')).toHaveLength(2);
    });

    describe('when its Close button is pressed', () => {
      beforeEach(async () => {
        await findCloseButton().trigger('click');
      });

      it('emits close', () => {
        expect(wrapper.emitted('close')).toEqual([[]]);
      });
    });

    it('emits close on Escape', () => {
      pressEscape();

      expect(wrapper.emitted('close')).toEqual([[]]);
    });

    it('leaves other keys alone', () => {
      document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter' }));

      expect(wrapper.emitted('close')).toBeUndefined();
    });

    it.each(['input', 'textarea', 'select'])('leaves Escape to a focused %s', (tag) => {
      const field = document.createElement(tag);
      document.body.appendChild(field);
      field.focus();

      pressEscape();

      expect(wrapper.emitted('close')).toBeUndefined();

      field.remove();
    });

    it('leaves Escape to an open modal', () => {
      document.body.classList.add('modal-open');

      pressEscape();

      expect(wrapper.emitted('close')).toBeUndefined();

      document.body.classList.remove('modal-open');
    });

    it('leaves Escape to an open drawer', () => {
      const drawer = document.createElement('aside');
      drawer.classList.add('gl-drawer');
      document.body.appendChild(drawer);

      pressEscape();

      expect(wrapper.emitted('close')).toBeUndefined();

      drawer.remove();
    });
  });

  it('reads the keys again each time it opens', async () => {
    const renamedKeys = mockRpmSigningKeysResponse({
      nodes: [mockRpmSigningKey({ name: 'renamed-key' })],
    });
    createComponent({
      handler: jest
        .fn()
        .mockResolvedValueOnce(mockRpmSigningKeysResponse())
        .mockResolvedValueOnce(renamedKeys),
    });
    await answerPendingRead();

    await reopen();

    expect(findCard().props('isLoading')).toBe(false);

    await answerPendingRead();

    expect(signingKeysHandler).toHaveBeenCalledTimes(2);
    expect(findKeyNames()).toEqual(['renamed-key']);
  });

  describe('pagination', () => {
    const secondPage = mockRpmSigningKeysResponse({
      nodes: [mockRpmSigningKey({ name: 'second-page-key' })],
      hasPreviousPage: true,
    });

    beforeEach(async () => {
      createComponent({
        handler: jest
          .fn()
          .mockResolvedValueOnce(mockRpmSigningKeysResponse({ hasNextPage: true }))
          .mockResolvedValue(secondPage),
      });
      await answerPendingRead();
    });

    it('fetches the next page after the end cursor', async () => {
      await findNextButton().trigger('click');
      await answerPendingRead();

      expect(signingKeysHandler).toHaveBeenLastCalledWith({
        ...FIRST_PAGE,
        after: 'end-cursor',
      });
      expect(findKeyNames()).toEqual(['second-page-key']);
    });

    it('disables the pagination while a page loads', async () => {
      await findNextButton().trigger('click');
      await waitForPromises();

      expect(findCard().props('paginationDisabled')).toBe(true);
    });

    it('fetches the previous page before the start cursor', async () => {
      await findNextButton().trigger('click');
      await answerPendingRead();

      await findPrevButton().trigger('click');
      await answerPendingRead();

      expect(signingKeysHandler).toHaveBeenLastCalledWith({
        organizationId: ORGANIZATION_GID,
        last: 10,
        before: 'start-cursor',
      });
    });

    describe('when it reopens', () => {
      beforeEach(async () => {
        await findNextButton().trigger('click');
        await answerPendingRead();
        await reopen();
        await answerPendingRead();
      });

      it('returns to the first page', () => {
        expect(signingKeysHandler).toHaveBeenCalledTimes(3);
        expect(signingKeysHandler).toHaveBeenLastCalledWith(FIRST_PAGE);
      });
    });
  });

  describe('when there are no keys', () => {
    beforeEach(async () => {
      createComponent({
        handler: jest.fn().mockResolvedValue(mockRpmSigningKeysResponse({ nodes: [] })),
      });
      await answerPendingRead();
    });

    it('renders the empty state of the card', () => {
      expect(wrapper.findByTestId('crud-empty').text()).toBe(
        'There are no RPM signing keys yet. Hosted RPM repositories need a signing key.',
      );
    });
  });

  describe('when the keys cannot be read', () => {
    describe.each`
      case                      | settle
      ${'the field is null'}    | ${() => answerPendingRead(mockArtifactRegistryResponse({ __typename: 'ArtifactCentral', id: REGISTRY_ID, rpmSigningKeys: null }))}
      ${'the registry is null'} | ${() => answerPendingRead(mockArtifactRegistryResponse(null))}
      ${'the query fails'}      | ${() => failPendingRead(new Error('GraphQL error'))}
    `('when $case', ({ settle }) => {
      beforeEach(async () => {
        createComponent();
        await settle();
      });

      it('shows an alert instead of the card', () => {
        expect(findCard().exists()).toBe(false);
        expect(findAlert().props()).toMatchObject({ variant: 'danger', dismissible: false });
        expect(findAlert().text()).toBe('RPM signing keys could not be loaded. Please try again.');
      });
    });
  });

  describe('when a read fails after the keys loaded once', () => {
    beforeEach(async () => {
      createComponent();
      await answerPendingRead();
    });

    it('shows the alert instead of the old keys on reopen', async () => {
      await reopen();
      await failPendingRead(new Error('Artifact Registry is down'));

      expect(findAlert().text()).toBe('RPM signing keys could not be loaded. Please try again.');
      expect(findCard().exists()).toBe(false);
    });
  });

  describe('when the next page cannot be read', () => {
    beforeEach(async () => {
      createComponent({
        handler: jest.fn().mockResolvedValue(mockRpmSigningKeysResponse({ hasNextPage: true })),
      });
      await answerPendingRead();
      findNextButton().element.focus();
      await findNextButton().trigger('click');
      await failPendingRead(new Error('Artifact Registry is down'));
      await nextTick();
    });

    it('moves focus to the panel', () => {
      expect(findAlert().text()).toBe('RPM signing keys could not be loaded. Please try again.');
      expect(document.activeElement).toBe(findPanel().element);
    });
  });

  describe('when a read fails while focus is outside the panel', () => {
    let outside;

    beforeEach(async () => {
      outside = document.createElement('button');
      document.body.appendChild(outside);
      createComponent();
      await nextTick();
      outside.focus();
      await failPendingRead(new Error('Artifact Registry is down'));
      await nextTick();
    });

    afterEach(() => {
      outside.remove();
    });

    it('leaves focus where it is', () => {
      expect(document.activeElement).toBe(outside);
    });
  });

  describe('when it unmounts', () => {
    let keydownListener;
    let removeEventListenerSpy;

    beforeEach(() => {
      const addEventListenerSpy = jest.spyOn(document, 'addEventListener');
      removeEventListenerSpy = jest.spyOn(document, 'removeEventListener');
      createComponent();
      [, keydownListener] = addEventListenerSpy.mock.calls.find(([type]) => type === 'keydown');

      wrapper.destroy();
    });

    it('stops listening for Escape', () => {
      expect(removeEventListenerSpy).toHaveBeenCalledWith('keydown', keydownListener);
    });
  });

  describe('when it opens', () => {
    beforeEach(async () => {
      createComponent({ open: false });
      await wrapper.setProps({ open: true });
      await nextTick();
    });

    it('moves focus into the panel', () => {
      expect(document.activeElement).toBe(findPanel().element);
    });
  });

  describe('adding an RPM key', () => {
    const createWithForm = async (options = {}) => {
      createComponent({ permissions: mockNamespacePermissions(), ...options });
      await answerPendingRead();
      await findAddButton().trigger('click');
    };
    const createKey = async () => {
      await findForm().find('input').setValue('release-key');
      await wrapper.findByTestId('rpm-signing-key-form').trigger('submit');
      await mockApollo.resolveMutation(createRpmSigningKeyMutation);
    };

    describe.each`
      case                                              | permissions                         | isRegistryReadOnly | isRegistryDeleteBlocked | canAdd
      ${'the viewer can create repositories'}           | ${mockNamespacePermissions()}       | ${false}           | ${false}                | ${true}
      ${'the viewer cannot'}                            | ${mockDeniedNamespacePermissions()} | ${false}           | ${false}                | ${false}
      ${'permissions are unknown'}                      | ${null}                             | ${false}           | ${false}                | ${false}
      ${'the registry is read-only but serves deletes'} | ${mockNamespacePermissions()}       | ${true}            | ${false}                | ${false}
      ${'the registry is suspended'}                    | ${mockNamespacePermissions()}       | ${true}            | ${true}                 | ${false}
    `('when $case', ({ permissions, isRegistryReadOnly, isRegistryDeleteBlocked, canAdd }) => {
      beforeEach(async () => {
        createComponent({ permissions, provide: { isRegistryReadOnly, isRegistryDeleteBlocked } });
        await answerPendingRead();
      });

      it(`is offered: ${canAdd}`, () => {
        expect(findCard().props('canAdd')).toBe(canAdd);
      });
    });

    describe('when a key is created', () => {
      beforeEach(async () => {
        await createWithForm();
        await createKey();
        await answerPendingRead();
      });

      it('closes the form', () => {
        expect(findForm().exists()).toBe(false);
      });

      it('announces the key once', () => {
        expect(toast.show).toHaveBeenCalledTimes(1);
      });

      it('refreshes the keys', () => {
        expect(signingKeysHandler).toHaveBeenCalledTimes(2);
      });

      it('emits key-created with the new key', () => {
        expect(wrapper.emitted('key-created')).toEqual([
          [{ format: 'RPM', signingKey: expect.objectContaining(mockRpmSigningKey()) }],
        ]);
      });
    });

    it('refreshes the page it is on', async () => {
      createComponent({
        permissions: mockNamespacePermissions(),
        handler: jest.fn().mockResolvedValue(mockRpmSigningKeysResponse({ hasNextPage: true })),
      });
      await answerPendingRead();
      await findNextButton().trigger('click');
      await answerPendingRead();

      await findAddButton().trigger('click');
      await createKey();
      await answerPendingRead();

      expect(signingKeysHandler).toHaveBeenCalledTimes(3);
      expect(signingKeysHandler).toHaveBeenLastCalledWith({ ...FIRST_PAGE, after: 'end-cursor' });
    });

    describe('when the panel closes before the key is saved', () => {
      beforeEach(async () => {
        await createWithForm();
        await findForm().find('input').setValue('new-key');
        await wrapper.findByTestId('rpm-signing-key-form').trigger('submit');
        await waitForPromises();
        await wrapper.setProps({ open: false });
        await mockApollo.resolveMutation(createRpmSigningKeyMutation);
        await waitForPromises();
      });

      it('announces the key', () => {
        expect(findForm().exists()).toBe(false);
        expect(toast.show).toHaveBeenCalledWith('RPM signing key release-key added.');
      });
    });

    describe('the format to add a key for', () => {
      const openWith = async (addKeyFormat, permissions = mockNamespacePermissions()) => {
        createComponent({ open: false, permissions, addKeyFormat });
        await wrapper.setProps({ open: true });
        await answerPendingRead();
      };

      it('opens no form without a format, as on the list page', async () => {
        await openWith(null);

        expect(findCard().props('startWithForm')).toBe(false);
        expect(findForm().exists()).toBe(false);
      });

      it('opens the RPM add form, focused, for RPM', async () => {
        await openWith('RPM');

        expect(findCard().props('startWithForm')).toBe(true);
        expect(findForm().exists()).toBe(true);
        expect(document.activeElement).toBe(findForm().find('input').element);
      });

      describe('when the viewer cannot add keys', () => {
        beforeEach(async () => {
          await openWith('RPM', mockDeniedNamespacePermissions());
        });

        it('leaves the card read-only for RPM', () => {
          expect(findCard().exists()).toBe(true);
          expect(findForm().exists()).toBe(false);
          expect(document.activeElement).toBe(findPanel().element);
        });
      });
    });

    describe('when the refresh fails', () => {
      beforeEach(async () => {
        await createWithForm();
        await createKey();
        await failPendingRead(new Error('GraphQL error'));
      });

      it('shows the load error', () => {
        expect(findPanel().exists()).toBe(true);
        expect(findCard().exists()).toBe(false);
        expect(findAlert().text()).toBe('RPM signing keys could not be loaded. Please try again.');
      });
    });

    describe('when the form is cancelled', () => {
      beforeEach(async () => {
        await createWithForm();
        await findForm().vm.$emit('cancel');
      });

      it('closes the form', () => {
        expect(findForm().exists()).toBe(false);
        expect(signingKeysHandler).toHaveBeenCalledTimes(1);
      });
    });
  });

  describe('deleting an RPM key', () => {
    describe.each`
      case                                              | permissions                         | isRegistryReadOnly | isRegistryDeleteBlocked | canDelete
      ${'the viewer can create repositories'}           | ${mockNamespacePermissions()}       | ${false}           | ${false}                | ${true}
      ${'the viewer cannot'}                            | ${mockDeniedNamespacePermissions()} | ${false}           | ${false}                | ${false}
      ${'permissions are unknown'}                      | ${null}                             | ${false}           | ${false}                | ${false}
      ${'the registry is read-only but serves deletes'} | ${mockNamespacePermissions()}       | ${true}            | ${false}                | ${true}
      ${'the registry is suspended'}                    | ${mockNamespacePermissions()}       | ${true}            | ${true}                 | ${false}
    `('when $case', ({ permissions, isRegistryReadOnly, isRegistryDeleteBlocked, canDelete }) => {
      beforeEach(async () => {
        createComponent({ permissions, provide: { isRegistryReadOnly, isRegistryDeleteBlocked } });
        await answerPendingRead();
      });

      it(`is offered: ${canDelete}`, () => {
        expect(findCard().props('canDelete')).toBe(canDelete);
      });
    });
  });

  describe('managing RPM keys', () => {
    const legacyKey = (overrides) =>
      mockRpmSigningKey({
        id: '01937b2e-0000-7000-8000-000000000902',
        name: 'legacy-key',
        algorithm: 'RSA3072',
        fingerprint: 'FEDCBA9876543210FEDCBA9876543210FEDCBA98',
        default: false,
        ...overrides,
      });
    const thirdKey = (overrides) =>
      legacyKey({ id: '01937b2e-0000-7000-8000-000000000903', name: 'third-key', ...overrides });
    const retryError = () => ({
      errors: [{ message: 'Too many requests.', extensions: { retry_after: 30 } }],
    });

    const findRows = () => wrapper.findAll('tbody tr');
    const findRowActions = (index) => findRows().at(index).findComponent(GlDisclosureDropdown);
    const findRowActionsToggle = (index) => findRowActions(index).find('button');
    const chooseRowAction = (index, text) =>
      findRowActions(index)
        .findAllComponents(GlDisclosureDropdownItem)
        .wrappers.find((item) => item.text() === text)
        .find('button')
        .trigger('click');
    const findActionErrors = () => wrapper.findComponent(ErrorsAlert);
    const findModal = () => wrapper.findComponent(SigningKeyDeleteModal);
    const findDefaultKeyNames = () =>
      wrapper
        .findAllByTestId('signing-key-default-badge')
        .wrappers.map((badge) =>
          badge.element
            .closest('tr')
            .querySelector('[data-testid="signing-key-name"]')
            .textContent.trim(),
        );

    const createWithKeys = async (options = {}) => {
      createComponent({ permissions: mockNamespacePermissions(), ...options });
      await answerPendingRead();
    };
    // The app's client merges identical in-flight queries, as ApolloClient does by default;
    // the controlled mock client turns that off.
    const mergeInFlightQueries = () => {
      mockApollo.client.queryManager.queryDeduplication = true;
    };
    // The repository form's key select reads its own page of the keys, a separate cache entry.
    const watchFormKeyList = async () => {
      mockApollo.client
        .watchQuery({
          query: getRpmSigningKeysQuery,
          variables: { organizationId: ORGANIZATION_GID, first: 20 },
        })
        .subscribe({ error: () => {} });
      await answerPendingRead();
    };
    const readsOf = (first) =>
      signingKeysHandler.mock.calls.filter(([variables]) => variables.first === first).length;
    const answerPendingReads = async () => {
      await answerPendingRead();
      await answerPendingRead();
    };

    describe('setting a key as the default', () => {
      const setDefault = async () => {
        findRowActionsToggle(1).element.focus();
        await chooseRowAction(1, 'Set as default');
        await waitForPromises();
      };

      it('sets the key as the default', async () => {
        await createWithKeys();
        await setDefault();

        expect(setDefaultMutationHandler).toHaveBeenCalledWith({
          input: { id: '01937b2e-0000-7000-8000-000000000902' },
        });
      });

      describe('while the repository form lists the keys too', () => {
        beforeEach(async () => {
          await createWithKeys();
          await watchFormKeyList();
          await setDefault();
          await mockApollo.resolveMutation(setDefaultRpmSigningKeyMutation);
          await answerPendingReads();
        });

        it("reads the form's list again, and the panel's list once", () => {
          expect(readsOf(20)).toBe(2);
          expect(readsOf(10)).toBe(2);
        });
      });

      describe('when it succeeds', () => {
        beforeEach(async () => {
          await createWithKeys({
            setDefaultHandler: jest
              .fn()
              .mockResolvedValue(
                mockSetDefaultRpmSigningKeyResponse({ signingKey: legacyKey({ default: true }) }),
              ),
          });
          await setDefault();
          await mockApollo.resolveMutation(setDefaultRpmSigningKeyMutation);
        });

        it('announces the new default', () => {
          expect(toast.show).toHaveBeenCalledWith('RPM signing key legacy-key is now the default.');
        });

        it('refreshes the keys', async () => {
          await answerPendingRead(
            mockRpmSigningKeysResponse({
              nodes: [mockRpmSigningKey({ default: false }), legacyKey({ default: true })],
            }),
          );

          expect(signingKeysHandler).toHaveBeenCalledTimes(2);
          expect(signingKeysHandler).toHaveBeenLastCalledWith(FIRST_PAGE);
        });

        it('focuses Add key once the menu it was opened from is gone', async () => {
          await answerPendingRead(
            mockRpmSigningKeysResponse({
              nodes: [mockRpmSigningKey({ default: false }), legacyKey({ default: true })],
            }),
          );
          await nextTick();

          expect(findRowActions(1).exists()).toBe(false);
          expect(document.activeElement).toBe(findAddButton().element);
        });

        it('shows no error', () => {
          expect(findActionErrors().props('errors')).toEqual([]);
          expect(Sentry.captureException).not.toHaveBeenCalled();
        });
      });

      describe('when the Add key form is open', () => {
        beforeEach(async () => {
          await createWithKeys({
            handler: jest
              .fn()
              .mockResolvedValueOnce(mockRpmSigningKeysResponse())
              .mockResolvedValue(
                mockRpmSigningKeysResponse({
                  nodes: [mockRpmSigningKey({ default: false }), legacyKey({ default: true })],
                }),
              ),
          });
          await findAddButton().trigger('click');
          await setDefault();
          await mockApollo.resolveMutation(setDefaultRpmSigningKeyMutation);
          await answerPendingRead();
          await nextTick();
        });

        it('focuses the panel once the menu it was opened from is gone', () => {
          expect(findForm().exists()).toBe(true);
          expect(document.activeElement).toBe(findPanel().element);
        });
      });

      describe('when the refresh fails', () => {
        beforeEach(async () => {
          await createWithKeys();
          await setDefault();
          await mockApollo.resolveMutation(setDefaultRpmSigningKeyMutation);
          await failPendingRead(new Error('Artifact Registry is down'));
          await nextTick();
        });

        it('focuses the panel', () => {
          expect(findCard().exists()).toBe(false);
          expect(document.activeElement).toBe(findPanel().element);
        });
      });

      it('leaves focus that moved elsewhere where it is', async () => {
        const outside = document.createElement('button');
        document.body.appendChild(outside);
        await createWithKeys();
        await setDefault();
        outside.focus();

        await mockApollo.resolveMutation(setDefaultRpmSigningKeyMutation);
        await answerPendingRead();
        await nextTick();

        expect(document.activeElement).toBe(outside);
        outside.remove();
      });

      it('refreshes the page it is on', async () => {
        await createWithKeys({
          handler: jest.fn().mockResolvedValue(mockRpmSigningKeysResponse({ hasNextPage: true })),
        });
        await findNextButton().trigger('click');
        await answerPendingRead();

        await setDefault();
        await mockApollo.resolveMutation(setDefaultRpmSigningKeyMutation);
        await answerPendingRead();

        expect(signingKeysHandler).toHaveBeenCalledTimes(3);
        expect(signingKeysHandler).toHaveBeenLastCalledWith({ ...FIRST_PAGE, after: 'end-cursor' });
      });

      describe('while a request is in flight', () => {
        beforeEach(async () => {
          await createWithKeys();
          await setDefault();
        });

        it('tells the card a default is being set', () => {
          expect(findCard().props('settingDefault')).toBe(true);
        });

        it('tells the card once the request finishes', async () => {
          await mockApollo.resolveMutation(setDefaultRpmSigningKeyMutation);
          await answerPendingRead();

          expect(findCard().props('settingDefault')).toBe(false);
        });

        it('ignores another request', async () => {
          await chooseRowAction(1, 'Set as default');
          await waitForPromises();

          expect(setDefaultMutationHandler).toHaveBeenCalledTimes(1);
        });
      });

      describe('when the request finishes while the reopened panel reads the keys', () => {
        beforeEach(async () => {
          await createWithKeys({
            handler: jest
              .fn()
              .mockResolvedValueOnce(mockRpmSigningKeysResponse())
              .mockResolvedValueOnce(mockRpmSigningKeysResponse())
              .mockResolvedValue(
                mockRpmSigningKeysResponse({
                  nodes: [mockRpmSigningKey({ default: false }), legacyKey({ default: true })],
                }),
              ),
            setDefaultHandler: jest
              .fn()
              .mockResolvedValue(
                mockSetDefaultRpmSigningKeyResponse({ signingKey: legacyKey({ default: true }) }),
              ),
          });
          mergeInFlightQueries();
          await setDefault();
          await reopen();
          await mockApollo.resolveMutation(setDefaultRpmSigningKeyMutation);
          await answerPendingReads();
        });

        it('reads the keys again after the change', () => {
          expect(signingKeysHandler).toHaveBeenCalledTimes(3);
          expect(findDefaultKeyNames()).toEqual(['legacy-key']);
        });
      });

      describe('when the panel closes while a request is in flight', () => {
        beforeEach(async () => {
          await createWithKeys({
            handler: jest
              .fn()
              .mockResolvedValueOnce(mockRpmSigningKeysResponse())
              .mockResolvedValueOnce(mockRpmSigningKeysResponse())
              .mockResolvedValue(
                mockRpmSigningKeysResponse({
                  nodes: [mockRpmSigningKey({ default: false }), legacyKey({ default: true })],
                }),
              ),
            setDefaultHandler: jest
              .fn()
              .mockResolvedValue(
                mockSetDefaultRpmSigningKeyResponse({ signingKey: legacyKey({ default: true }) }),
              ),
          });
          await setDefault();
          await reopen();
          await answerPendingRead();
        });

        it('accepts a new request right after it reopens', async () => {
          await setDefault();

          expect(setDefaultMutationHandler).toHaveBeenCalledTimes(2);
        });

        describe('when the first request then finishes', () => {
          beforeEach(async () => {
            await setDefault();
            await mockApollo.resolveMutation(setDefaultRpmSigningKeyMutation);
          });

          it('still announces it', () => {
            expect(toast.show).toHaveBeenCalledWith(
              'RPM signing key legacy-key is now the default.',
            );
          });

          it('refreshes the keys, moving the Default badge', async () => {
            await answerPendingRead();

            expect(signingKeysHandler).toHaveBeenCalledTimes(3);
            expect(findDefaultKeyNames()).toEqual(['legacy-key']);
          });

          it('keeps ignoring requests while the new one is in flight', async () => {
            await setDefault();

            expect(setDefaultMutationHandler).toHaveBeenCalledTimes(2);
          });
        });

        describe.each`
          case                              | settle                                                                                                                                                              | message
          ${'Artifact Registry refuses it'} | ${() => mockApollo.resolveMutation(setDefaultRpmSigningKeyMutation, mockSetDefaultRpmSigningKeyResponse({ signingKey: null, errors: ['Signing key not found.'] }))} | ${'Signing key not found.'}
          ${'the request fails'}            | ${() => mockApollo.rejectMutation(setDefaultRpmSigningKeyMutation, new Error('Network error'))}                                                                     | ${'The signing key could not be set as the default.'}
        `('when the first request then fails because $case', ({ settle, message }) => {
          beforeEach(async () => {
            await settle();
          });

          it('says so in a toast, keeping the error out of the reopened panel', () => {
            expect(toast.show).toHaveBeenCalledWith(message);
            expect(findActionErrors().props('errors')).toEqual([]);
          });
        });
      });

      describe.each`
        case                                     | settle                                                                                                                                                              | message                                                                        | reported
        ${'Artifact Registry refuses it'}        | ${() => mockApollo.resolveMutation(setDefaultRpmSigningKeyMutation, mockSetDefaultRpmSigningKeyResponse({ signingKey: null, errors: ['Signing key not found.'] }))} | ${'Signing key not found.'}                                                    | ${false}
        ${'the result has no key and no errors'} | ${() => mockApollo.resolveMutation(setDefaultRpmSigningKeyMutation, mockSetDefaultRpmSigningKeyResponse({ signingKey: null }))}                                     | ${'The signing key could not be set as the default.'}                          | ${false}
        ${'the result is null'}                  | ${() => mockApollo.resolveMutation(setDefaultRpmSigningKeyMutation, { data: { setDefaultSigningKey: null } })}                                                      | ${'The signing key could not be set as the default.'}                          | ${false}
        ${'the request fails'}                   | ${() => mockApollo.rejectMutation(setDefaultRpmSigningKeyMutation, new Error('Network error'))}                                                                     | ${'The signing key could not be set as the default.'}                          | ${true}
        ${'the request carries retry_after'}     | ${() => mockApollo.resolveMutation(setDefaultRpmSigningKeyMutation, retryError())}                                                                                  | ${'The signing key could not be set as the default. Try again in 30 seconds.'} | ${false}
      `('when $case', ({ settle, message, reported }) => {
        beforeEach(async () => {
          await createWithKeys();
          await setDefault();
          await settle();
        });

        it('shows the error above the keys', () => {
          expect(findActionErrors().text()).toBe(message);
          expect(findCard().exists()).toBe(true);
        });

        it('does not announce or refresh', () => {
          expect(toast.show).not.toHaveBeenCalled();
          expect(signingKeysHandler).toHaveBeenCalledTimes(1);
        });

        it(`reports to Sentry: ${reported}`, () => {
          expect(Sentry.captureException).toHaveBeenCalledTimes(reported ? 1 : 0);
        });
      });

      describe('after an error', () => {
        beforeEach(async () => {
          await createWithKeys({
            setDefaultHandler: jest
              .fn()
              .mockResolvedValueOnce(
                mockSetDefaultRpmSigningKeyResponse({
                  signingKey: null,
                  errors: ['Signing key not found.'],
                }),
              )
              .mockReturnValue(new Promise(() => {})),
          });
          await setDefault();
          await mockApollo.resolveMutation(setDefaultRpmSigningKeyMutation);
        });

        describe('when the error is dismissed', () => {
          beforeEach(async () => {
            findActionErrors().find('button').element.focus();
            await findActionErrors().vm.$emit('dismiss');
            await nextTick();
          });

          it('clears the error and focuses the panel', () => {
            expect(findActionErrors().props('errors')).toEqual([]);
            expect(document.activeElement).toBe(findPanel().element);
          });
        });

        it('clears the error on the next action', async () => {
          await setDefault();

          expect(findActionErrors().props('errors')).toEqual([]);
        });

        describe('when a delete starts', () => {
          beforeEach(async () => {
            await chooseRowAction(1, 'Delete');
          });

          it('clears the error', () => {
            expect(findActionErrors().props('errors')).toEqual([]);
          });
        });

        describe('when the panel reopens', () => {
          beforeEach(async () => {
            await reopen();
          });

          it('clears the error', () => {
            expect(findActionErrors().props('errors')).toEqual([]);
          });
        });
      });
    });

    describe('deleting a key', () => {
      const openDelete = async (index = 1) => {
        findRowActionsToggle(index).element.focus();
        await chooseRowAction(index, 'Delete');
      };
      const confirm = async () => {
        findModal().vm.$emit('confirm');
        await waitForPromises();
      };
      const hideModal = async () => {
        findModal().vm.$emit('change', false);
        findModal().vm.$emit('hidden');
        await nextTick();
        await nextTick();
      };

      describe.each`
        result                  | response
        ${'deleted'}            | ${mockDeleteRpmSigningKeyResponse()}
        ${'reported not found'} | ${mockDeleteRpmSigningKeyResponse({ deleted: false })}
      `('when the key is $result while the repository form lists the keys too', ({ response }) => {
        beforeEach(async () => {
          await createWithKeys();
          await watchFormKeyList();
          await openDelete();
          await confirm();
          await mockApollo.resolveMutation(deleteRpmSigningKeyMutation, response);
          await answerPendingReads();
        });

        it("reads the form's list again, and the panel's list once", () => {
          expect(readsOf(20)).toBe(2);
          expect(readsOf(10)).toBe(2);
        });
      });

      describe('when the delete is chosen', () => {
        beforeEach(async () => {
          await createWithKeys();
          await openDelete();
        });

        it('asks to confirm in the modal', () => {
          expect(findModal().props()).toMatchObject({
            visible: true,
            signingKey: expect.objectContaining({ name: 'legacy-key' }),
            loading: false,
            errors: [],
          });
          expect(deleteMutationHandler).not.toHaveBeenCalled();
        });

        it("returns focus to the row's menu on cancel", () => {
          const returnFocus = findModal().props('returnFocus');

          expect(document.querySelector(returnFocus)).toBe(findRowActionsToggle(1).element);
        });

        describe('when cancelled', () => {
          beforeEach(async () => {
            await hideModal();
          });

          it('deletes nothing and moves no focus', () => {
            expect(deleteMutationHandler).not.toHaveBeenCalled();
            expect(signingKeysHandler).toHaveBeenCalledTimes(1);
            expect(document.activeElement).toBe(findRowActionsToggle(1).element);
          });
        });

        describe('when confirmed', () => {
          beforeEach(async () => {
            await confirm();
          });

          it('deletes the key', () => {
            expect(deleteMutationHandler).toHaveBeenCalledWith({
              input: { id: '01937b2e-0000-7000-8000-000000000902' },
            });
            expect(findModal().props('loading')).toBe(true);
          });

          it('ignores another confirm', async () => {
            await confirm();

            expect(deleteMutationHandler).toHaveBeenCalledTimes(1);
          });
        });
      });

      describe('when the key is deleted', () => {
        const remaining = mockRpmSigningKeysResponse({
          nodes: [mockRpmSigningKey(), thirdKey()],
        });

        beforeEach(async () => {
          await createWithKeys({
            handler: jest
              .fn()
              .mockResolvedValueOnce(
                mockRpmSigningKeysResponse({
                  nodes: [mockRpmSigningKey(), legacyKey(), thirdKey()],
                }),
              )
              .mockResolvedValue(remaining),
          });
          await openDelete();
          await confirm();
          await mockApollo.resolveMutation(deleteRpmSigningKeyMutation);
        });

        it('announces the deletion', () => {
          expect(toast.show).toHaveBeenCalledWith('RPM signing key legacy-key was deleted.');
          expect(Sentry.captureException).not.toHaveBeenCalled();
        });

        it('keeps the modal open until the keys are refreshed', async () => {
          expect(findModal().props('visible')).toBe(true);

          await answerPendingRead();

          expect(signingKeysHandler).toHaveBeenCalledTimes(2);
          expect(findKeyNames()).toEqual(['release-key', 'third-key']);
          expect(findModal().props()).toMatchObject({ visible: false, loading: false });
        });

        it('focuses the menu of the row now in its place once the modal hides', async () => {
          await answerPendingRead();
          await hideModal();

          expect(document.activeElement).toBe(findRowActionsToggle(1).element);
        });
      });

      describe.each`
        case                                  | before                                                  | after                                 | deletedRow | focused                           | findFocused
        ${'the deleted row was last'}         | ${[mockRpmSigningKey(), legacyKey(), thirdKey()]}       | ${[mockRpmSigningKey(), legacyKey()]} | ${2}       | ${'the menu of the new last row'} | ${() => findRowActionsToggle(1)}
        ${'the row in its place has no menu'} | ${[mockRpmSigningKey(), legacyKey()]}                   | ${[thirdKey(), mockRpmSigningKey()]}  | ${1}       | ${'Add RPM key'}                  | ${() => findAddButton()}
        ${'no keys are left'}                 | ${[mockRpmSigningKey({ default: false }), legacyKey()]} | ${[]}                                 | ${1}       | ${'Add RPM key'}                  | ${() => findAddButton()}
      `('when $case', ({ before, after, deletedRow, focused, findFocused }) => {
        beforeEach(async () => {
          await createWithKeys({
            handler: jest
              .fn()
              .mockResolvedValueOnce(mockRpmSigningKeysResponse({ nodes: before }))
              .mockResolvedValue(mockRpmSigningKeysResponse({ nodes: after })),
          });
          await openDelete(deletedRow);
          await confirm();
          await mockApollo.resolveMutation(deleteRpmSigningKeyMutation);
          await answerPendingRead();
          await hideModal();
        });

        it(`focuses ${focused} once the modal hides`, () => {
          expect(document.activeElement).toBe(findFocused().element);
        });
      });

      describe('when the Add key form is open and the row in its place has no menu', () => {
        beforeEach(async () => {
          await createWithKeys({
            handler: jest
              .fn()
              .mockResolvedValueOnce(
                mockRpmSigningKeysResponse({
                  nodes: [mockRpmSigningKey({ repositoriesCount: 1 }), legacyKey()],
                }),
              )
              .mockResolvedValue(
                mockRpmSigningKeysResponse({
                  nodes: [mockRpmSigningKey({ repositoriesCount: 1 })],
                }),
              ),
          });
          await findAddButton().trigger('click');
          await openDelete(1);
          await confirm();
          await mockApollo.resolveMutation(deleteRpmSigningKeyMutation);
          await answerPendingRead();
          await hideModal();
        });

        it('focuses the panel once the modal hides', () => {
          expect(findForm().exists()).toBe(true);
          expect(document.activeElement).toBe(findPanel().element);
        });
      });

      describe('when the last key is deleted and Add key is gone', () => {
        beforeEach(async () => {
          await createWithKeys({
            handler: jest
              .fn()
              .mockResolvedValueOnce(mockRpmSigningKeysResponse())
              .mockResolvedValue(mockRpmSigningKeysResponse({ nodes: [] })),
          });
          await openDelete();
          await confirm();
          await mockApollo.resolveMutation(deleteRpmSigningKeyMutation);
          await answerPendingRead();
          await wrapper.setProps({ permissions: mockDeniedNamespacePermissions() });
          await hideModal();
        });

        it('focuses the panel', () => {
          expect(document.activeElement).toBe(findPanel().element);
        });
      });

      describe('when the deleted key was the only one on a later page', () => {
        beforeEach(async () => {
          await createWithKeys({
            handler: jest
              .fn()
              .mockResolvedValueOnce(mockRpmSigningKeysResponse({ hasNextPage: true }))
              .mockResolvedValueOnce(
                mockRpmSigningKeysResponse({ nodes: [legacyKey()], hasPreviousPage: true }),
              )
              .mockResolvedValue(mockRpmSigningKeysResponse()),
          });
          await findNextButton().trigger('click');
          await answerPendingRead();
          await openDelete(0);
          await confirm();
          await mockApollo.resolveMutation(deleteRpmSigningKeyMutation);
        });

        it('returns to the first page without another refresh', async () => {
          await answerPendingRead();

          expect(signingKeysHandler).toHaveBeenCalledTimes(3);
          expect(signingKeysHandler).toHaveBeenLastCalledWith(FIRST_PAGE);
        });

        it('closes the modal', () => {
          expect(findModal().props('visible')).toBe(false);
        });

        it('focuses Add key once the modal hides', async () => {
          await answerPendingRead();
          await hideModal();

          expect(document.activeElement).toBe(findAddButton().element);
        });
      });

      describe('when the only key is deleted', () => {
        beforeEach(async () => {
          await createWithKeys({
            handler: jest
              .fn()
              .mockResolvedValueOnce(mockRpmSigningKeysResponse({ nodes: [mockRpmSigningKey()] }))
              .mockResolvedValue(mockRpmSigningKeysResponse({ nodes: [] })),
          });
          await openDelete(0);
          await confirm();
          await mockApollo.resolveMutation(deleteRpmSigningKeyMutation);
          await answerPendingRead();
        });

        it('refreshes the keys, leaving none', () => {
          expect(signingKeysHandler).toHaveBeenCalledTimes(2);
          expect(findKeyNames()).toEqual([]);
        });
      });
      describe('when the delete finishes while the reopened panel reads the keys', () => {
        beforeEach(async () => {
          const threeKeys = mockRpmSigningKeysResponse({
            nodes: [mockRpmSigningKey(), legacyKey(), thirdKey()],
          });
          await createWithKeys({
            handler: jest
              .fn()
              .mockResolvedValueOnce(threeKeys)
              .mockResolvedValueOnce(threeKeys)
              .mockResolvedValue(
                mockRpmSigningKeysResponse({ nodes: [mockRpmSigningKey(), legacyKey()] }),
              ),
          });
          mergeInFlightQueries();
          await openDelete(2);
          await confirm();
          await reopen();
          await mockApollo.resolveMutation(deleteRpmSigningKeyMutation);
          await answerPendingReads();
        });

        it('reads the keys again after the delete', () => {
          expect(signingKeysHandler).toHaveBeenCalledTimes(3);
          expect(findKeyNames()).toEqual(['release-key', 'legacy-key']);
        });
      });

      describe('when the panel closes while a delete is in flight', () => {
        const threeKeys = mockRpmSigningKeysResponse({
          nodes: [mockRpmSigningKey(), legacyKey(), thirdKey()],
        });

        beforeEach(async () => {
          await createWithKeys({
            handler: jest
              .fn()
              .mockResolvedValueOnce(threeKeys)
              .mockResolvedValueOnce(threeKeys)
              .mockResolvedValue(
                mockRpmSigningKeysResponse({ nodes: [mockRpmSigningKey(), legacyKey()] }),
              ),
          });
          await openDelete(2);
          await confirm();
          await reopen();
          await answerPendingRead();
          await openDelete(1);
        });

        it('opens the next delete ready to confirm', () => {
          expect(findModal().props()).toMatchObject({
            visible: true,
            signingKey: expect.objectContaining({ name: 'legacy-key' }),
            loading: false,
          });
        });

        describe.each`
          result                  | response                                               | message
          ${'deleted'}            | ${mockDeleteRpmSigningKeyResponse()}                   | ${'RPM signing key third-key was deleted.'}
          ${'reported not found'} | ${mockDeleteRpmSigningKeyResponse({ deleted: false })} | ${'RPM signing key third-key could not be found. It may already have been deleted.'}
        `('when the first delete then finishes as $result', ({ response, message }) => {
          beforeEach(async () => {
            await mockApollo.resolveMutation(deleteRpmSigningKeyMutation, response);
          });

          it('still announces it', () => {
            expect(toast.show).toHaveBeenCalledWith(message);
          });

          it('refreshes the keys, dropping its row', async () => {
            await answerPendingRead();

            expect(signingKeysHandler).toHaveBeenCalledTimes(3);
            expect(findKeyNames()).toEqual(['release-key', 'legacy-key']);
          });

          it('leaves the next delete open and ready to confirm', () => {
            expect(findModal().props()).toMatchObject({ visible: true, loading: false });
          });

          describe('when the next delete is cancelled', () => {
            beforeEach(async () => {
              await hideModal();
            });

            it("returns focus to the next delete's row", () => {
              expect(document.activeElement).toBe(findRowActionsToggle(1).element);
            });
          });

          it('confirms the next delete', async () => {
            await confirm();

            expect(deleteMutationHandler).toHaveBeenCalledTimes(2);
            expect(deleteMutationHandler).toHaveBeenLastCalledWith({
              input: { id: '01937b2e-0000-7000-8000-000000000902' },
            });
          });
        });

        describe.each`
          case                              | settle                                                                                                                                                   | message
          ${'Artifact Registry refuses it'} | ${() => mockApollo.resolveMutation(deleteRpmSigningKeyMutation, mockDeleteRpmSigningKeyResponse({ deleted: null, errors: ['Signing key is in use.'] }))} | ${'Signing key is in use.'}
          ${'the request fails'}            | ${() => mockApollo.rejectMutation(deleteRpmSigningKeyMutation, new Error('Network error'))}                                                              | ${'The signing key could not be deleted.'}
        `('when the first delete then fails because $case', ({ settle, message }) => {
          beforeEach(async () => {
            await settle();
          });

          it('says so in a toast, keeping the error out of the next delete', () => {
            expect(toast.show).toHaveBeenCalledWith(message);
            expect(findModal().props()).toMatchObject({
              visible: true,
              loading: false,
              errors: [],
            });
          });
        });

        describe('when the first delete finishes while the next one is in flight', () => {
          beforeEach(async () => {
            await confirm();
            await mockApollo.resolveMutation(deleteRpmSigningKeyMutation);
          });

          it('keeps the next delete loading', () => {
            expect(deleteMutationHandler).toHaveBeenCalledTimes(2);
            expect(findModal().props('loading')).toBe(true);
          });
        });
      });

      describe.each([false, null])(
        'when Artifact Registry does not find the key (deleted: %s)',
        (deleted) => {
          beforeEach(async () => {
            await createWithKeys({
              deleteHandler: jest
                .fn()
                .mockResolvedValue(mockDeleteRpmSigningKeyResponse({ deleted })),
              handler: jest
                .fn()
                .mockResolvedValueOnce(mockRpmSigningKeysResponse())
                .mockResolvedValue(mockRpmSigningKeysResponse({ nodes: [mockRpmSigningKey()] })),
            });
            await openDelete();
            await confirm();
            await mockApollo.resolveMutation(deleteRpmSigningKeyMutation);
          });

          it('closes the modal and says the key could not be found', () => {
            expect(findModal().props('visible')).toBe(false);
            expect(toast.show).toHaveBeenCalledWith(
              'RPM signing key legacy-key could not be found. It may already have been deleted.',
            );
            expect(toast.show).not.toHaveBeenCalledWith('RPM signing key legacy-key was deleted.');
          });

          it('refreshes the keys without reporting to Sentry', async () => {
            await answerPendingRead();

            expect(signingKeysHandler).toHaveBeenCalledTimes(2);
            expect(Sentry.captureException).not.toHaveBeenCalled();
          });

          describe('when the row is gone', () => {
            beforeEach(async () => {
              await hideModal();
              await answerPendingRead();
              await nextTick();
            });

            it('focuses the panel', () => {
              expect(findKeyNames()).toEqual(['release-key']);
              expect(document.activeElement).toBe(findPanel().element);
            });
          });
        },
      );

      describe.each`
        case                                 | settle                                                                                                                                                   | message                                                             | reported
        ${'Artifact Registry refuses it'}    | ${() => mockApollo.resolveMutation(deleteRpmSigningKeyMutation, mockDeleteRpmSigningKeyResponse({ deleted: null, errors: ['Signing key is in use.'] }))} | ${'Signing key is in use.'}                                         | ${false}
        ${'the result is null'}              | ${() => mockApollo.resolveMutation(deleteRpmSigningKeyMutation, { data: { deleteSigningKey: null } })}                                                   | ${'The signing key could not be deleted.'}                          | ${false}
        ${'the request fails'}               | ${() => mockApollo.rejectMutation(deleteRpmSigningKeyMutation, new Error('Network error'))}                                                              | ${'The signing key could not be deleted.'}                          | ${true}
        ${'the request carries retry_after'} | ${() => mockApollo.resolveMutation(deleteRpmSigningKeyMutation, retryError())}                                                                           | ${'The signing key could not be deleted. Try again in 30 seconds.'} | ${false}
      `('when $case', ({ settle, message, reported }) => {
        beforeEach(async () => {
          await createWithKeys();
          await openDelete();
          await confirm();
          await settle();
        });

        it('shows the error in the modal, which stays open', () => {
          expect(findModal().props()).toMatchObject({
            visible: true,
            loading: false,
            errors: [message],
          });
        });

        it('does not announce or refresh', () => {
          expect(toast.show).not.toHaveBeenCalled();
          expect(signingKeysHandler).toHaveBeenCalledTimes(1);
        });

        it(`reports to Sentry: ${reported}`, () => {
          expect(Sentry.captureException).toHaveBeenCalledTimes(reported ? 1 : 0);
        });

        describe('when the panel reopens', () => {
          beforeEach(async () => {
            await reopen();
            await answerPendingRead();
          });

          it('clears the error', () => {
            expect(findModal().props()).toMatchObject({ visible: false, errors: [] });
          });
        });

        describe('when the modal opens again', () => {
          beforeEach(async () => {
            await hideModal();
            await openDelete();
          });

          it('clears the error', () => {
            expect(findModal().props('errors')).toEqual([]);
          });
        });
      });

      describe('when the refresh fails', () => {
        beforeEach(async () => {
          await createWithKeys();
          await openDelete();
          await confirm();
          await mockApollo.resolveMutation(deleteRpmSigningKeyMutation);
          await failPendingRead(new Error('GraphQL error'));
        });

        it('shows the load error', () => {
          expect(findCard().exists()).toBe(false);
          expect(findAlert().text()).toBe(
            'RPM signing keys could not be loaded. Please try again.',
          );
        });
      });
    });
  });

  describe('with the Debian card', () => {
    const FLAG_ON = { artifactRegistryGoDebianRpm: true };
    const findDebianCard = () => wrapper.findComponentByTestId('debian-signing-keys-card');
    const findDebianForm = () => wrapper.findByTestId('debian-signing-key-form');
    const answerDebianRead = async (data) => {
      await waitForPromises();
      await mockApollo.resolveQuery(getDebianSigningKeysQuery, data);
    };
    const failDebianRead = async (error) => {
      await waitForPromises();
      await mockApollo.rejectQuery(getDebianSigningKeysQuery, error);
    };
    const findRpmCard = () => wrapper.findByTestId('signing-keys-card');

    describe('while the Debian keys load', () => {
      beforeEach(async () => {
        createComponent({ glFeatures: FLAG_ON });
        await waitForPromises();
      });

      it('renders the Debian card in its loading state', () => {
        expect(debianSigningKeysHandler).toHaveBeenCalledTimes(1);
        expect(findDebianCard().props()).toMatchObject({ title: 'Debian', isLoading: true });
      });
    });

    describe('when both formats are on', () => {
      beforeEach(async () => {
        createComponent({ glFeatures: FLAG_ON, permissions: mockNamespacePermissions() });
        await answerPendingRead();
        await answerDebianRead();
      });

      it('queries the first page of Debian keys of the organization', () => {
        expect(debianSigningKeysHandler).toHaveBeenCalledWith(FIRST_PAGE);
      });

      it('shows the RPM card and a Debian card that adds and manages keys', () => {
        expect(findRpmCard().exists()).toBe(true);
        expect(findDebianCard().props()).toMatchObject({
          title: 'Debian',
          canAdd: true,
          canDelete: true,
          signingKeys: expect.objectContaining({
            nodes: [expect.objectContaining({ name: 'apt-key' })],
          }),
        });
      });

      it('names the format on the Debian add button', () => {
        expect(findDebianCard().find('[data-testid="crud-form-toggle"]').text()).toBe(
          'Add Debian key',
        );
      });
    });

    describe('managing Debian keys', () => {
      const oldAptKey = (overrides) =>
        mockDebianSigningKey({
          id: '01937b2e-0000-7000-8000-000000000a02',
          name: 'old-apt-key',
          algorithm: 'RSA3072',
          fingerprint: '0123456789ABCDEF0123456789ABCDEF0123ABCD',
          default: false,
          ...overrides,
        });
      const thirdAptKey = (overrides) =>
        oldAptKey({
          id: '01937b2e-0000-7000-8000-000000000a03',
          name: 'third-apt-key',
          ...overrides,
        });
      const twoKeys = (options = {}) =>
        mockDebianSigningKeysResponse({ nodes: [mockDebianSigningKey(), oldAptKey()], ...options });
      const retryError = () => ({
        errors: [{ message: 'Too many requests.', extensions: { retry_after: 30 } }],
      });

      const findDebianRowActions = (index) =>
        findDebianCard().findAll('tbody tr').at(index).findComponent(GlDisclosureDropdown);
      const findDebianRowActionsToggle = (index) => findDebianRowActions(index).find('button');
      const findDebianRowActionTexts = (index) =>
        findDebianRowActions(index)
          .findAllComponents(GlDisclosureDropdownItem)
          .wrappers.map((item) => item.text());
      const chooseDebianRowAction = (index, text) =>
        findDebianRowActions(index)
          .findAllComponents(GlDisclosureDropdownItem)
          .wrappers.find((item) => item.text() === text)
          .find('button')
          .trigger('click');
      const findRpmRowActions = (index) =>
        findRpmCard().findAll('tbody tr').at(index).findComponent(GlDisclosureDropdown);
      const chooseRpmRowAction = (index, text) =>
        findRpmRowActions(index)
          .findAllComponents(GlDisclosureDropdownItem)
          .wrappers.find((item) => item.text() === text)
          .find('button')
          .trigger('click');
      // ErrorsAlert renders nothing while empty, so match it by the test ID it was given.
      const findActionErrorsFor = (testId) =>
        wrapper
          .findAllComponents(ErrorsAlert)
          .wrappers.find((alert) => alert.vm.$attrs['data-testid'] === testId);
      const findRpmActionErrors = () => findActionErrorsFor('signing-keys-action-errors');
      const findDebianActionErrors = () => findActionErrorsFor('debian-signing-keys-action-errors');
      const findDebianAddButton = () => findDebianCard().find('[data-testid="crud-form-toggle"]');
      const findModal = () => wrapper.findComponent(SigningKeyDeleteModal);

      const createWithDebianKeys = async ({
        debianHandler = jest.fn().mockResolvedValue(twoKeys()),
        ...options
      } = {}) => {
        createComponent({
          glFeatures: FLAG_ON,
          permissions: mockNamespacePermissions(),
          debianHandler,
          ...options,
        });
        await answerPendingRead();
        await answerDebianRead();
      };
      const setDebianDefault = async (index = 1) => {
        findDebianRowActionsToggle(index).element.focus();
        await chooseDebianRowAction(index, 'Set as default');
        await waitForPromises();
      };
      const openDebianDelete = async (index = 1) => {
        findDebianRowActionsToggle(index).element.focus();
        await chooseDebianRowAction(index, 'Delete');
      };
      const confirm = async () => {
        findModal().vm.$emit('confirm');
        await waitForPromises();
      };
      const hideModal = async () => {
        findModal().vm.$emit('change', false);
        findModal().vm.$emit('hidden');
        await nextTick();
        await nextTick();
      };

      describe('the row actions', () => {
        it('offers Set as default and Delete on a key that is not the default and is unused', async () => {
          await createWithDebianKeys();

          expect(findDebianRowActionTexts(1)).toEqual(['Set as default', 'Delete']);
        });

        it('offers Delete on the only key, though it is the default', async () => {
          await createWithDebianKeys({
            debianHandler: jest.fn().mockResolvedValue(mockDebianSigningKeysResponse()),
          });

          expect(findDebianRowActionTexts(0)).toEqual(['Delete']);
        });

        describe.each`
          case                                              | permissions                         | isRegistryReadOnly | isRegistryDeleteBlocked | menus
          ${'the viewer can create repositories'}           | ${mockNamespacePermissions()}       | ${false}           | ${false}                | ${1}
          ${'the viewer cannot'}                            | ${mockDeniedNamespacePermissions()} | ${false}           | ${false}                | ${0}
          ${'permissions are unknown'}                      | ${null}                             | ${false}           | ${false}                | ${0}
          ${'the registry is read-only but serves deletes'} | ${mockNamespacePermissions()}       | ${true}            | ${false}                | ${1}
          ${'the registry is suspended'}                    | ${mockNamespacePermissions()}       | ${true}            | ${true}                 | ${0}
        `('when $case', ({ permissions, isRegistryReadOnly, isRegistryDeleteBlocked, menus }) => {
          beforeEach(async () => {
            await createWithDebianKeys({
              permissions,
              provide: { isRegistryReadOnly, isRegistryDeleteBlocked },
            });
          });

          it(`renders ${menus} row menus on the Debian card`, () => {
            expect(findDebianCard().findAllComponents(GlDisclosureDropdown)).toHaveLength(menus);
          });
        });
      });

      describe('setting a Debian key as the default', () => {
        beforeEach(async () => {
          await createWithDebianKeys({
            debianHandler: jest
              .fn()
              .mockResolvedValueOnce(twoKeys())
              .mockResolvedValue(
                mockDebianSigningKeysResponse({
                  nodes: [mockDebianSigningKey({ default: false }), oldAptKey({ default: true })],
                }),
              ),
            debianSetDefaultHandler: jest.fn().mockResolvedValue(
              mockSetDefaultDebianSigningKeyResponse({
                signingKey: oldAptKey({ default: true }),
              }),
            ),
          });
          await setDebianDefault();
          await mockApollo.resolveMutation(setDefaultDebianSigningKeyMutation);
        });

        it('sets the key as the default with the Debian mutation', () => {
          expect(debianSetDefaultMutationHandler).toHaveBeenCalledWith({
            input: { id: '01937b2e-0000-7000-8000-000000000a02' },
          });
          expect(setDefaultMutationHandler).not.toHaveBeenCalled();
        });

        it('announces the new default, naming the format', () => {
          expect(toast.show).toHaveBeenCalledWith(
            'Debian signing key old-apt-key is now the default.',
          );
        });

        it('refreshes the Debian keys and leaves the RPM keys alone', async () => {
          await answerDebianRead();

          expect(debianSigningKeysHandler).toHaveBeenCalledTimes(2);
          expect(debianSigningKeysHandler).toHaveBeenLastCalledWith(FIRST_PAGE);
          expect(signingKeysHandler).toHaveBeenCalledTimes(1);
        });

        it('focuses Add Debian key once the menu it was opened from is gone', async () => {
          await answerDebianRead();
          await nextTick();

          expect(document.activeElement).toBe(findDebianAddButton().element);
        });

        it('shows no error in either card', () => {
          expect(findDebianActionErrors().props('errors')).toEqual([]);
          expect(findRpmActionErrors().props('errors')).toEqual([]);
        });
      });

      describe.each`
        case                                     | settle                                                                                                                                                                    | message
        ${'Artifact Registry refuses it'}        | ${() => mockApollo.resolveMutation(setDefaultDebianSigningKeyMutation, mockSetDefaultDebianSigningKeyResponse({ signingKey: null, errors: ['Signing key not found.'] }))} | ${'Signing key not found.'}
        ${'the result has no key and no errors'} | ${() => mockApollo.resolveMutation(setDefaultDebianSigningKeyMutation, mockSetDefaultDebianSigningKeyResponse({ signingKey: null }))}                                     | ${'The signing key could not be set as the default.'}
        ${'the request fails'}                   | ${() => mockApollo.rejectMutation(setDefaultDebianSigningKeyMutation, new Error('Network error'))}                                                                        | ${'The signing key could not be set as the default.'}
        ${'the request carries retry_after'}     | ${() => mockApollo.resolveMutation(setDefaultDebianSigningKeyMutation, retryError())}                                                                                     | ${'The signing key could not be set as the default. Try again in 30 seconds.'}
      `('when setting a Debian default fails because $case', ({ settle, message }) => {
        beforeEach(async () => {
          await createWithDebianKeys();
          await setDebianDefault();
          await settle();
        });

        it("shows the error in the Debian card's alert only", () => {
          expect(findDebianActionErrors().props('errors')).toEqual([message]);
          expect(findRpmActionErrors().props('errors')).toEqual([]);
          expect(findDebianCard().exists()).toBe(true);
        });

        it('does not announce or refresh', () => {
          expect(toast.show).not.toHaveBeenCalled();
          expect(debianSigningKeysHandler).toHaveBeenCalledTimes(1);
        });

        describe('when the error is dismissed', () => {
          beforeEach(async () => {
            findDebianActionErrors().find('button').element.focus();
            await findDebianActionErrors().vm.$emit('dismiss');
            await nextTick();
          });

          it('clears the Debian error and focuses the panel', () => {
            expect(findDebianActionErrors().props('errors')).toEqual([]);
            expect(document.activeElement).toBe(findPanel().element);
          });
        });
      });

      describe('when setting an RPM default fails while the Debian card shows', () => {
        beforeEach(async () => {
          await createWithDebianKeys({
            setDefaultHandler: jest.fn().mockResolvedValue(
              mockSetDefaultRpmSigningKeyResponse({
                signingKey: null,
                errors: ['Signing key not found.'],
              }),
            ),
          });
          await chooseRpmRowAction(1, 'Set as default');
          await waitForPromises();
          await mockApollo.resolveMutation(setDefaultRpmSigningKeyMutation);
        });

        it("shows the error in the RPM card's alert only", () => {
          expect(findRpmActionErrors().props('errors')).toEqual(['Signing key not found.']);
          expect(findDebianActionErrors().props('errors')).toEqual([]);
        });

        describe.each`
          action              | start
          ${'Set as default'} | ${() => setDebianDefault()}
          ${'Delete'}         | ${() => openDebianDelete()}
        `('when a Debian $action starts', ({ start }) => {
          beforeEach(async () => {
            await start();
          });

          it('keeps the RPM error', () => {
            expect(findRpmActionErrors().props('errors')).toEqual(['Signing key not found.']);
          });
        });
      });

      describe('while an RPM default is being set', () => {
        beforeEach(async () => {
          await createWithDebianKeys();
          await chooseRpmRowAction(1, 'Set as default');
          await waitForPromises();
        });

        it('keeps Set as default usable on the Debian card', async () => {
          expect(findDebianCard().props('settingDefault')).toBe(false);

          await setDebianDefault();

          expect(debianSetDefaultMutationHandler).toHaveBeenCalledTimes(1);
        });
      });

      describe('which key lists a change reads again', () => {
        // The repository form's key selects read their own pages of the keys, separate cache entries.
        const watchFormKeyLists = async () => {
          [getRpmSigningKeysQuery, getDebianSigningKeysQuery].forEach((query) =>
            mockApollo.client
              .watchQuery({ query, variables: { organizationId: ORGANIZATION_GID, first: 20 } })
              .subscribe({ error: () => {} }),
          );
          await answerPendingRead();
          await answerDebianRead();
        };
        const formReadsOf = (handler) =>
          handler.mock.calls.filter(([variables]) => variables.first === 20).length;
        const answerAllPendingReads = async () => {
          await answerPendingRead();
          await answerPendingRead();
          await answerDebianRead();
          await answerDebianRead();
        };

        describe.each`
          change                    | act                         | mutation                              | debianFormReads | rpmFormReads
          ${'a Debian set-default'} | ${() => setDebianDefault()} | ${setDefaultDebianSigningKeyMutation} | ${2}            | ${1}
          ${'a Debian delete'} | ${async () => {
            await openDebianDelete();
            await confirm();
          }} | ${deleteDebianSigningKeyMutation} | ${2} | ${1}
          ${'an RPM set-default'} | ${async () => {
            await chooseRpmRowAction(1, 'Set as default');
            await waitForPromises();
          }} | ${setDefaultRpmSigningKeyMutation} | ${1} | ${2}
        `('after $change', ({ act, mutation, debianFormReads, rpmFormReads }) => {
          beforeEach(async () => {
            await createWithDebianKeys();
            await watchFormKeyLists();
            await act();
            await mockApollo.resolveMutation(mutation);
            await answerAllPendingReads();
          });

          it("reads only that format's key lists again", () => {
            expect(formReadsOf(debianSigningKeysHandler)).toBe(debianFormReads);
            expect(formReadsOf(signingKeysHandler)).toBe(rpmFormReads);
          });
        });
      });

      describe('deleting a Debian key', () => {
        describe('when the key is deleted', () => {
          beforeEach(async () => {
            await createWithDebianKeys({
              debianHandler: jest
                .fn()
                .mockResolvedValueOnce(
                  mockDebianSigningKeysResponse({
                    nodes: [mockDebianSigningKey(), oldAptKey(), thirdAptKey()],
                  }),
                )
                .mockResolvedValue(
                  mockDebianSigningKeysResponse({ nodes: [mockDebianSigningKey(), thirdAptKey()] }),
                ),
            });
            await openDebianDelete();
            await confirm();
            await mockApollo.resolveMutation(deleteDebianSigningKeyMutation);
          });

          it('deletes the key with the Debian mutation', () => {
            expect(debianDeleteMutationHandler).toHaveBeenCalledWith({
              input: { id: '01937b2e-0000-7000-8000-000000000a02' },
            });
            expect(deleteMutationHandler).not.toHaveBeenCalled();
          });

          it('announces the deletion, naming the format', () => {
            expect(toast.show).toHaveBeenCalledWith('Debian signing key old-apt-key was deleted.');
          });

          it('refreshes the Debian keys and leaves the RPM keys alone', async () => {
            await answerDebianRead();

            expect(debianSigningKeysHandler).toHaveBeenCalledTimes(2);
            expect(signingKeysHandler).toHaveBeenCalledTimes(1);
            expect(findModal().props()).toMatchObject({ visible: false, loading: false });
          });

          it('focuses the menu of the Debian row now in its place once the modal hides', async () => {
            await answerDebianRead();
            await hideModal();

            expect(document.activeElement).toBe(findDebianRowActionsToggle(1).element);
          });
        });

        describe('when Artifact Registry does not find the key', () => {
          beforeEach(async () => {
            await createWithDebianKeys({
              debianDeleteHandler: jest
                .fn()
                .mockResolvedValue(mockDeleteDebianSigningKeyResponse({ deleted: false })),
            });
            await openDebianDelete();
            await confirm();
            await mockApollo.resolveMutation(deleteDebianSigningKeyMutation);
          });

          it('closes the modal and says the key could not be found, naming the format', () => {
            expect(findModal().props('visible')).toBe(false);
            expect(toast.show).toHaveBeenCalledWith(
              'Debian signing key old-apt-key could not be found. It may already have been deleted.',
            );
          });

          it('refreshes the Debian keys', async () => {
            await answerDebianRead();

            expect(debianSigningKeysHandler).toHaveBeenCalledTimes(2);
            expect(signingKeysHandler).toHaveBeenCalledTimes(1);
          });
        });

        describe('when the deleted key was the only one on a later Debian page', () => {
          beforeEach(async () => {
            await createWithDebianKeys({
              handler: jest
                .fn()
                .mockResolvedValue(mockRpmSigningKeysResponse({ hasNextPage: true })),
              debianHandler: jest
                .fn()
                .mockResolvedValueOnce(twoKeys({ hasNextPage: true }))
                .mockResolvedValueOnce(
                  mockDebianSigningKeysResponse({ nodes: [oldAptKey()], hasPreviousPage: true }),
                )
                .mockResolvedValue(twoKeys()),
            });
            await findRpmCard().find('[data-testid="nextButton"]').trigger('click');
            await answerPendingRead();
            await findDebianCard().find('[data-testid="nextButton"]').trigger('click');
            await answerDebianRead();
            await openDebianDelete(0);
            await confirm();
            await mockApollo.resolveMutation(deleteDebianSigningKeyMutation);
          });

          it('returns the Debian card to its first page and leaves the RPM card where it is', async () => {
            await answerDebianRead();

            expect(debianSigningKeysHandler).toHaveBeenCalledTimes(3);
            expect(debianSigningKeysHandler).toHaveBeenLastCalledWith(FIRST_PAGE);
            expect(signingKeysHandler).toHaveBeenCalledTimes(2);
            expect(signingKeysHandler).toHaveBeenLastCalledWith({
              ...FIRST_PAGE,
              after: 'end-cursor',
            });
          });

          it('focuses Add Debian key once the modal hides', async () => {
            await answerDebianRead();
            await hideModal();

            expect(document.activeElement).toBe(findDebianAddButton().element);
          });
        });

        describe('when Artifact Registry refuses the delete', () => {
          beforeEach(async () => {
            await createWithDebianKeys({
              debianDeleteHandler: jest.fn().mockResolvedValue(
                mockDeleteDebianSigningKeyResponse({
                  deleted: null,
                  errors: ['Signing key is in use.'],
                }),
              ),
            });
            await openDebianDelete();
            await confirm();
            await mockApollo.resolveMutation(deleteDebianSigningKeyMutation);
          });

          it('shows the error in the modal, which stays open, and in neither card alert', () => {
            expect(findModal().props()).toMatchObject({
              visible: true,
              loading: false,
              errors: ['Signing key is in use.'],
            });
            expect(findDebianActionErrors().props('errors')).toEqual([]);
            expect(findRpmActionErrors().props('errors')).toEqual([]);
          });
        });
      });
    });

    describe('when the Debian keys cannot be read', () => {
      describe.each`
        case                      | settle
        ${'the field is null'}    | ${() => answerDebianRead(mockArtifactRegistryResponse({ __typename: 'ArtifactCentral', id: REGISTRY_ID, debianSigningKeys: null }))}
        ${'the registry is null'} | ${() => answerDebianRead(mockArtifactRegistryResponse(null))}
        ${'the query fails'}      | ${() => failDebianRead(new Error('GraphQL error'))}
      `('when $case', ({ settle }) => {
        beforeEach(async () => {
          createComponent({ glFeatures: FLAG_ON });
          await answerPendingRead();
          await settle();
        });

        it('shows an error in place of the Debian card and keeps the RPM card', () => {
          expect(wrapper.findByTestId('debian-signing-keys-error').text()).toBe(
            'Debian signing keys could not be loaded. Please try again.',
          );
          expect(findDebianCard().exists()).toBe(false);
          expect(findRpmCard().exists()).toBe(true);
        });
      });
    });

    describe('when a Debian read fails after the keys loaded once', () => {
      beforeEach(async () => {
        createComponent({ glFeatures: FLAG_ON });
        await answerDebianRead();
      });

      it('shows the error instead of the old keys on reopen', async () => {
        await reopen();
        await failDebianRead(new Error('Artifact Registry is down'));

        expect(wrapper.findByTestId('debian-signing-keys-error').exists()).toBe(true);
        expect(findDebianCard().exists()).toBe(false);
      });
    });

    describe('Debian pagination', () => {
      const secondPage = mockDebianSigningKeysResponse({
        nodes: [mockDebianSigningKey({ name: 'second-page-key' })],
        hasPreviousPage: true,
      });

      beforeEach(async () => {
        createComponent({
          glFeatures: FLAG_ON,
          debianHandler: jest
            .fn()
            .mockResolvedValueOnce(mockDebianSigningKeysResponse({ hasNextPage: true }))
            .mockResolvedValue(secondPage),
        });
        await answerDebianRead();
      });

      it('fetches the next page after the end cursor', async () => {
        await findNextButton().trigger('click');
        await answerDebianRead();

        expect(debianSigningKeysHandler).toHaveBeenLastCalledWith({
          ...FIRST_PAGE,
          after: 'end-cursor',
        });
        expect(findKeyNames()).toEqual(['second-page-key']);
      });

      it('disables the pagination while a page loads', async () => {
        await findNextButton().trigger('click');
        await waitForPromises();

        expect(findDebianCard().props('paginationDisabled')).toBe(true);
      });

      it('fetches the previous page before the start cursor', async () => {
        await findNextButton().trigger('click');
        await answerDebianRead();

        await findPrevButton().trigger('click');
        await answerDebianRead();

        expect(debianSigningKeysHandler).toHaveBeenLastCalledWith({
          organizationId: ORGANIZATION_GID,
          last: 10,
          before: 'start-cursor',
        });
      });

      describe('when it reopens', () => {
        beforeEach(async () => {
          await findNextButton().trigger('click');
          await answerDebianRead();
          await reopen();
          await answerDebianRead();
        });

        it('returns to the first page', () => {
          expect(debianSigningKeysHandler).toHaveBeenCalledTimes(3);
          expect(debianSigningKeysHandler).toHaveBeenLastCalledWith(FIRST_PAGE);
        });
      });
    });

    describe('when a Debian create finishes while the reopened panel reads the keys', () => {
      beforeEach(async () => {
        const oneKey = mockDebianSigningKeysResponse();
        createComponent({
          glFeatures: FLAG_ON,
          permissions: mockNamespacePermissions(),
          debianHandler: jest
            .fn()
            .mockResolvedValueOnce(oneKey)
            .mockResolvedValueOnce(oneKey)
            .mockResolvedValue(
              mockDebianSigningKeysResponse({
                nodes: [
                  mockDebianSigningKey(),
                  mockDebianSigningKey({ id: 'new', name: 'new-key' }),
                ],
              }),
            ),
        });
        await answerDebianRead();
        mockApollo.client.queryManager.queryDeduplication = true;
        await findDebianCard().find('[data-testid="crud-form-toggle"]').trigger('click');
        await findDebianForm().find('input').setValue('new-key');
        await findDebianForm().trigger('submit');
        await reopen();
        await mockApollo.resolveMutation(createDebianSigningKeyMutation);
        await answerDebianRead();
        await answerDebianRead();
      });

      it('reads the keys again after the create', () => {
        expect(debianSigningKeysHandler).toHaveBeenCalledTimes(3);
        expect(findKeyNames()).toEqual(['apt-key', 'new-key']);
      });
    });

    describe('when the Go, Debian and RPM flag is off', () => {
      beforeEach(async () => {
        createComponent({ glFeatures: {} });
        await waitForPromises();
      });

      it('shows no card and reads no keys', () => {
        expect(findDebianCard().exists()).toBe(false);
        expect(findRpmCard().exists()).toBe(false);
        expect(debianSigningKeysHandler).not.toHaveBeenCalled();
        expect(signingKeysHandler).not.toHaveBeenCalled();
      });
    });

    describe('when the panel opens to add a Debian key', () => {
      beforeEach(async () => {
        createComponent({
          open: false,
          glFeatures: FLAG_ON,
          permissions: mockNamespacePermissions(),
          addKeyFormat: 'DEBIAN',
        });
        await wrapper.setProps({ open: true });
        await answerDebianRead();
      });

      it('opens the Debian add form and hides the RPM card', () => {
        expect(findDebianCard().props('startWithForm')).toBe(true);
        expect(findDebianForm().exists()).toBe(true);
        expect(findRpmCard().exists()).toBe(false);
        expect(signingKeysHandler).not.toHaveBeenCalled();
      });

      it('emits the created key with the Debian format', async () => {
        await findDebianForm().find('input').setValue('apt-key');
        await findDebianForm().trigger('submit');
        await mockApollo.resolveMutation(createDebianSigningKeyMutation);
        await waitForPromises();

        expect(wrapper.emitted('key-created')).toEqual([
          [{ format: 'DEBIAN', signingKey: expect.objectContaining(mockDebianSigningKey()) }],
        ]);
      });
    });

    describe('when the panel opens to add an RPM key', () => {
      beforeEach(async () => {
        createComponent({
          open: false,
          glFeatures: FLAG_ON,
          permissions: mockNamespacePermissions(),
          addKeyFormat: 'RPM',
        });
        await wrapper.setProps({ open: true });
        await answerPendingRead();
      });

      it('opens the RPM add form and hides the Debian card', () => {
        expect(wrapper.findByTestId('rpm-signing-key-form').exists()).toBe(true);
        expect(findDebianCard().exists()).toBe(false);
        expect(debianSigningKeysHandler).not.toHaveBeenCalled();
      });
    });

    describe('when the panel is limited to RPM keys', () => {
      beforeEach(async () => {
        createComponent({
          glFeatures: FLAG_ON,
          permissions: mockNamespacePermissions(),
          formats: ['RPM'],
        });
        await answerPendingRead();
      });

      it('shows only the RPM card, with no add form open', () => {
        expect(findRpmCard().exists()).toBe(true);
        expect(wrapper.findByTestId('rpm-signing-key-form').exists()).toBe(false);
        expect(findDebianCard().exists()).toBe(false);
        expect(debianSigningKeysHandler).not.toHaveBeenCalled();
      });
    });
  });
});

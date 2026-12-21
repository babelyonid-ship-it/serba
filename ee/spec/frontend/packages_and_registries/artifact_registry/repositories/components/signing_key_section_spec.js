import { GlAlert, GlCollapsibleListbox, GlSkeletonLoader } from '@gitlab/ui';
import { RouterLinkStub } from '@vue/test-utils';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { assertProps } from 'helpers/assert_props';
import createMockApollo from 'helpers/mock_apollo_helper';
import { stubComponent } from 'helpers/stub_component';
import waitForPromises from 'helpers/wait_for_promises';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import SigningKeySection from 'ee/packages_and_registries/artifact_registry/repositories/components/signing_key_section.vue';
import SigningKeysPanel from 'ee/packages_and_registries/artifact_registry/repositories/signing_keys/signing_keys_panel.vue';
import SigningKeyDisplay from 'ee/packages_and_registries/artifact_registry/repositories/components/signing_key_display.vue';
import getDebianSigningKeysQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_debian_signing_keys.query.graphql';
import getRpmSigningKeysQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_rpm_signing_keys.query.graphql';
import {
  ORGANIZATION_GID,
  REGISTRY_ID,
  mockArtifactRegistryResponse,
  mockDebianSigningKey,
  mockDebianSigningKeysResponse,
  mockDeniedNamespacePermissions,
  mockNamespacePermissions,
  mockRpmSigningKey,
  mockRpmSigningKeysResponse,
} from '../../mock_data';

Vue.use(VueApollo);

describe('ArtifactRegistryRepositoryFormSigningKeySection', () => {
  let wrapper;
  let signingKeysHandler;
  const focusPanel = jest.fn();

  const KEYS_QUERIES = { RPM: getRpmSigningKeysQuery, DEBIAN: getDebianSigningKeysQuery };

  const createComponent = ({
    format = 'RPM',
    handler = jest.fn().mockResolvedValue(mockRpmSigningKeysResponse()),
    permissions = null,
    isRegistryReadOnly = false,
    currentKey = null,
    permissionsLoadFailed = false,
    rotationInProgress = false,
    secondaryKey = null,
    repositoryName = null,
  } = {}) => {
    signingKeysHandler = handler;

    wrapper = mountExtended(SigningKeySection, {
      propsData: {
        format,
        permissions,
        currentKey,
        permissionsLoadFailed,
        rotationInProgress,
        secondaryKey,
        repositoryName,
      },
      apolloProvider: createMockApollo([[KEYS_QUERIES[format], signingKeysHandler]]),
      provide: { organizationGid: ORGANIZATION_GID, isRegistryReadOnly },
      stubs: {
        SigningKeysPanel: stubComponent(SigningKeysPanel, { methods: { focus: focusPanel } }),
        RouterLink: RouterLinkStub,
      },
      attachTo: document.body,
    });
  };

  const findLabel = () => wrapper.find('fieldset legend');
  const findLoader = () => wrapper.findComponent(GlSkeletonLoader);
  const findAlert = () => wrapper.findComponent(GlAlert);
  const findDescription = () => wrapper.findByTestId('signing-key-description');
  const findError = () => wrapper.findByTestId('signing-key-error');
  const findButton = () => wrapper.findByTestId('signing-key-button');
  const findManage = () => wrapper.findByTestId('signing-key-manage');
  const findPanel = () => wrapper.findComponent(SigningKeysPanel);
  const findSelect = () => wrapper.findComponent(GlCollapsibleListbox);
  const findToggle = () => document.getElementById(findSelect().props('toggleId'));
  const findOptions = () => wrapper.findAllByTestId('signing-key-option');
  const lastInput = () => wrapper.emitted('input').at(-1)[0];
  const findChangeWarning = () => wrapper.findByTestId('signing-key-change-warning');
  const findKeyDisplay = () => wrapper.findComponent(SigningKeyDisplay);
  const findChangeKey = () => wrapper.findComponentByTestId('signing-key-change');
  const findKeepKey = () => wrapper.findComponentByTestId('signing-key-keep');

  const settle = async () => {
    await nextTick();
    await nextTick();
  };
  const startKeyChange = async () => {
    findChangeKey().vm.$emit('click');
    await settle();
  };

  describe('while the keys load', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders the label and a loader', () => {
      expect(findLabel().text()).toBe('Signing key');
      expect(wrapper.find('h2').exists()).toBe(false);
      expect(findLoader().exists()).toBe(true);
      expect(findButton().exists()).toBe(false);
    });

    it('does not block the submit', () => {
      expect(wrapper.vm.validate()).toBe(true);
    });
  });

  describe('when there are keys', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('queries up to 20 keys of the organization', () => {
      expect(signingKeysHandler).toHaveBeenCalledWith({
        organizationId: ORGANIZATION_GID,
        first: 20,
      });
    });

    it('explains that the default key applies unless another is chosen', () => {
      expect(findDescription().text()).toBe(
        'Hosts use this key to verify the repository metadata. New repositories use the default key unless you choose another.',
      );
    });

    it('offers each key, with the default key selected', () => {
      expect(findSelect().props()).toMatchObject({
        selected: '01937b2e-0000-7000-8000-000000000901',
        toggleText: 'release-key (default)',
      });
      expect(findSelect().props('toggleClass')).toBe('gl-max-w-full');
      expect(
        findSelect()
          .props('items')
          .map(({ text }) => text),
      ).toEqual(['release-key', 'legacy-key']);
    });

    it('labels the selector with the field label and the selected key', () => {
      const [labelId, toggleId] = findSelect().props('toggleAriaLabelledBy').split(' ');

      expect(findLabel().attributes('id')).toBe(labelId);
      expect(findSelect().props('toggleId')).toBe(toggleId);
    });

    it('shows the default badge and the end of the fingerprint for each key', () => {
      expect(findOptions().wrappers.map((option) => option.text().replace(/\s+/g, ' '))).toEqual([
        'release-key Default 89ABCDEF01234567',
        'legacy-key 76543210FEDCBA98',
      ]);
    });

    it('sends no key while the default key is selected', () => {
      expect(lastInput()).toBe(null);
    });

    it('sends the chosen key, and none again once the default is chosen back', async () => {
      await findSelect().vm.$emit('select', '01937b2e-0000-7000-8000-000000000902');

      expect(lastInput()).toEqual({ signingKeyId: '01937b2e-0000-7000-8000-000000000902' });
      expect(findSelect().props('toggleText')).toBe('legacy-key');

      await findSelect().vm.$emit('select', '01937b2e-0000-7000-8000-000000000901');

      expect(lastInput()).toBe(null);
    });

    it('offers Manage signing keys in the selector footer, not as a separate button', () => {
      expect(findManage().text()).toBe('Manage signing keys');
      expect(findButton().exists()).toBe(false);
    });

    describe('when Manage signing keys is selected', () => {
      let closeListbox;

      beforeEach(async () => {
        closeListbox = jest.spyOn(findSelect().vm, 'close');
        await findManage().trigger('click');
      });

      it('closes the selector and opens the panel with only the RPM card and no add form', () => {
        expect(closeListbox).toHaveBeenCalled();
        expect(findPanel().props()).toMatchObject({
          open: true,
          addKeyFormat: null,
          formats: ['RPM'],
        });
      });
    });

    it('passes validation', () => {
      expect(wrapper.vm.validate()).toBe(true);
    });
  });

  describe('when no key is the default', () => {
    beforeEach(async () => {
      createComponent({
        handler: jest.fn().mockResolvedValue(
          mockRpmSigningKeysResponse({
            nodes: [mockRpmSigningKey({ default: false })],
          }),
        ),
      });
      await waitForPromises();
    });

    it('selects and sends the first key', () => {
      expect(findSelect().props('toggleText')).toBe('release-key');
      expect(lastInput()).toEqual({ signingKeyId: '01937b2e-0000-7000-8000-000000000901' });
    });
  });

  describe('when the registry is read-only', () => {
    describe('and there are no keys', () => {
      beforeEach(async () => {
        createComponent({
          handler: jest.fn().mockResolvedValue(mockRpmSigningKeysResponse({ nodes: [] })),
          isRegistryReadOnly: true,
        });
        await waitForPromises();
      });

      it('offers no way to create a key', () => {
        expect(findButton().exists()).toBe(false);
      });
    });

    describe('and there are keys', () => {
      beforeEach(async () => {
        createComponent({ isRegistryReadOnly: true });
        await waitForPromises();
      });

      it('still offers Manage signing keys', () => {
        expect(findManage().text()).toBe('Manage signing keys');
      });
    });
  });

  describe('when there are no keys', () => {
    beforeEach(async () => {
      createComponent({
        handler: jest.fn().mockResolvedValue(mockRpmSigningKeysResponse({ nodes: [] })),
        permissions: mockNamespacePermissions(),
      });
      await waitForPromises();
    });

    it('says a hosted RPM repository needs a key', () => {
      expect(findDescription().text()).toBe(
        'Hosted RPM repositories need a signing key. Create one to sign the repository metadata.',
      );
      expect(findError().exists()).toBe(false);
    });

    it('offers no selector', () => {
      expect(findSelect().exists()).toBe(false);
      expect(lastInput()).toBe(null);
    });

    describe('when the first key is added from Create signing key', () => {
      beforeEach(async () => {
        await findButton().trigger('click');
        findPanel().vm.$emit('key-created', { format: 'RPM', signingKey: mockRpmSigningKey() });
        await settle();
      });

      it('closes the panel and returns focus to the button', () => {
        expect(findPanel().props('open')).toBe(false);
        expect(document.activeElement).toBe(findButton().element);
      });

      describe('and the key list then holds the key', () => {
        beforeEach(async () => {
          signingKeysHandler.mockResolvedValue(mockRpmSigningKeysResponse());
          await wrapper.vm.$apollo.queries.signingKeys.refetch();
          await settle();
        });

        it('swaps the button for the selector and moves focus to it', () => {
          expect(findButton().exists()).toBe(false);
          expect(document.activeElement).toBe(findToggle());
        });
      });
    });

    it('opens the signing keys panel on the RPM add form, with the permissions', async () => {
      expect(findButton().text()).toBe('Create signing key');

      await findButton().trigger('click');

      expect(findPanel().props()).toMatchObject({
        open: true,
        addKeyFormat: 'RPM',
        permissions: mockNamespacePermissions(),
      });
    });

    it('fails validation and shows why', async () => {
      expect(wrapper.vm.validate()).toBe(false);
      await nextTick();

      expect(findError().text()).toBe('Create a signing key before you create an RPM repository.');
      expect(findError().attributes('role')).toBe('alert');
      expect(findButton().attributes('aria-describedby')).toBe(findError().attributes('id'));
    });

    it('renders the error again on each failed validation, so it is announced again', async () => {
      wrapper.vm.validate();
      await nextTick();
      const firstError = findError().element;

      wrapper.vm.validate();
      await nextTick();

      expect(findError().element).not.toBe(firstError);
      expect(findError().text()).toBe('Create a signing key before you create an RPM repository.');
    });
  });

  describe('the open panel', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
      await findManage().trigger('click');
    });

    describe('when it closes', () => {
      beforeEach(async () => {
        findPanel().vm.$emit('close');
        await settle();
      });

      it('returns focus to the selector', () => {
        expect(findPanel().props('open')).toBe(false);
        expect(document.activeElement).toBe(findToggle());
      });
    });

    describe('when a key is added from Manage signing keys', () => {
      beforeEach(async () => {
        findPanel().vm.$emit('key-created', { format: 'RPM', signingKey: mockRpmSigningKey() });
        await settle();
      });

      it('stays open', () => {
        expect(findPanel().props('open')).toBe(true);
      });
    });

    describe('when a key of another format is created', () => {
      beforeEach(async () => {
        findPanel().vm.$emit('key-created', { format: 'DEBIAN', signingKey: mockRpmSigningKey() });
        await settle();
      });

      it('stays open', () => {
        expect(findPanel().props('open')).toBe(true);
      });
    });

    describe('when a key arrives after it closed', () => {
      let elsewhere;

      beforeEach(async () => {
        findPanel().vm.$emit('close');
        await settle();

        elsewhere = document.createElement('input');
        document.body.appendChild(elsewhere);
        elsewhere.focus();

        findPanel().vm.$emit('key-created', { format: 'RPM', signingKey: mockRpmSigningKey() });
        await settle();
      });

      afterEach(() => {
        elsewhere.remove();
      });

      it('leaves focus alone', () => {
        expect(document.activeElement).toBe(elsewhere);
      });
    });

    describe('when asked to open again', () => {
      beforeEach(async () => {
        await findManage().trigger('click');
      });

      it('moves focus into the panel', () => {
        expect(focusPanel).toHaveBeenCalled();
        expect(findPanel().props('open')).toBe(true);
      });
    });
  });

  describe('when a reload fails after the keys loaded', () => {
    beforeEach(async () => {
      createComponent({
        handler: jest
          .fn()
          .mockResolvedValueOnce(mockRpmSigningKeysResponse({ nodes: [] }))
          .mockRejectedValue(new Error('GraphQL error')),
      });
      await waitForPromises();
      await wrapper.vm.$apollo.queries.signingKeys.refetch().catch(() => {});
      await waitForPromises();
    });

    it('shows the warning instead of the old keys, and leaves the decision to the server', () => {
      expect(findAlert().exists()).toBe(true);
      expect(findButton().exists()).toBe(false);
      expect(wrapper.vm.validate()).toBe(true);
    });
  });

  describe('the currentKey prop', () => {
    const mountOptions = () => ({
      apolloProvider: createMockApollo(),
      provide: { organizationGid: ORGANIZATION_GID },
    });

    it.each([null, { id: 'key-1', fingerprint: 'F' }, { id: 'key-1', fingerprint: null }])(
      'accepts %o',
      (currentKey) => {
        expect(() =>
          assertProps(SigningKeySection, { format: 'RPM', currentKey }, mountOptions()),
        ).not.toThrow();
      },
    );

    it.each([{ id: 'key-1' }, { fingerprint: 'F' }])('rejects %o', (currentKey) => {
      expect(() =>
        assertProps(SigningKeySection, { format: 'RPM', currentKey }, mountOptions()),
      ).toThrow(/Invalid prop/);
    });
  });

  describe('the format prop', () => {
    // No Apollo: the keys query reads the format's config, so it can't run without a format.
    it('is required', () => {
      expect(() =>
        assertProps(SigningKeySection, {}, { provide: { organizationGid: ORGANIZATION_GID } }),
      ).toThrow(/Missing required prop/);
    });
  });

  describe('when editing read-only and the keys cannot be read', () => {
    beforeEach(async () => {
      createComponent({
        currentKey: { id: 'key-1', fingerprint: 'F' },
        permissions: mockDeniedNamespacePermissions(),
        handler: jest.fn().mockRejectedValue(new Error('GraphQL error')),
      });
      await waitForPromises();
    });

    it('shows the key with no reason and no load failure alert', () => {
      expect(findAlert().exists()).toBe(false);
      expect(findDescription().exists()).toBe(false);
      expect(findKeyDisplay().props('fingerprint')).toBe('F');
    });
  });

  describe.each`
    case                                        | options                                                                                                  | message
    ${'the permissions could not be loaded'}    | ${{ permissionsLoadFailed: true }}                                                                       | ${'Your permissions could not be loaded, so you cannot change this key.'}
    ${'a key rotation is in progress'}          | ${{ rotationInProgress: true, permissions: mockNamespacePermissions(), repositoryName: 'rpm-releases' }} | ${'A key rotation is in progress. To swap or remove keys, use More actions on the repository page.'}
    ${'a rotation runs and permissions failed'} | ${{ rotationInProgress: true, permissionsLoadFailed: true }}                                             | ${'Your permissions could not be loaded, so you cannot change this key.'}
  `('when editing and $case', ({ options, message }) => {
    beforeEach(async () => {
      createComponent({ currentKey: { id: 'key-1', fingerprint: 'F' }, ...options });
      await waitForPromises();
    });

    it('shows the key read-only with the reason and sends no key', () => {
      expect(findSelect().exists()).toBe(false);
      expect(findDescription().text()).toBe(message);
      expect(findKeyDisplay().props('fingerprint')).toBe('F');
      expect(lastInput()).toBe(null);
    });
  });

  describe('when editing during a rotation with both keys', () => {
    const [DEFAULT_KEY, LEGACY_KEY] =
      mockRpmSigningKeysResponse().data.organization.artifactCentral.rpmSigningKeys.nodes;
    const UNLISTED_FINGERPRINT = '00000000000000000000AAAABBBBCCCCDDDDEEEE';
    const findRotation = () => wrapper.findByTestId('signing-key-rotation');
    const findKeyDisplays = () => findRotation().findAllComponents(SigningKeyDisplay);
    const findRepositoryLink = () => wrapper.findComponent(RouterLinkStub);

    const createRotating = (options = {}) =>
      createComponent({
        currentKey: { id: LEGACY_KEY.id, fingerprint: LEGACY_KEY.fingerprint },
        secondaryKey: { id: DEFAULT_KEY.id, fingerprint: DEFAULT_KEY.fingerprint },
        rotationInProgress: true,
        repositoryName: 'rpm-releases',
        permissions: mockNamespacePermissions(),
        ...options,
      });

    describe('and the viewer may manage keys', () => {
      beforeEach(async () => {
        createRotating();
        await waitForPromises();
      });

      it('points to the repository page for the rotation actions', () => {
        expect(findDescription().text()).toBe(
          'A key rotation is in progress. To swap or remove keys, use More actions on the repository page.',
        );
        expect(findRepositoryLink().props('to')).toEqual({
          name: 'repository_detail',
          params: { id: 'rpm-releases' },
        });
      });

      it('shows both keys read-only, by name, full fingerprint and default badge', () => {
        expect(findKeyDisplays().wrappers.map((display) => display.props())).toMatchObject([
          { name: 'legacy-key', fingerprint: LEGACY_KEY.fingerprint, isDefault: false },
          { name: 'release-key', fingerprint: DEFAULT_KEY.fingerprint, isDefault: true },
        ]);
        expect(findRotation().text()).toContain('Primary signing key');
        expect(findRotation().text()).toContain('Secondary signing key');
        expect(findSelect().exists()).toBe(false);
      });

      it('shows no rotation pointer in the read-only state', () => {
        expect(wrapper.findByTestId('signing-key-rotation-pointer').exists()).toBe(false);
      });

      it('says what hosts must trust and what ends an RPM rotation', () => {
        expect(wrapper.findByTestId('signing-key-rotation-end').text()).toBe(
          'Hosts must trust both keys during the rotation. It ends when an Artifact Admin removes the secondary key.',
        );
      });

      it('sends no key', () => {
        expect(lastInput()).toBe(null);
      });
    });

    describe('and the keys cannot be read', () => {
      beforeEach(async () => {
        createRotating({ handler: jest.fn().mockRejectedValue(new Error('GraphQL error')) });
        await waitForPromises();
      });

      it('shows both fingerprints with no names and no unavailable alert', () => {
        expect(findKeyDisplays().wrappers.map((display) => display.props())).toMatchObject([
          { name: null, fingerprint: LEGACY_KEY.fingerprint },
          { name: null, fingerprint: DEFAULT_KEY.fingerprint },
        ]);
        expect(findAlert().exists()).toBe(false);
      });
    });

    describe('and the registry is read-only', () => {
      beforeEach(async () => {
        createRotating({ isRegistryReadOnly: true });
        await waitForPromises();
      });

      it('does not point to the rotation actions the repository page hides', () => {
        expect(findDescription().exists()).toBe(false);
        expect(findRepositoryLink().exists()).toBe(false);
        expect(findKeyDisplays()).toHaveLength(2);
      });
    });

    describe('and the viewer may not manage keys', () => {
      beforeEach(async () => {
        createRotating({ permissions: mockDeniedNamespacePermissions() });
        await waitForPromises();
      });

      it('shows both keys with no reason, no rotation actions and no end line', () => {
        expect(findDescription().exists()).toBe(false);
        expect(findRepositoryLink().exists()).toBe(false);
        expect(findKeyDisplays()).toHaveLength(2);
        expect(findRotation().text()).toContain('Primary signing key');
        expect(wrapper.findByTestId('signing-key-rotation-end').exists()).toBe(false);
      });
    });

    describe('and the secondary key is not in the loaded list', () => {
      beforeEach(async () => {
        createRotating({ secondaryKey: { id: 'unlisted', fingerprint: UNLISTED_FINGERPRINT } });
        await waitForPromises();
      });

      it('shows its full fingerprint with no name, as an unlisted primary key does', () => {
        expect(findKeyDisplays().at(1).props()).toMatchObject({
          name: null,
          fingerprint: UNLISTED_FINGERPRINT,
          isDefault: false,
        });
      });
    });

    describe('for a Debian repository', () => {
      const [DEBIAN_KEY] =
        mockDebianSigningKeysResponse().data.organization.artifactCentral.debianSigningKeys.nodes;

      beforeEach(async () => {
        createRotating({
          format: 'DEBIAN',
          handler: jest.fn().mockResolvedValue(mockDebianSigningKeysResponse()),
          currentKey: { id: DEBIAN_KEY.id, fingerprint: DEBIAN_KEY.fingerprint },
          secondaryKey: { id: 'debian-next', fingerprint: UNLISTED_FINGERPRINT },
        });
        await waitForPromises();
      });

      it('says a swap also ends the rotation', () => {
        expect(wrapper.findByTestId('signing-key-rotation-end').text()).toBe(
          'Hosts must trust both keys during the rotation. It ends when an Artifact Admin swaps or removes the keys.',
        );
      });
    });
  });

  describe('when editing', () => {
    const [DEFAULT_KEY, LEGACY_KEY] =
      mockRpmSigningKeysResponse().data.organization.artifactCentral.rpmSigningKeys.nodes;
    const CURRENT_KEY = { id: LEGACY_KEY.id, fingerprint: LEGACY_KEY.fingerprint };

    describe('and the viewer may change the key', () => {
      beforeEach(async () => {
        createComponent({ currentKey: CURRENT_KEY, permissions: mockNamespacePermissions() });
        await waitForPromises();
      });

      it('shows the current key read-only, with no select', () => {
        expect(findKeyDisplay().props()).toMatchObject({
          name: 'legacy-key',
          fingerprint: CURRENT_KEY.fingerprint,
        });
        expect(findSelect().exists()).toBe(false);
      });

      it('offers a labelled icon button to change the key', () => {
        expect(findChangeKey().props('icon')).toBe('pencil');
        expect(findChangeKey().attributes()).toMatchObject({
          'aria-label': 'Change key',
          title: 'Change key',
        });
      });

      it('describes the key without the create-only default note', () => {
        expect(findDescription().text()).toBe(
          'Hosts use this key to verify the repository metadata.',
        );
      });

      it('shows no rotation pointer without a repository to link to', () => {
        expect(wrapper.findByTestId('signing-key-rotation-pointer').exists()).toBe(false);
      });

      it('sends no key and shows no warning', () => {
        expect(lastInput()).toBe(null);
        expect(findChangeWarning().exists()).toBe(false);
      });

      it('passes validation', () => {
        expect(wrapper.vm.validate()).toBe(true);
      });

      describe('and the viewer starts a key change', () => {
        beforeEach(async () => {
          await startKeyChange();
        });

        it('replaces the read-only key with the select, focused on the current key', () => {
          expect(findChangeKey().exists()).toBe(false);
          expect(findSelect().props()).toMatchObject({
            selected: CURRENT_KEY.id,
            toggleText: 'legacy-key',
          });
          expect(document.activeElement).toBe(findToggle());
        });

        it('marks only the current key in the list', () => {
          const [defaultOption, currentOption] = findOptions().wrappers;

          expect(currentOption.text()).toContain('Current');
          expect(defaultOption.text()).not.toContain('Current');
        });

        it('offers a labelled icon button to keep the current key', () => {
          expect(findKeepKey().props('icon')).toBe('go-back');
          expect(findKeepKey().attributes()).toMatchObject({
            'aria-label': 'Keep current key',
            title: 'Keep current key',
          });
        });

        it('still sends no key until another is chosen', () => {
          expect(lastInput()).toBe(null);
          expect(findChangeWarning().exists()).toBe(false);
        });

        describe('and another key is chosen', () => {
          beforeEach(async () => {
            await findSelect().vm.$emit('select', DEFAULT_KEY.id);
          });

          it('sends the chosen key', () => {
            expect(lastInput()).toEqual({ signingKeyId: DEFAULT_KEY.id });
          });

          it('warns which hosts break, naming both keys and the new fingerprint', () => {
            expect(findChangeWarning().text()).toBe(
              `Hosts that trust only legacy-key cannot install or update packages until they import release-key (${DEFAULT_KEY.fingerprint.slice(-16)}).`,
            );
          });

          describe('and the viewer keeps the current key', () => {
            beforeEach(async () => {
              findKeepKey().vm.$emit('click');
              await settle();
            });

            it('restores the read-only key, sends no key and drops the warning', () => {
              expect(findSelect().exists()).toBe(false);
              expect(findKeyDisplay().props('name')).toBe('legacy-key');
              expect(lastInput()).toBe(null);
              expect(findChangeWarning().exists()).toBe(false);
            });

            it('moves focus back to the change button', () => {
              expect(document.activeElement).toBe(findChangeKey().element);
            });

            describe('and starts a key change again', () => {
              beforeEach(async () => {
                await startKeyChange();
              });

              it('starts from the current key, not the earlier choice', () => {
                expect(findSelect().props('selected')).toBe(CURRENT_KEY.id);
                expect(lastInput()).toBe(null);
              });
            });
          });

          describe('and the current key is chosen back', () => {
            beforeEach(async () => {
              await findSelect().vm.$emit('select', CURRENT_KEY.id);
            });

            it('sends no key and drops the warning', () => {
              expect(lastInput()).toBe(null);
              expect(findChangeWarning().exists()).toBe(false);
            });
          });
        });
      });
    });

    describe('and the repository name is known but the registry is read-only', () => {
      beforeEach(async () => {
        createComponent({
          currentKey: CURRENT_KEY,
          permissions: mockNamespacePermissions(),
          repositoryName: 'rpm-releases',
          isRegistryReadOnly: true,
        });
        await waitForPromises();
      });

      it('shows no rotation pointer, because the repository page hides rotation', () => {
        expect(wrapper.findByTestId('signing-key-rotation-pointer').exists()).toBe(false);
      });
    });

    describe('and the repository name is known', () => {
      beforeEach(async () => {
        createComponent({
          currentKey: CURRENT_KEY,
          permissions: mockNamespacePermissions(),
          repositoryName: 'rpm-releases',
        });
        await waitForPromises();
      });

      it('points to rotation on the repository page as the outage-free path', () => {
        const pointer = wrapper.findByTestId('signing-key-rotation-pointer');

        expect(pointer.text()).toBe(
          'To change keys with no host outage, rotate the key from More actions on the repository page.',
        );
        expect(pointer.findComponent(RouterLinkStub).props('to')).toEqual({
          name: 'repository_detail',
          params: { id: 'rpm-releases' },
        });
      });

      describe('and the viewer starts a key change', () => {
        beforeEach(async () => {
          await startKeyChange();
        });

        it('keeps the pointer under the select', () => {
          expect(findSelect().exists()).toBe(true);
          expect(wrapper.findByTestId('signing-key-rotation-pointer').exists()).toBe(true);
        });
      });
    });

    describe('and the current key is not in the loaded list', () => {
      const UNLISTED_KEY = {
        id: '01937b2e-0000-7000-8000-000000000999',
        fingerprint: '00000000000000000000AAAABBBBCCCCDDDDEEEE',
      };

      beforeEach(async () => {
        createComponent({ currentKey: UNLISTED_KEY, permissions: mockNamespacePermissions() });
        await waitForPromises();
        await startKeyChange();
      });

      it('keeps it selected, named by the end of its fingerprint, and sends no key', () => {
        expect(findSelect().props()).toMatchObject({
          selected: UNLISTED_KEY.id,
          toggleText: 'Key ending in BBBBCCCCDDDDEEEE',
        });
        expect(lastInput()).toBe(null);
      });

      describe('and a listed key is chosen', () => {
        beforeEach(async () => {
          await findSelect().vm.$emit('select', DEFAULT_KEY.id);
        });

        it('names the current key by the end of its fingerprint in a whole sentence', () => {
          expect(findChangeWarning().text()).toBe(
            `Hosts that trust only the key ending in BBBBCCCCDDDDEEEE cannot install or update packages until they import release-key (${DEFAULT_KEY.fingerprint.slice(-16)}).`,
          );
        });
      });
    });

    describe('and the namespace has no listed keys', () => {
      beforeEach(async () => {
        createComponent({
          currentKey: CURRENT_KEY,
          permissions: mockNamespacePermissions(),
          handler: jest.fn().mockResolvedValue(mockRpmSigningKeysResponse({ nodes: [] })),
        });
        await waitForPromises();
        await startKeyChange();
      });

      it('still offers the current key, with no create button and no blocked submit', () => {
        expect(findSelect().props('selected')).toBe(CURRENT_KEY.id);
        expect(findButton().exists()).toBe(false);
        expect(wrapper.vm.validate()).toBe(true);
      });
    });

    describe.each`
      case                                       | permissions
      ${'the viewer may not manage keys'}        | ${mockDeniedNamespacePermissions()}
      ${'the namespace permissions are unknown'} | ${null}
    `('when $case', ({ permissions }) => {
      beforeEach(async () => {
        createComponent({ currentKey: CURRENT_KEY, permissions });
        await waitForPromises();
      });

      it('shows the current key read-only and sends no key', () => {
        expect(findSelect().exists()).toBe(false);
        expect(findManage().exists()).toBe(false);
        expect(findDescription().exists()).toBe(false);
        expect(findKeyDisplay().props()).toMatchObject({
          name: 'legacy-key',
          fingerprint: CURRENT_KEY.fingerprint,
          isDefault: false,
        });
        expect(lastInput()).toBe(null);
      });
    });

    describe('when the keys cannot be read', () => {
      beforeEach(async () => {
        createComponent({
          currentKey: CURRENT_KEY,
          permissions: mockNamespacePermissions(),
          handler: jest.fn().mockRejectedValue(new Error('GraphQL error')),
        });
        await waitForPromises();
      });

      it('says the repository keeps its key, shows the stored fingerprint, and sends no key', () => {
        expect(findAlert().text()).toBe(
          'Signing keys could not be loaded. The repository keeps its current key.',
        );
        expect(findKeyDisplay().props()).toMatchObject({
          fingerprint: CURRENT_KEY.fingerprint,
          name: null,
        });
        expect(findSelect().exists()).toBe(false);
        expect(lastInput()).toBe(null);
      });
    });
  });

  describe('when the keys cannot be read', () => {
    describe.each`
      case                   | handler
      ${'the field is null'} | ${() => jest.fn().mockResolvedValue(mockArtifactRegistryResponse({ __typename: 'ArtifactCentral', id: REGISTRY_ID, rpmSigningKeys: null }))}
      ${'the query fails'}   | ${() => jest.fn().mockRejectedValue(new Error('GraphQL error'))}
    `('when $case', ({ handler }) => {
      beforeEach(async () => {
        createComponent({ handler: handler() });
        await waitForPromises();
      });

      it('shows a warning and leaves the decision to the server', () => {
        expect(findAlert().props()).toMatchObject({ variant: 'warning', dismissible: false });
        expect(findAlert().text()).toBe(
          'Signing keys could not be loaded. The repository uses the default RPM signing key, if there is one.',
        );
        expect(findButton().exists()).toBe(false);
        expect(wrapper.vm.validate()).toBe(true);
      });
    });
  });

  describe('for Debian', () => {
    const DEFAULT_KEY = mockDebianSigningKey();
    const OTHER_KEY = mockDebianSigningKey({
      id: '01937b2e-0000-7000-8000-000000000a02',
      name: 'old-apt-key',
      fingerprint: '1111222233334444555566667777888899990000',
      default: false,
    });

    const createDebianComponent = ({ nodes = [DEFAULT_KEY, OTHER_KEY], ...options } = {}) =>
      createComponent({
        format: 'DEBIAN',
        handler: jest.fn().mockResolvedValue(mockDebianSigningKeysResponse({ nodes })),
        ...options,
      });

    describe('when there are keys', () => {
      beforeEach(async () => {
        createDebianComponent();
        await waitForPromises();
      });

      it('queries up to 20 Debian keys of the organization', () => {
        expect(signingKeysHandler).toHaveBeenCalledWith({
          organizationId: ORGANIZATION_GID,
          first: 20,
        });
      });

      it('offers each Debian key, with the default key selected', () => {
        expect(findSelect().props()).toMatchObject({
          selected: DEFAULT_KEY.id,
          toggleText: 'apt-key (default)',
        });
        expect(findOptions().wrappers.map((option) => option.text().replace(/\s+/g, ' '))).toEqual([
          'apt-key Default 23456789ABCDEF01',
          'old-apt-key 7777888899990000',
        ]);
      });

      it('sends the chosen key, and none again once the default is chosen back', async () => {
        expect(lastInput()).toBe(null);

        await findSelect().vm.$emit('select', OTHER_KEY.id);

        expect(lastInput()).toEqual({ signingKeyId: OTHER_KEY.id });

        await findSelect().vm.$emit('select', DEFAULT_KEY.id);

        expect(lastInput()).toBe(null);
      });

      it('opens the panel on only the Debian card from Manage signing keys', async () => {
        await findManage().trigger('click');

        expect(findPanel().props()).toMatchObject({
          open: true,
          addKeyFormat: null,
          formats: ['DEBIAN'],
        });
      });
    });

    describe('when there are no keys', () => {
      beforeEach(async () => {
        createDebianComponent({ nodes: [], permissions: mockNamespacePermissions() });
        await waitForPromises();
      });

      it('says a hosted Debian repository needs a key, and offers no selector', () => {
        expect(findDescription().text()).toBe(
          'Hosted Debian repositories need a signing key. Create one to sign the repository metadata.',
        );
        expect(findSelect().exists()).toBe(false);
        expect(lastInput()).toBe(null);
      });

      it('opens the signing keys panel on the Debian add form, with the permissions', async () => {
        expect(findButton().text()).toBe('Create signing key');

        await findButton().trigger('click');

        expect(findPanel().props()).toMatchObject({
          open: true,
          addKeyFormat: 'DEBIAN',
          formats: ['DEBIAN'],
          permissions: mockNamespacePermissions(),
        });
      });

      it('fails validation and shows why, referenced from the button', async () => {
        expect(wrapper.vm.validate()).toBe(false);
        await nextTick();

        expect(findError().text()).toBe(
          'Create a signing key before you create a Debian repository.',
        );
        expect(findError().attributes('role')).toBe('alert');
        expect(findButton().attributes('aria-describedby')).toBe(findError().attributes('id'));
      });

      describe('when an RPM key is created in the panel', () => {
        beforeEach(async () => {
          await findButton().trigger('click');
          findPanel().vm.$emit('key-created', { format: 'RPM', signingKey: mockRpmSigningKey() });
          await settle();
        });

        it('stays open', () => {
          expect(findPanel().props('open')).toBe(true);
        });
      });

      describe('when the first Debian key is created in the panel', () => {
        beforeEach(async () => {
          await findButton().trigger('click');
          findPanel().vm.$emit('key-created', { format: 'DEBIAN', signingKey: DEFAULT_KEY });
          await settle();
        });

        it('closes the panel', () => {
          expect(findPanel().props('open')).toBe(false);
        });

        describe('and the key list then holds the key', () => {
          beforeEach(async () => {
            signingKeysHandler.mockResolvedValue(
              mockDebianSigningKeysResponse({ nodes: [DEFAULT_KEY] }),
            );
            await wrapper.vm.$apollo.queries.signingKeys.refetch();
            await settle();
          });

          it('lists the new key in the selector and passes validation', () => {
            expect(findButton().exists()).toBe(false);
            expect(findSelect().props('selected')).toBe(DEFAULT_KEY.id);
            expect(wrapper.vm.validate()).toBe(true);
          });
        });
      });
    });

    describe.each`
      case                   | handler
      ${'the field is null'} | ${() => jest.fn().mockResolvedValue(mockArtifactRegistryResponse({ __typename: 'ArtifactCentral', id: REGISTRY_ID, debianSigningKeys: null }))}
      ${'the query fails'}   | ${() => jest.fn().mockRejectedValue(new Error('GraphQL error'))}
    `('when $case', ({ handler }) => {
      beforeEach(async () => {
        createComponent({ format: 'DEBIAN', handler: handler() });
        await waitForPromises();
      });

      it('warns that the default Debian key applies and leaves the decision to the server', () => {
        expect(findAlert().props()).toMatchObject({ variant: 'warning', dismissible: false });
        expect(findAlert().text()).toBe(
          'Signing keys could not be loaded. The repository uses the default Debian signing key, if there is one.',
        );
        expect(findButton().exists()).toBe(false);
        expect(lastInput()).toBe(null);
        expect(wrapper.vm.validate()).toBe(true);
      });
    });
  });
});

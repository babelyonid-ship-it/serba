import { GlDisclosureDropdown } from '@gitlab/ui';
import { stubComponent } from 'helpers/stub_component';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import RepositoriesActionsMenu from 'ee/packages_and_registries/artifact_registry/repositories/list/repositories_actions_menu.vue';
import { mockNamespacePermissions } from '../../mock_data';

describe('ArtifactRegistryRepositoriesActionsMenu', () => {
  let wrapper;

  const organizationAccessPath = '/o/default/-/access/artifact-central';

  const findMenu = () => wrapper.findComponentByTestId('more-actions');
  const findManageAccessItem = () => wrapper.findComponentByTestId('manage-access');
  const findSigningKeysItem = () => wrapper.findComponentByTestId('signing-keys');

  const createComponent = ({ propsData = {}, stubs = {}, provide = {}, glFeatures = {} } = {}) => {
    wrapper = shallowMountExtended(RepositoriesActionsMenu, {
      propsData: { permissions: mockNamespacePermissions(), ...propsData },
      provide: { glFeatures, ...provide },
      stubs,
    });
  };

  describe('when an item applies', () => {
    beforeEach(() => {
      createComponent({ provide: { organizationAccessPath } });
    });

    it('renders an icon-only tertiary menu that opens inward from the end by default', () => {
      expect(findMenu().props()).toMatchObject({
        icon: 'ellipsis_v',
        toggleText: 'More actions',
        textSrOnly: true,
        category: 'tertiary',
        noCaret: true,
        placement: 'bottom-end',
      });
    });
  });

  it('opens where the placement prop says', () => {
    createComponent({
      propsData: { placement: 'bottom-start' },
      provide: { organizationAccessPath },
    });

    expect(findMenu().props('placement')).toBe('bottom-start');
  });

  describe('the Manage access item', () => {
    it('links to the Organization access page', () => {
      createComponent({ provide: { organizationAccessPath } });

      expect(findManageAccessItem().props('item')).toEqual({
        text: 'Manage access',
        href: organizationAccessPath,
      });
    });

    it('does not follow the create repository verdict', () => {
      createComponent({
        propsData: { permissions: mockNamespacePermissions({ createRepository: false }) },
        provide: { organizationAccessPath },
      });

      expect(findManageAccessItem().exists()).toBe(true);
    });

    describe.each`
      description                                              | permissions                                                | path
      ${'the viewer cannot read role assignments'}             | ${mockNamespacePermissions({ readRoleAssignment: false })} | ${organizationAccessPath}
      ${'the namespace verdicts have not resolved'}            | ${undefined}                                               | ${organizationAccessPath}
      ${'the viewer cannot open the Organization access page'} | ${mockNamespacePermissions()}                              | ${null}
    `('when $description', ({ permissions, path }) => {
      beforeEach(() => {
        createComponent({ propsData: { permissions }, provide: { organizationAccessPath: path } });
      });

      it('renders no menu', () => {
        expect(findMenu().exists()).toBe(false);
        expect(findManageAccessItem().exists()).toBe(false);
      });
    });
  });

  describe('the Signing keys item', () => {
    const rpmUi = { artifactRegistryGoDebianRpm: true };

    describe('when the Go, Debian and RPM flag is on and the viewer can read', () => {
      beforeEach(() => {
        createComponent({ glFeatures: rpmUi });
      });

      it('shows the Signing keys item in the menu', () => {
        expect(findSigningKeysItem().exists()).toBe(true);
        expect(findMenu().exists()).toBe(true);
      });
    });

    describe.each`
      description                                   | glFeatures | permissions
      ${'the Go, Debian and RPM flag is off'}       | ${{}}      | ${mockNamespacePermissions()}
      ${'the viewer cannot read repositories'}      | ${rpmUi}   | ${mockNamespacePermissions({ readRepository: false })}
      ${'the namespace verdicts have not resolved'} | ${rpmUi}   | ${undefined}
    `('when $description', ({ glFeatures, permissions }) => {
      beforeEach(() => {
        createComponent({ propsData: { permissions }, glFeatures });
      });

      it('hides the Signing keys item and the menu', () => {
        expect(findSigningKeysItem().exists()).toBe(false);
        expect(findMenu().exists()).toBe(false);
      });
    });

    describe('when it is the only item that applies', () => {
      beforeEach(() => {
        createComponent({
          propsData: { permissions: mockNamespacePermissions({ readRoleAssignment: false }) },
          provide: { organizationAccessPath },
          glFeatures: rpmUi,
        });
      });

      it('renders the menu with the Signing keys item alone', () => {
        expect(findMenu().exists()).toBe(true);
        expect(findSigningKeysItem().props('item').text).toBe('Signing keys');
        expect(findManageAccessItem().exists()).toBe(false);
      });
    });

    describe('when chosen', () => {
      const closeAndFocus = jest.fn();

      beforeEach(() => {
        createComponent({
          glFeatures: rpmUi,
          stubs: {
            GlDisclosureDropdown: stubComponent(GlDisclosureDropdown, {
              methods: { closeAndFocus },
            }),
          },
        });

        findSigningKeysItem().props('item').action();
      });

      it('closes the menu and asks for the signing keys panel', () => {
        expect(closeAndFocus).toHaveBeenCalled();
        expect(wrapper.emitted('open-signing-keys')).toEqual([[]]);
      });
    });
  });
});

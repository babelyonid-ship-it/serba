import { GlDisclosureDropdown, GlDisclosureDropdownItem } from '@gitlab/ui';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import ActionsCell from 'ee/security_configuration/components/scan_profiles/actions_cell.vue';

describe('ActionsCell', () => {
  let wrapper;

  const itemWithStatus = (rawStatus, buildId = 'gid://gitlab/CommitStatus/123') => ({
    securityConfigurationPath: '/project/-/security/configuration',
    scanStatus: { rawStatus, buildId },
  });

  const createComponent = (props = {}, mountFn = shallowMountExtended) => {
    wrapper = mountFn(ActionsCell, {
      propsData: {
        item: itemWithStatus(undefined),
        hasProfile: false,
        ...props,
      },
    });
  };

  const findDropdown = () => wrapper.findComponent(GlDisclosureDropdown);
  const findDropdownItems = () => wrapper.findAllComponents(GlDisclosureDropdownItem);
  const findProfileActionItem = () => findDropdownItems().at(0);
  const findNavigationActionItem = () => findDropdownItems().at(1);
  const findTroubleshootItem = () => wrapper.findByTestId('troubleshoot-failure-item');

  it('renders a ⋮ dropdown', () => {
    createComponent();

    expect(findDropdown().exists()).toBe(true);
    expect(findDropdown().attributes('icon')).toBe('ellipsis_v');
  });

  describe('profile actions', () => {
    describe('when no profile is applied', () => {
      beforeEach(() => {
        createComponent({ hasProfile: false });
      });

      it('renders "Enable profile-based scanning" action that emits apply-profile', () => {
        expect(findProfileActionItem().props('item').text).toBe('Enable profile-based scanning');

        findProfileActionItem().props('item').action();

        expect(wrapper.emitted('apply-profile')).toStrictEqual([[]]);
      });
    });

    describe('when a profile is applied', () => {
      beforeEach(() => {
        createComponent({ hasProfile: true });
      });

      it('renders "Disable profile-based scanning" action that emits disable-profile', () => {
        expect(findProfileActionItem().props('item').text).toBe('Disable profile-based scanning');

        findProfileActionItem().props('item').action();

        expect(wrapper.emitted('disable-profile')).toStrictEqual([[]]);
      });
    });
  });

  describe('navigation actions', () => {
    it('renders "View project configuration" as a link to the project security configuration path', () => {
      createComponent();

      expect(findNavigationActionItem().props('item')).toMatchObject({
        text: 'View project configuration',
        href: '/project/-/security/configuration',
      });
    });
  });

  describe('troubleshoot failure action', () => {
    describe.each(['active', 'stale', 'unconfigured', 'pending', undefined])(
      'when item.scanStatus.rawStatus is %s',
      (rawStatus) => {
        beforeEach(() => {
          createComponent({ item: itemWithStatus(rawStatus) }, mountExtended);
        });

        it('does not render', () => {
          expect(findTroubleshootItem().exists()).toBe(false);
        });
      },
    );

    describe.each(['failed', 'warning'])('when item.scanStatus.rawStatus is %s', (rawStatus) => {
      beforeEach(() => {
        createComponent({ item: itemWithStatus(rawStatus) }, mountExtended);
      });

      it('renders', () => {
        expect(findTroubleshootItem().exists()).toBe(true);
        expect(findTroubleshootItem().text()).toContain('Troubleshoot failure');
      });
    });

    describe('when activated', () => {
      beforeEach(() => {
        createComponent({ item: itemWithStatus('failed') }, mountExtended);
      });

      it('emits troubleshoot-failure', () => {
        findTroubleshootItem().findComponent(GlDisclosureDropdownItem).vm.$emit('action');
        expect(wrapper.emitted('troubleshoot-failure')).toStrictEqual([[]]);
      });
    });

    describe.each(['failed', 'warning'])(
      'when the status is %s and buildId is missing (analyzer-only row)',
      (rawStatus) => {
        beforeEach(() => {
          createComponent({ item: itemWithStatus(rawStatus, null) }, mountExtended);
        });

        it('does not render', () => {
          expect(findTroubleshootItem().exists()).toBe(false);
        });
      },
    );
  });
});

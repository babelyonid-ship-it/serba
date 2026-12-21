import { GlIcon, GlPopover } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';

import ApprovalSettingsLockedIcon from 'ee/approvals/components/approval_settings/approval_settings_locked_icon.vue';
import { extendedWrapper } from 'helpers/vue_test_utils_helper';

describe('ApprovalSettingsLockedIcon', () => {
  const label = 'Foo';
  let wrapper;

  const createWrapper = (props = {}) => {
    wrapper = extendedWrapper(
      shallowMount(ApprovalSettingsLockedIcon, {
        propsData: { label, ...props },
        stubs: {
          GlIcon,
        },
      }),
    );
  };

  const findPopover = () => wrapper.findComponent(GlPopover);
  const findLockIcon = () => wrapper.findComponentByTestId('lock-icon');

  describe('rendering', () => {
    beforeEach(() => {
      createWrapper();
    });

    it('shows a lock icon', () => {
      expect(findLockIcon().props('name')).toBe('lock');
      expect(findLockIcon().attributes('id')).toMatch(/approval-settings-lock-icon-\d+/);
    });

    it('shows a popover for the lock icon', () => {
      expect(findPopover().props('target')).toBe(findLockIcon().attributes('id'));
    });

    it('configures the popover trigger and placement', () => {
      expect(findPopover().props()).toMatchObject({
        title: 'Setting enforced',
        triggers: 'hover focus',
        placement: 'top',
        container: 'viewport',
      });
    });

    describe('when lockedText is set', () => {
      let lockedText;

      beforeEach(() => {
        lockedText = 'Admin';
        createWrapper({ locked: true, lockedText });
      });

      it('then the popover content matches the lockedText', () => {
        expect(findPopover().attributes('content')).toBe(lockedText);
      });
    });

    describe('when lockedText is not set', () => {
      it('then the popover content is empty', () => {
        expect(findPopover().attributes('content')).toBe('');
      });
    });
  });
});

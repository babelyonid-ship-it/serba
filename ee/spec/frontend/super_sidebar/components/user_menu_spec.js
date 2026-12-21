import { GlDisclosureDropdown } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import { stubComponent } from 'helpers/stub_component';
import waitForPromises from 'helpers/wait_for_promises';
import UserMenu from '~/super_sidebar/components/user_menu.vue';
import UserMenuUpgradeSubscription from 'ee_component/super_sidebar/components/user_menu_upgrade_subscription.vue';
import UserMenuExplorePremium from 'ee_component/super_sidebar/components/user_menu_explore_premium.vue';
import UserMenuMemoryItem from 'ee_component/ai/user_memory/components/user_menu_memory_item.vue';
import { userMenuMockData } from '../mock_data';

describe('UserMenu component', () => {
  let wrapper;
  const findUserMenuUpgradeSubscription = () => wrapper.findComponent(UserMenuUpgradeSubscription);
  const findUserMenuExplorePremium = () => wrapper.findComponent(UserMenuExplorePremium);
  const findUserMenuMemoryItem = () => wrapper.findComponent(UserMenuMemoryItem);
  const showDropdown = async () => {
    wrapper.findComponent(GlDisclosureDropdown).vm.$emit('shown');
    await waitForPromises();
  };

  const createWrapper = async (userDataChanges = {}, stubs = {}) => {
    wrapper = mountExtended(UserMenu, {
      propsData: {
        data: {
          ...userMenuMockData,
          ...userDataChanges,
        },
      },
      stubs: {
        GlAvatar: true,
        GlIcon: true,
        UserMenuProfileItem: true,
        UserCounts: true,
        WhatsNewForYouMenuItem: true,
        UserMenuUpgradeSubscription: true,
        UserMenuExplorePremium: true,
        UserMenuMemoryItem: true,
        SetStatusModal: true,
        ...stubs,
      },
      provide: {
        isImpersonating: false,
        isSaas: false,
      },
    });
    await showDropdown();
  };

  describe('Upgrade subscription component', () => {
    describe('when upgrade_link is not provided', () => {
      it('should not render the upgrade subscription component', async () => {
        await createWrapper();
        expect(findUserMenuUpgradeSubscription().exists()).toBe(false);
      });
    });

    describe('when upgrade_link is provided', () => {
      const upgradeLink = {
        url: '/groups/test-group/-/billings',
        text: 'Upgrade subscription',
      };

      it('renders the upgrade subscription component with the upgrade_link prop', async () => {
        await createWrapper({ upgrade_link: upgradeLink });
        expect(findUserMenuUpgradeSubscription().props('upgradeLink')).toEqual(upgradeLink);
      });
    });
  });

  describe('Memory item', () => {
    describe.each`
      showUserMemoryItem | exists
      ${undefined}       | ${false}
      ${false}           | ${false}
      ${true}            | ${true}
    `('when show_user_memory_item is $showUserMemoryItem', ({ showUserMemoryItem, exists }) => {
      beforeEach(async () => {
        await createWrapper({ show_user_memory_item: showUserMemoryItem });
      });

      it(`renders: ${exists}`, () => {
        expect(findUserMenuMemoryItem().exists()).toBe(exists);
      });
    });
  });

  describe('Explore Premium component', () => {
    describe('when explore_premium is not provided', () => {
      it('does not render the explore premium component', async () => {
        await createWrapper();
        expect(findUserMenuExplorePremium().exists()).toBe(false);
      });
    });

    describe('when explore_premium is provided', () => {
      const explorePremium = { group_id: 7, requested: false };

      it('renders the explore premium component with the group id and requested props', async () => {
        await createWrapper({ explore_premium: explorePremium });

        expect(findUserMenuExplorePremium().props()).toMatchObject({
          groupId: explorePremium.group_id,
          requested: explorePremium.requested,
        });
      });

      it('forwards the action event to close the dropdown', async () => {
        await createWrapper({ explore_premium: explorePremium });
        const closeSpy = jest.fn();
        wrapper.vm.$refs.userDropdown.close = closeSpy;

        findUserMenuExplorePremium().vm.$emit('action');

        expect(closeSpy).toHaveBeenCalled();
      });

      describe('when the dropdown is shown', () => {
        let handleMenuShown;
        beforeEach(async () => {
          handleMenuShown = jest.fn();
          await createWrapper(
            { explore_premium: explorePremium },
            {
              UserMenuExplorePremium: stubComponent(UserMenuExplorePremium, {
                methods: { handleMenuShown },
              }),
            },
          );
        });

        it('calls handleMenuShown on the explore premium item', () => {
          expect(handleMenuShown).toHaveBeenCalledTimes(1);
        });

        it('calls handleMenuShown again on reopening', async () => {
          await showDropdown();

          expect(handleMenuShown).toHaveBeenCalledTimes(2);
        });
      });
    });
  });
});

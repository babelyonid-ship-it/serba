import { defineAsyncComponent } from 'vue';
import { GlDisclosureDropdown, GlDisclosureDropdownGroup } from '@gitlab/ui';
import { within } from '@testing-library/dom';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import { setVueErrorHandler } from 'helpers/set_vue_error_handler';
import waitForPromises from 'helpers/wait_for_promises';
import HelpCenter from '~/super_sidebar/components/help_center.vue';
import HelpCenterContent from '~/super_sidebar/components/help_center_content.vue';
import WhatsNewForYouMenuItem from '~/whats_new/components/whats_new_for_you_menu_item.vue';
import { helpPagePath } from '~/helpers/help_page_helper';
import { FORUM_URL, PROMO_URL, CONTRIBUTE_URL } from '~/constants';
import { mockTracking } from 'helpers/tracking_helper';
import HelpCenterUpgradeSubscription from 'ee_component/super_sidebar/components/help_center_upgrade_subscription.vue';
import { sidebarData, loggedOutSidebarData } from '../mock_data';

describe('HelpCenter component', () => {
  let wrapper;
  let trackingSpy;
  const findDropdown = () => wrapper.findComponent(GlDisclosureDropdown);
  const findAllGroups = () => wrapper.findAllComponents(GlDisclosureDropdownGroup);
  const findDropdownGroup = (i = 0) => findAllGroups().at(i);
  const withinComponent = () => within(wrapper.element);
  const findButton = (name) => withinComponent().getByRole('button', { name });
  const findUpgradeButton = () => wrapper.findComponent(HelpCenterUpgradeSubscription);
  const findWhatsNewForYouMenuItem = () => wrapper.findComponent(WhatsNewForYouMenuItem);

  const showDropdown = async () => {
    findDropdown().vm.$emit('shown');
    await waitForPromises();
  };

  const createWrapper = (sidebarDataOverride = sidebarData, provide = {}, stubs = {}) => {
    wrapper = mountExtended(HelpCenter, {
      propsData: { sidebarData: sidebarDataOverride },
      stubs: { HelpCenterUpgradeSubscription: true, ...stubs },
      provide: {
        isSaas: false,
        isIconOnly: false,
        ...provide,
      },
    });
    trackingSpy = mockTracking(undefined, wrapper.element, jest.spyOn);
  };

  const createAndShowWrapper = async (sidebarDataOverride = sidebarData, provide = {}) => {
    createWrapper(sidebarDataOverride, provide);
    await showDropdown();
  };

  const trackingAttrs = (label) => {
    return {
      'data-track-action': 'click_link',
      'data-track-property': 'nav_help_menu',
      'data-track-label': label,
    };
  };

  const PRIVACY_HELP_ITEM = {
    text: 'Privacy statement',
    href: `${PROMO_URL}/privacy`,
    extraAttrs: trackingAttrs('privacy'),
  };

  const getDefaultHelpItems = (customSidebarData = sidebarData) => [
    { text: HelpCenter.i18n.help, href: helpPagePath(), extraAttrs: trackingAttrs('help') },
    {
      text: 'Support',
      href: customSidebarData.support_path,
      extraAttrs: trackingAttrs('support'),
    },
    {
      text: 'GitLab documentation',
      href: '/help/docs',
      extraAttrs: trackingAttrs('gitlab_documentation'),
    },
    {
      text: 'GitLab University',
      href: 'https://university.gitlab.com',
      extraAttrs: trackingAttrs('gitlab_university'),
    },
    {
      text: 'Compare GitLab plans',
      href: customSidebarData.compare_plans_url,
      extraAttrs: trackingAttrs('compare_gitlab_plans'),
    },
    {
      text: 'GitLab community forum',
      href: FORUM_URL,
      extraAttrs: trackingAttrs('community_forum'),
    },
    {
      text: 'Contribute to GitLab',
      href: CONTRIBUTE_URL,
      extraAttrs: trackingAttrs('contribute_to_gitlab'),
    },
    {
      text: 'Provide feedback',
      href: `${PROMO_URL}/submit-feedback`,
      extraAttrs: trackingAttrs('submit_feedback'),
    },
  ];

  describe('lazy loading dropdown content', () => {
    it('does not render dropdown content before the dropdown is shown', () => {
      createWrapper();

      expect(findAllGroups()).toHaveLength(0);
      expect(wrapper.findByTestId('help-center-loading').exists()).toBe(false);
    });

    it('shows a loading spinner while dropdown content is loading', async () => {
      const { promise, resolve } = Promise.withResolvers();
      createWrapper(sidebarData, {}, { HelpCenterContent: defineAsyncComponent(() => promise) });

      await showDropdown();

      expect(wrapper.findByTestId('help-center-loading').exists()).toBe(true);

      // Avoid matching the loaded component against its own named stub.
      resolve({ extends: HelpCenterContent });
      await waitForPromises();

      expect(wrapper.findByTestId('help-center-loading').exists()).toBe(false);
      expect(findAllGroups()).toHaveLength(2);
    });

    it('reports chunk load failures to Sentry, renders an error state, and retries on reopening', async () => {
      const chunkError = new Error('Loading chunk super_sidebar_help_center_content failed');
      let mockError = chunkError;
      let IsolatedHelpCenter;
      let IsolatedSentry;
      const LoadedContentStub = {
        name: 'HelpCenterContent',
        mounted() {
          this.$emit('ready');
        },
        render(h) {
          return h('div', { attrs: { 'data-testid': 'loaded-help-center-content' } });
        },
      };

      // eslint-disable-next-line global-require
      const sharedVue = require('vue');
      // eslint-disable-next-line global-require
      const sharedGitlabUi = require('@gitlab/ui');

      jest.isolateModules(() => {
        jest.doMock('vue', () => sharedVue);
        jest.doMock('@gitlab/ui', () => sharedGitlabUi);
        jest.doMock('~/super_sidebar/components/help_center_content.vue', () => {
          if (mockError) {
            throw mockError;
          }
          return {
            __esModule: true,
            default: LoadedContentStub,
          };
        });
        // eslint-disable-next-line global-require
        IsolatedSentry = require('~/sentry/sentry_browser_wrapper');
        // eslint-disable-next-line global-require
        IsolatedHelpCenter = require('~/super_sidebar/components/help_center.vue').default;
      });

      const captureSpy = jest
        .spyOn(IsolatedSentry, 'captureException')
        .mockImplementation(() => {});

      try {
        wrapper = mountExtended(IsolatedHelpCenter, {
          propsData: { sidebarData },
          stubs: { HelpCenterUpgradeSubscription: true },
          provide: {
            isSaas: false,
            isIconOnly: false,
          },
        });

        findDropdown().vm.$emit('shown');
        await waitForPromises();

        expect(captureSpy).toHaveBeenCalledWith(chunkError, {
          tags: { feature_category: 'navigation' },
        });
        expect(wrapper.findByTestId('help-center-load-error').exists()).toBe(true);
        expect(wrapper.findByTestId('help-center-loading').exists()).toBe(false);
        expect(wrapper.findByTestId('loaded-help-center-content').exists()).toBe(false);

        mockError = null;
        findDropdown().vm.$emit('shown');
        await waitForPromises();

        expect(wrapper.findByTestId('help-center-load-error').exists()).toBe(false);
        expect(wrapper.findByTestId('loaded-help-center-content').exists()).toBe(true);
      } finally {
        captureSpy.mockRestore();
        jest.dontMock('~/super_sidebar/components/help_center_content.vue');
      }
    });

    it('does not swallow errors from unrelated descendant components', async () => {
      const childError = new Error('Child render failure');
      const errorHandler = jest.fn();
      const ThrowingWhatsNewForYouMenuItem = {
        render() {
          throw childError;
        },
      };
      createWrapper(
        loggedOutSidebarData,
        {},
        { WhatsNewForYouMenuItem: ThrowingWhatsNewForYouMenuItem },
      );
      setVueErrorHandler({ instance: wrapper.vm, handler: errorHandler });

      await showDropdown();

      expect(errorHandler).toHaveBeenCalledWith(childError, expect.anything(), expect.any(String));
      expect(wrapper.findByTestId('help-center-load-error').exists()).toBe(false);
    });
  });

  describe('default', () => {
    beforeEach(async () => {
      await createAndShowWrapper();
    });

    it('renders menu items', () => {
      expect(findDropdownGroup(0).props('group').items).toEqual(getDefaultHelpItems());

      expect(findDropdownGroup(1).props('group').items).toEqual([
        expect.objectContaining({ text: 'Keyboard shortcuts' }),
      ]);
    });

    it('does not render privacy item if not in SaaS mode', async () => {
      await createAndShowWrapper(sidebarData, { isSaas: false });

      expect(findDropdownGroup(0).props('group').items).toEqual(getDefaultHelpItems());
    });

    it('renders privacy item if in SaaS mode', async () => {
      await createAndShowWrapper(sidebarData, { isSaas: true });

      expect(findDropdownGroup(0).props('group').items).toEqual([
        ...getDefaultHelpItems(),
        PRIVACY_HELP_ITEM,
      ]);
    });

    describe('compare plans URL', () => {
      it('uses the compare_plans_url provided in sidebarData', async () => {
        const customSidebarData = {
          ...sidebarData,
          compare_plans_url: '/custom/billing/path',
        };

        await createAndShowWrapper(customSidebarData);

        const helpItems = findDropdownGroup(0).props('group').items;
        const plansItem = helpItems.find((item) => item.text === 'Compare GitLab plans');

        expect(plansItem.href).toBe('/custom/billing/path');
      });

      it('uses the compare_plans_url from sidebarData', async () => {
        await createAndShowWrapper();

        const helpItems = findDropdownGroup(0).props('group').items;
        const plansItem = helpItems.find((item) => item.text === 'Compare GitLab plans');

        expect(plansItem.href).toBe(sidebarData.compare_plans_url);
      });
    });

    describe('with GitLab version check feature enabled', () => {
      beforeEach(async () => {
        await createAndShowWrapper({
          ...sidebarData,
          show_version_check: true,
        });
      });

      it('shows version information as first item', () => {
        expect(findDropdownGroup(0).props('group').items).toEqual([
          {
            text: 'Your GitLab version',
            href: helpPagePath('update/_index.md'),
            version: '16.0',
            extraAttrs: trackingAttrs('version_help_dropdown'),
          },
        ]);
      });
    });

    describe('when Terms of Service and Data Privacy is set', () => {
      it('shows link to Terms of Service and Data Privacy', async () => {
        const customSidebarData = {
          ...sidebarData,
          has_terms: true,
        };

        await createAndShowWrapper(customSidebarData);

        expect(findDropdownGroup(0).props('group').items).toEqual([
          ...getDefaultHelpItems(customSidebarData),
          expect.objectContaining({
            text: 'Terms and privacy',
            href: '/-/users/terms',
            extraAttrs: {
              ...trackingAttrs('terms'),
            },
          }),
        ]);
      });

      it('does not show link to Terms of Service and Data Privacy on SaaS even if it is set', async () => {
        const customSidebarData = {
          ...sidebarData,
          has_terms: true,
        };

        await createAndShowWrapper(customSidebarData, { isSaas: true });

        expect(findDropdownGroup(0).props('group').items).toEqual([
          ...getDefaultHelpItems(customSidebarData),
          PRIVACY_HELP_ITEM,
        ]);
      });
    });

    describe('when Terms of Service and Data Privacy is not set', () => {
      beforeEach(async () => {
        await createAndShowWrapper({
          ...sidebarData,
          has_terms: false,
        });
      });

      it('does not show link to Terms of Service and Data Privacy', () => {
        const menuItems = findDropdownGroup(0)
          .props('group')
          .items.map(({ text }) => text);
        expect(menuItems).not.toContain('Terms and privacy');
      });
    });

    describe('keyboard shortcuts', () => {
      let button;

      beforeEach(() => {
        button = findButton('Keyboard shortcuts');
      });

      it('shows the keyboard shortcuts modal', () => {
        expect(button.classList.contains('js-shortcuts-modal-trigger')).toBe(true);
      });

      it('has Snowplow tracking attributes', () => {
        expect(findButton('Keyboard shortcuts').dataset).toEqual(
          expect.objectContaining({
            trackAction: 'click_button',
            trackLabel: 'keyboard_shortcuts_help',
            trackProperty: 'nav_help_menu',
          }),
        );
      });
    });

    describe('dropdown toggle', () => {
      describe('when dropdown is shown', () => {
        beforeEach(() => {
          findDropdown().vm.$emit('shown');
        });

        it('tracks Snowplow event', () => {
          expect(trackingSpy).toHaveBeenCalledWith(undefined, 'click_toggle', {
            label: 'show_help_dropdown',
            property: 'nav_help_menu',
          });
        });
      });

      describe('when dropdown is hidden', () => {
        beforeEach(() => {
          findDropdown().vm.$emit('hidden');
        });

        it('tracks Snowplow event', () => {
          expect(trackingSpy).toHaveBeenCalledWith(undefined, 'click_toggle', {
            label: 'hide_help_dropdown',
            property: 'nav_help_menu',
          });
        });
      });
    });
  });

  describe("What's new for you", () => {
    describe('when logged out', () => {
      it('renders WhatsNewForYouMenuItem with help_menu placement', async () => {
        await createAndShowWrapper(loggedOutSidebarData);
        const item = findWhatsNewForYouMenuItem();

        expect(item.exists()).toBe(true);
        expect(item.props('placement')).toBe('help_menu');
        expect(item.props('trackingProperty')).toBe('nav_help_menu');
        expect(item.props('sidebarData')).toBe(loggedOutSidebarData);
      });
    });

    describe('when logged in', () => {
      it('does not render WhatsNewForYouMenuItem in the help menu', async () => {
        await createAndShowWrapper();
        expect(findWhatsNewForYouMenuItem().exists()).toBe(false);
      });
    });
  });

  describe('when free_group_upgrade_link is provided', () => {
    beforeEach(() => {
      createWrapper({ ...sidebarData, free_group_upgrade_link: '/groups/my-group/-/billings' });
    });

    it('renders upgrade subscription button', () => {
      expect(findUpgradeButton().exists()).toBe(true);
    });
  });

  describe('when free_group_upgrade_link is not provided', () => {
    beforeEach(() => {
      createWrapper();
    });

    it('does not render upgrade subscription button', () => {
      expect(findUpgradeButton().exists()).toBe(false);
    });
  });
});

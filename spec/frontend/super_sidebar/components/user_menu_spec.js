import MockAdapter from 'axios-mock-adapter';
import { GlAvatar, GlDisclosureDropdown } from '@gitlab/ui';
import { defineAsyncComponent, nextTick } from 'vue';
import { HTTP_STATUS_INTERNAL_SERVER_ERROR, HTTP_STATUS_OK } from '@gitlab/frontend-utils';
import axios from '~/lib/utils/axios_utils';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import { stubComponent } from 'helpers/stub_component';
import { updateGlobalTodoCount } from '~/sidebar/utils';
import UserCounts from '~/super_sidebar/components/user_counts.vue';
import { fetchUserCounts } from '~/super_sidebar/user_counts_fetch';
import UserMenu from '~/super_sidebar/components/user_menu.vue';
import UserMenuContent from '~/super_sidebar/components/user_menu_content.vue';
import UserMenuProfileItem from '~/super_sidebar/components/user_menu_profile_item.vue';
import WhatsNewForYouMenuItem from '~/whats_new/components/whats_new_for_you_menu_item.vue';
import SetStatusModal from '~/set_status_modal/set_status_modal_wrapper.vue';
import { mockTracking } from 'helpers/tracking_helper';
import { visitUrl, refreshCurrentPage } from '~/lib/utils/url_utility';
import * as gitlabNext from '~/lib/utils/gitlab_next';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { setVueErrorHandler } from 'helpers/set_vue_error_handler';
import waitForPromises from 'helpers/wait_for_promises';
import { logError } from '~/lib/logger';
import { userMenuMockData, userMenuMockStatus, userMenuMockPipelineMinutes } from '../mock_data';

jest.mock('~/sentry/sentry_browser_wrapper');
jest.mock('~/lib/utils/url_utility');
jest.mock('~/lib/logger');
jest.mock('~/super_sidebar/user_counts_fetch');

describe('UserMenu component', () => {
  let wrapper;
  let trackingSpy;
  const findDropdown = () => wrapper.findComponent(GlDisclosureDropdown);
  const findSetStatusModal = () => wrapper.findComponent(SetStatusModal);
  const showDropdown = async () => {
    findDropdown().vm.$emit('shown');
    await waitForPromises();
  };
  const findStopImpersonationButton = () => wrapper.findByTestId('stop-impersonation-btn');

  const closeDropdownSpy = jest.fn();

  const createWrapper = (userDataChanges = {}, stubs = {}, provide = {}) => {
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
        SetStatusModal: stubComponent(SetStatusModal),
        ...stubs,
      },
      provide: {
        isImpersonating: false,
        isSaas: false,
        ...provide,
      },
    });

    trackingSpy = mockTracking(undefined, wrapper.element, jest.spyOn);
  };

  const createAndShowWrapper = async (userDataChanges = {}, stubs = {}, provide = {}) => {
    createWrapper(userDataChanges, stubs, provide);
    await showDropdown();
  };

  describe('Toggle button', () => {
    let toggle;

    beforeEach(() => {
      createWrapper();
      toggle = wrapper.findByTestId('base-dropdown-toggle');
    });

    it('renders User Avatar in a toggle', () => {
      const avatar = toggle.findComponent(GlAvatar);
      expect(avatar.exists()).toBe(true);
      expect(avatar.props()).toMatchObject({
        entityName: userMenuMockData.name,
        src: userMenuMockData.avatar_url,
      });
    });

    it('updates avatar url on custom avatar update event', async () => {
      const url = `${userMenuMockData.avatar_url}-new-avatar`;

      document.dispatchEvent(new CustomEvent('userAvatar:update', { detail: { url } }));
      await nextTick();

      const avatar = toggle.findComponent(GlAvatar);
      expect(avatar.exists()).toBe(true);
      expect(avatar.props()).toMatchObject({
        entityName: userMenuMockData.name,
        src: url,
      });
    });

    it('renders screen reader text', () => {
      expect(toggle.find('.gl-sr-only').text()).toBe(`${userMenuMockData.name} user’s menu`);
    });
  });

  describe('Impersonate', () => {
    describe('when not impersonating another user', () => {
      it('does not render the "Stop impersonation" button', () => {
        createWrapper(
          {},
          {},
          {
            isImpersonating: false,
          },
        );
        expect(findStopImpersonationButton().exists()).toBe(false);
      });
    });

    describe('when impersonating another user', () => {
      it('renders the "Stop impersonation" button', () => {
        createWrapper(
          {},
          {},
          {
            isImpersonating: true,
          },
        );
        expect(findStopImpersonationButton().exists()).toBe(true);
        expect(findStopImpersonationButton().attributes('href')).toBe('/admin/impersonation');
      });
    });
  });

  describe('lazy loading dropdown content', () => {
    describe('with top bar counts', () => {
      let topBarCounts;

      beforeEach(() => {
        const data = {
          ...userMenuMockData,
          user_counts: { todos: 3, assigned_merge_requests: null },
        };
        topBarCounts = mountExtended(UserCounts, { propsData: { sidebarData: data } });
        createWrapper(data);
      });

      it('keeps both to-do counters current on first open and after menu teardown', async () => {
        updateGlobalTodoCount(-1);
        await showDropdown();

        expect(wrapper.findByTestId('todos-shortcut-button').text()).toBe('2');
        expect(topBarCounts.findByTestId('todos-shortcut-button').text()).toBe('2');

        wrapper.destroy();
        updateGlobalTodoCount(-1);
        await nextTick();

        expect(topBarCounts.findByTestId('todos-shortcut-button').text()).toBe('1');
      });

      it('fetches missing counts only once across both instances', async () => {
        await showDropdown();

        expect(fetchUserCounts).toHaveBeenCalledTimes(1);
      });
    });

    it('does not render dropdown content before the dropdown is shown', () => {
      createWrapper();

      expect(wrapper.findComponent(UserMenuProfileItem).exists()).toBe(false);
      expect(wrapper.findByTestId('user-menu-loading').exists()).toBe(false);
    });

    it('shows a loading spinner while dropdown content is loading', async () => {
      const { promise, resolve } = Promise.withResolvers();
      createWrapper({}, { UserMenuContent: defineAsyncComponent(() => promise) });

      await showDropdown();

      expect(wrapper.findByTestId('user-menu-loading').exists()).toBe(true);

      // Avoid matching the loaded component against its own named stub.
      resolve({ extends: UserMenuContent });
      await waitForPromises();

      expect(wrapper.findByTestId('user-menu-loading').exists()).toBe(false);
      expect(wrapper.findComponent(UserMenuProfileItem).exists()).toBe(true);
    });

    it('reports chunk load failures to Sentry, renders an error state, and retries on reopening', async () => {
      const chunkError = new Error('Loading chunk super_sidebar_user_menu_content failed');
      let mockError = chunkError;
      let IsolatedUserMenu;
      let IsolatedSentry;
      const LoadedContentStub = {
        name: 'UserMenuContent',
        mounted() {
          this.$emit('ready');
        },
        render(h) {
          return h('div', { attrs: { 'data-testid': 'loaded-user-menu-content' } });
        },
      };

      // eslint-disable-next-line global-require
      const sharedVue = require('vue');
      // eslint-disable-next-line global-require
      const sharedGitlabUi = require('@gitlab/ui');

      jest.isolateModules(() => {
        jest.doMock('vue', () => sharedVue);
        jest.doMock('@gitlab/ui', () => sharedGitlabUi);
        jest.doMock('~/super_sidebar/components/user_menu_content.vue', () => {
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
        IsolatedUserMenu = require('~/super_sidebar/components/user_menu.vue').default;
      });

      const captureSpy = jest
        .spyOn(IsolatedSentry, 'captureException')
        .mockImplementation(() => {});

      try {
        wrapper = mountExtended(IsolatedUserMenu, {
          propsData: {
            data: userMenuMockData,
          },
          provide: {
            isImpersonating: false,
          },
        });

        findDropdown().vm.$emit('shown');
        await waitForPromises();

        expect(captureSpy).toHaveBeenCalledWith(chunkError, {
          tags: { feature_category: 'navigation' },
        });
        expect(wrapper.findByTestId('user-menu-load-error').exists()).toBe(true);
        expect(wrapper.findByTestId('user-menu-loading').exists()).toBe(false);
        expect(wrapper.findByTestId('loaded-user-menu-content').exists()).toBe(false);

        mockError = null;
        findDropdown().vm.$emit('shown');
        await waitForPromises();

        expect(wrapper.findByTestId('user-menu-load-error').exists()).toBe(false);
        expect(wrapper.findByTestId('loaded-user-menu-content').exists()).toBe(true);
      } finally {
        captureSpy.mockRestore();
        jest.dontMock('~/super_sidebar/components/user_menu_content.vue');
      }
    });

    it('does not swallow errors from unrelated descendant components', async () => {
      const childError = new Error('Child render failure');
      const errorHandler = jest.fn();
      const ThrowingSetStatusModal = {
        render() {
          throw childError;
        },
      };
      const status = { ...userMenuMockStatus, can_update: true };
      await createAndShowWrapper({ status }, { SetStatusModal: ThrowingSetStatusModal });
      setVueErrorHandler({ instance: wrapper.vm, handler: errorHandler });

      wrapper.findComponentByTestId('status-item').vm.$emit('action');
      await nextTick();

      expect(errorHandler).toHaveBeenCalledWith(childError, expect.anything(), expect.any(String));
      expect(wrapper.findByTestId('user-menu-load-error').exists()).toBe(false);
      expect(wrapper.findComponent(UserMenuProfileItem).exists()).toBe(true);
    });
  });

  describe('User Menu Group', () => {
    it('renders and passes data to it', async () => {
      await createAndShowWrapper();
      const userMenuProfileItem = wrapper.findComponent(UserMenuProfileItem);
      expect(userMenuProfileItem.exists()).toBe(true);
      expect(userMenuProfileItem.props('user')).toEqual(userMenuMockData);
    });
  });

  describe('User status item', () => {
    let item;

    const setItem = async ({
      can_update: canUpdate = false,
      busy = false,
      customized = false,
      stubs,
    } = {}) => {
      await createAndShowWrapper(
        { status: { ...userMenuMockStatus, can_update: canUpdate, busy, customized } },
        stubs,
      );
      item = wrapper.findComponentByTestId('status-item');
    };

    describe('When user cannot update the status', () => {
      it('does not render the status menu item', async () => {
        await setItem();
        expect(item.exists()).toBe(false);
      });
    });

    describe('When user can update the status', () => {
      it('renders the status menu item', async () => {
        await setItem({ can_update: true });
        expect(item.exists()).toBe(true);
        expect(item.find('button').attributes()).toMatchObject({
          'data-track-property': 'nav_user_menu',
          'data-track-action': 'click_link',
          'data-track-label': 'user_edit_status',
        });
      });

      describe('when the status item has not been clicked', () => {
        it('does not close the dropdown', async () => {
          await setItem({
            can_update: true,
            stubs: {
              GlDisclosureDropdown: stubComponent(GlDisclosureDropdown, {
                methods: {
                  close: closeDropdownSpy,
                },
              }),
            },
          });

          expect(closeDropdownSpy).not.toHaveBeenCalled();
        });
      });

      describe('when status modal opened', () => {
        beforeEach(async () => {
          await setItem({
            can_update: true,
            stubs: {
              GlDisclosureDropdown: stubComponent(GlDisclosureDropdown, {
                methods: {
                  close: closeDropdownSpy,
                },
              }),
            },
          });
          item.vm.$emit('action');
        });

        it('should close the dropdown', () => {
          expect(closeDropdownSpy).toHaveBeenCalled();
        });
      });

      describe('renders correct label', () => {
        describe.each`
          busy     | customized | label
          ${false} | ${false}   | ${'Set status'}
          ${false} | ${true}    | ${'Edit status'}
          ${true}  | ${false}   | ${'Edit status'}
          ${true}  | ${true}    | ${'Edit status'}
        `('when busy is "$busy" and customized is "$customized"', ({ busy, customized, label }) => {
          beforeEach(async () => {
            await setItem({ can_update: true, busy, customized });
          });

          it('renders the expected label', () => {
            expect(item.text()).toBe(label);
          });
        });
      });
    });
  });

  describe('set status modal', () => {
    describe('when the user cannot update the status', () => {
      it('should not render the modal', async () => {
        await createAndShowWrapper({
          status: { ...userMenuMockStatus, can_update: false },
        });

        expect(findSetStatusModal().exists()).toBe(false);
      });
    });

    describe('when the user can update the status', () => {
      describe.each`
        busy     | customized
        ${true}  | ${true}
        ${true}  | ${false}
        ${false} | ${true}
      `('and the status is busy or customized', ({ busy, customized }) => {
        it('should pass the current status to the modal', async () => {
          await createAndShowWrapper({
            status: { ...userMenuMockStatus, can_update: true, busy, customized },
          });

          wrapper.findComponentByTestId('status-item').vm.$emit('action');
          await nextTick();

          expect(findSetStatusModal().exists()).toBe(true);
          expect(findSetStatusModal().props()).toMatchObject({
            defaultEmoji: 'speech_balloon',
            currentEmoji: userMenuMockStatus.emoji,
            currentMessage: userMenuMockStatus.message,
            currentAvailability: userMenuMockStatus.availability,
            currentClearStatusAfter: userMenuMockStatus.clear_after,
          });
        });

        it('casts falsey values to empty strings', async () => {
          await createAndShowWrapper({
            status: { can_update: true, busy, customized },
          });

          wrapper.findComponentByTestId('status-item').vm.$emit('action');
          await nextTick();

          expect(findSetStatusModal().exists()).toBe(true);
          expect(findSetStatusModal().props()).toMatchObject({
            defaultEmoji: 'speech_balloon',
            currentEmoji: '',
            currentMessage: '',
            currentAvailability: '',
            currentClearStatusAfter: '',
          });
        });
      });

      describe('and the status is neither busy nor customized', () => {
        it('should pass an empty status to the modal', async () => {
          await createAndShowWrapper({
            status: { ...userMenuMockStatus, can_update: true, busy: false, customized: false },
          });

          wrapper.findComponentByTestId('status-item').vm.$emit('action');
          await nextTick();

          expect(findSetStatusModal().exists()).toBe(true);
          expect(findSetStatusModal().props()).toMatchObject({
            defaultEmoji: 'speech_balloon',
            currentEmoji: '',
            currentMessage: '',
          });
        });
      });
    });
  });

  describe('Buy compute minutes item', () => {
    /** @type {import('@vue/test-utils').Wrapper} */
    let item;

    const setItem = async ({
      show_buy_pipeline_minutes,
      show_with_subtext,
      show_notification_dot,
    } = {}) => {
      await createAndShowWrapper({
        pipeline_minutes: {
          ...userMenuMockPipelineMinutes,
          show_buy_pipeline_minutes,
          show_with_subtext,
          show_notification_dot,
        },
      });
      item = wrapper.findByTestId('buy-pipeline-minutes-item');
    };

    describe('When does NOT meet the condition to buy compute minutes', () => {
      beforeEach(async () => {
        await setItem();
      });

      it('does NOT render the buy compute minutes item', () => {
        expect(item.exists()).toBe(false);
      });

      it('does not track the Sentry event', async () => {
        await showDropdown();
        expect(trackingSpy).not.toHaveBeenCalled();
      });
    });

    describe('When does meet the condition to buy compute minutes', () => {
      it('does render the menu item', async () => {
        await setItem({ show_buy_pipeline_minutes: true });
        expect(item.exists()).toBe(true);
      });

      describe('Snowplow tracking attributes to track item click', () => {
        beforeEach(async () => {
          await setItem({ show_buy_pipeline_minutes: true });
        });

        it('has attributes to track item click in scope of new nav', () => {
          expect(item.find('a').attributes()).toMatchObject({
            'data-track-property': 'nav_user_menu',
            'data-track-action': 'click_link',
            'data-track-label': 'buy_pipeline_minutes',
          });
        });

        it('tracks the click on the item', async () => {
          await showDropdown();
          item.trigger('click');
          expect(trackingSpy).toHaveBeenCalledWith(
            undefined,
            userMenuMockPipelineMinutes.tracking_attrs['track-action'],
            {
              label: userMenuMockPipelineMinutes.tracking_attrs['track-label'],
              property: userMenuMockPipelineMinutes.tracking_attrs['track-property'],
            },
          );
        });
      });

      describe('Callout & notification dot', () => {
        /** @type {MockAdapter} */
        let mockAxios;
        const dismissEndpoint = userMenuMockPipelineMinutes.callout_attrs.dismiss_endpoint;
        const featureName = userMenuMockPipelineMinutes.callout_attrs.feature_id;
        const href = userMenuMockPipelineMinutes.buy_pipeline_minutes_path;

        beforeEach(() => {
          mockAxios = new MockAdapter(axios);
        });

        afterEach(() => {
          mockAxios.restore();
        });

        describe('When `show_notification_dot` is `false`', () => {
          beforeEach(async () => {
            await setItem({ show_buy_pipeline_minutes: true, show_notification_dot: false });
          });

          it('does not render notification dot', () => {
            expect(wrapper.findByTestId('buy-pipeline-minutes-notification-dot').exists()).toBe(
              false,
            );
          });

          describe('clicking menu item', () => {
            beforeEach(async () => {
              await showDropdown();
              item.trigger('click');
            });

            it('does not call the callout dismiss endpoint', () => {
              expect(mockAxios.history.post).toHaveLength(0);
            });

            it('does not manually proceed to the URL', () => {
              expect(visitUrl).not.toHaveBeenCalled();
            });
          });
        });

        describe('When `show_notification_dot` is `true`', () => {
          beforeEach(async () => {
            await setItem({ show_buy_pipeline_minutes: true, show_notification_dot: true });
            await showDropdown();
          });

          it('renders notification dot', () => {
            expect(wrapper.findByTestId('buy-pipeline-minutes-notification-dot').exists()).toBe(
              true,
            );
          });

          describe('clicking menu item', () => {
            describe('with successful callout dismissal', () => {
              beforeEach(async () => {
                mockAxios.onPost(dismissEndpoint).replyOnce(HTTP_STATUS_OK);
                item.trigger('click');
                await waitForPromises();
              });

              it('dismisses the callout', () => {
                expect(mockAxios.history.post[0].data).toBe(
                  JSON.stringify({ feature_name: featureName }),
                );
              });

              it('proceeds to the original URL', () => {
                expect(visitUrl).not.toHaveBeenCalledWith('abc');
              });
            });

            describe('with failed callout dismissal', () => {
              beforeEach(async () => {
                mockAxios.onPost(dismissEndpoint).replyOnce(HTTP_STATUS_INTERNAL_SERVER_ERROR);
                item.trigger('click');
                await waitForPromises();
              });

              it('reports the error to the Sentry', () => {
                expect(Sentry.captureException).toHaveBeenCalled();
              });

              it('reports the error to the console', () => {
                expect(logError).toHaveBeenCalled();
              });

              it('proceeds to the original URL', () => {
                expect(visitUrl).toHaveBeenCalledWith(href);
              });
            });
          });
        });
      });

      describe('Warning message', () => {
        describe('when `show_with_subtext` is `false`', () => {
          beforeEach(async () => {
            await setItem({ show_buy_pipeline_minutes: true });
          });

          it('does not display the warning message', () => {
            expect(item.text()).not.toContain('One of your groups is running out');
          });
        });

        describe('when `show_with_subtext` is true', () => {
          beforeEach(async () => {
            await setItem({ show_buy_pipeline_minutes: true, show_with_subtext: true });
          });

          it('displays the text and warning message', () => {
            expect(item.text()).toContain('One of your groups is running out');
          });
        });
      });
    });
  });

  describe('Edit profile item', () => {
    let item;

    beforeEach(async () => {
      await createAndShowWrapper();
      item = wrapper.findByTestId('edit-profile-item');
    });

    it('should render a link to the profile page', () => {
      expect(item.text()).toBe('Edit profile');
      expect(item.find('a').attributes('href')).toBe('/-/user_settings/profile');
    });

    it('has Snowplow tracking attributes', () => {
      expect(item.find('a').attributes()).toMatchObject({
        'data-track-property': 'nav_user_menu',
        'data-track-action': 'click_link',
        'data-track-label': 'user_edit_profile',
      });
    });
  });

  describe('mobile user counts', () => {
    it('should render with mobile-only CSS', async () => {
      await createAndShowWrapper();
      expect(wrapper.findByTestId('user-counts-item').classes()).toContain('md:gl-hidden');
    });
  });

  describe('Preferences item', () => {
    let item;

    beforeEach(async () => {
      await createAndShowWrapper();
      item = wrapper.findByTestId('preferences-item');
    });

    it('should render a link to the profile page', () => {
      expect(item.text()).toBe('Preferences');
      expect(item.find('a').attributes('href')).toBe('/-/profile/preferences');
    });

    it('has Snowplow tracking attributes', () => {
      expect(item.find('a').attributes()).toMatchObject({
        'data-track-property': 'nav_user_menu',
        'data-track-action': 'click_link',
        'data-track-label': 'user_preferences',
      });
    });
  });

  describe('GitLab Next item', () => {
    const findGitlabNextItem = () => wrapper.findByTestId('gitlab-next-item');
    const findGitlabNextToggle = () => wrapper.findComponentByTestId('gitlab-next-toggle');
    const findGitlabNextLabel = () => findGitlabNextItem().find('.gl-grow');

    let setGitlabNextSpy;

    beforeEach(() => {
      setGitlabNextSpy = jest.spyOn(gitlabNext, 'setGitlabNext').mockImplementation(() => {});
    });

    describe('on gitlab.com but not on canary', () => {
      beforeEach(async () => {
        await createAndShowWrapper({ gitlab_com_and_canary: false }, {}, { isSaas: true });
      });

      it('renders a GitLab Next toggle in the off position', () => {
        expect(findGitlabNextLabel().text()).toBe('GitLab Next');
        expect(findGitlabNextToggle().props('value')).toBe(false);
      });

      it('has Snowplow tracking attributes', () => {
        expect(findGitlabNextToggle().attributes()).toMatchObject({
          'data-track-property': 'nav_user_menu',
          'data-track-action': 'toggle',
          'data-track-label': 'switch_to_canary',
        });
      });

      describe('when toggled on', () => {
        beforeEach(() => {
          findGitlabNextToggle().vm.$emit('change', true);
        });

        it('enables GitLab Next and reloads', () => {
          expect(setGitlabNextSpy).toHaveBeenCalledWith(true);
          expect(refreshCurrentPage).toHaveBeenCalled();
        });
      });
    });

    describe('on gitlab.com and on canary', () => {
      beforeEach(async () => {
        await createAndShowWrapper({ gitlab_com_and_canary: true }, {}, { isSaas: true });
      });

      it('renders a GitLab Next toggle in the on position', () => {
        expect(findGitlabNextLabel().text()).toBe('GitLab Next');
        expect(findGitlabNextToggle().props('value')).toBe(true);
      });

      it('has Snowplow tracking attributes', () => {
        expect(findGitlabNextToggle().attributes()).toMatchObject({
          'data-track-property': 'nav_user_menu',
          'data-track-action': 'toggle',
          'data-track-label': 'leave_canary',
        });
      });

      describe('when toggled off', () => {
        beforeEach(() => {
          findGitlabNextToggle().vm.$emit('change', false);
        });

        it('disables GitLab Next and reloads', () => {
          expect(setGitlabNextSpy).toHaveBeenCalledWith(false);
          expect(refreshCurrentPage).toHaveBeenCalled();
        });
      });
    });

    describe('anywhere else (not SaaS)', () => {
      beforeEach(async () => {
        await createAndShowWrapper({ gitlab_com_and_canary: false }, {}, { isSaas: false });
      });

      it('does not render the GitLab Next item', () => {
        expect(findGitlabNextItem().exists()).toBe(false);
      });
    });
  });

  describe('Admin item', () => {
    const findAdminLinkItem = () => wrapper.findByTestId('admin-link');

    describe.each`
      isAdmin  | adminModeFeatureEnabled | adminModeActive | isRendered
      ${false} | ${false}                | ${false}        | ${false}
      ${false} | ${false}                | ${true}         | ${false}
      ${false} | ${true}                 | ${false}        | ${false}
      ${false} | ${true}                 | ${true}         | ${false}
      ${true}  | ${true}                 | ${false}        | ${false}
      ${true}  | ${false}                | ${false}        | ${true}
      ${true}  | ${false}                | ${true}         | ${true}
      ${true}  | ${true}                 | ${true}         | ${true}
    `(
      'when isAdmin is $isAdmin, adminModeFeatureEnabled is $adminModeFeatureEnabled, and adminModeActive is $adminModeActive',
      ({ isAdmin, adminModeFeatureEnabled, adminModeActive, isRendered }) => {
        beforeEach(async () => {
          await createAndShowWrapper({
            admin_mode: {
              user_is_admin: isAdmin,
              admin_mode_feature_enabled: adminModeFeatureEnabled,
              admin_mode_active: adminModeActive,
            },
          });
        });

        it(`renders the admin link item: ${isRendered}`, () => {
          expect(findAdminLinkItem().exists()).toBe(isRendered);
        });
      },
    );
  });

  describe('Admin Mode items', () => {
    const findEnterAdminModeItem = () => wrapper.findByTestId('enter-admin-mode-item');
    const findLeaveAdminModeItem = () => wrapper.findByTestId('leave-admin-mode-item');

    describe('when user is not admin', () => {
      it('should not render', async () => {
        await createAndShowWrapper({
          admin_mode: {
            user_is_admin: false,
          },
        });
        expect(findEnterAdminModeItem().exists()).toBe(false);
        expect(findLeaveAdminModeItem().exists()).toBe(false);
      });
    });

    describe('when user is admin but admin mode feature is not enabled', () => {
      it('should not render', async () => {
        await createAndShowWrapper({
          admin_mode: {
            user_is_admin: true,
            admin_mode_feature_enabled: false,
          },
        });
        expect(findEnterAdminModeItem().exists()).toBe(false);
        expect(findLeaveAdminModeItem().exists()).toBe(false);
      });
    });

    describe('when user is admin, admin mode feature is enabled but inactive', () => {
      it('should render only "enter admin mode" item', async () => {
        await createAndShowWrapper({
          admin_mode: {
            user_is_admin: true,
            admin_mode_feature_enabled: true,
            admin_mode_active: false,
          },
        });
        expect(findEnterAdminModeItem().exists()).toBe(true);
        expect(findEnterAdminModeItem().find('a').attributes('href')).toBe('/admin/session/new');
        expect(findLeaveAdminModeItem().exists()).toBe(false);
      });
    });

    describe('when user is admin, admin mode feature is enabled and active', () => {
      it('should render only "leave admin mode" item', async () => {
        await createAndShowWrapper({
          admin_mode: {
            user_is_admin: true,
            admin_mode_feature_enabled: true,
            admin_mode_active: true,
          },
        });
        expect(findEnterAdminModeItem().exists()).toBe(false);
        expect(findLeaveAdminModeItem().exists()).toBe(true);
        expect(findLeaveAdminModeItem().find('a').attributes('href')).toBe(
          '/admin/session/destroy',
        );
      });
    });
  });

  describe('Sign out group', () => {
    const findSignOutGroup = () => wrapper.findComponentByTestId('sign-out-group');

    beforeEach(async () => {
      await createAndShowWrapper();
    });

    it('should render sign out group', () => {
      expect(findSignOutGroup().exists()).toBe(true);
    });

    it('should render the menu item with a link to sign out and correct data attribute', () => {
      expect(findSignOutGroup().find('a').attributes('href')).toBe('/users/sign_out');
      expect(findSignOutGroup().find('a').attributes('data-method')).toBe('post');
    });

    it('should track Snowplow event on sign out', () => {
      findSignOutGroup().vm.$emit('action');

      expect(trackingSpy).toHaveBeenCalledWith(undefined, 'click_link', {
        label: 'user_sign_out',
        property: 'nav_user_menu',
      });
    });
  });

  describe("What's new for you", () => {
    const findWhatsNewForYouMenuItem = () => wrapper.findComponent(WhatsNewForYouMenuItem);

    const whatsNewSidebarData = {
      display_whats_new: true,
      whats_new_most_recent_release_items_count: 3,
      whats_new_version_digest: 'abc',
      whats_new_read_articles: [],
    };

    it('renders WhatsNewForYouMenuItem with profile_menu placement', async () => {
      await createAndShowWrapper(whatsNewSidebarData);
      const item = findWhatsNewForYouMenuItem();
      expect(item.exists()).toBe(true);
      expect(item.props('placement')).toBe('profile_menu');
      expect(item.props('trackingProperty')).toBe('nav_user_menu');
      expect(item.props('icon')).toBe('compass');
    });
  });
});

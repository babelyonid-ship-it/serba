import { GlBreadcrumb } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import SuperTopbar from '~/super_sidebar/components/super_topbar.vue';
import SuperSidebarToggle from '~/super_sidebar/components/super_sidebar_toggle.vue';
import BrandLogo from 'jh_else_ce/super_sidebar/components/brand_logo.vue';
import CreateMenu from '~/super_sidebar/components/create_menu.vue';
import OrganizationSwitcher from '~/super_sidebar/components/organization_switcher.vue';
import SearchModal from '~/super_sidebar/components/global_search/components/global_search.vue';
import UserCounts from '~/super_sidebar/components/user_counts.vue';
import UserMenu from '~/super_sidebar/components/user_menu.vue';
import PromoMenu from '~/super_sidebar/components/promo_menu.vue';
import waitForPromises from 'helpers/wait_for_promises';
import { stubComponent } from 'helpers/stub_component';
import { defaultOrganization as mockCurrentOrganization } from 'jest/organizations/mock_data';
import { EVENT_OPEN_GLOBAL_SEARCH } from '~/vue_shared/global_search/constants';
import { staticBreadcrumbs } from '~/lib/utils/breadcrumbs_state';
import SessionsDrawerLauncher from 'ee_component/sessions_drawer/components/sessions_drawer_launcher.vue';
import { sidebarData as mockSidebarData } from '../mock_data';

describe('SuperTopbar', () => {
  let wrapper;

  const OrganizationSwitcherStub = stubComponent(OrganizationSwitcher);
  const SessionsDrawerLauncherStub = stubComponent(SessionsDrawerLauncher);
  const SearchModalStub = stubComponent(SearchModal, {
    inject: { showAdminAreaLink: { default: false } },
    template: '<div :data-show-admin-area-link="String(showAdminAreaLink)"></div>',
  });

  const findSkipToLink = () => wrapper.findByTestId('super-topbar-skip-to');
  const findAdminLink = () => wrapper.findByTestId('topbar-admin-link');
  const findSigninButton = () => wrapper.findByTestId('topbar-signin-button');
  const findSignupButton = () => wrapper.findByTestId('topbar-signup-button');
  const findBrandLogo = () => wrapper.findComponent(BrandLogo);
  const findSidebarToggle = () => wrapper.findComponent(SuperSidebarToggle);
  const findCreateMenu = () => wrapper.findComponent(CreateMenu);
  const findOrganizationSwitcher = () => wrapper.findComponent(OrganizationSwitcherStub);
  const findSearchButton = () => wrapper.findComponentByTestId('super-topbar-search-button');
  const findSmallSearchButton = () => wrapper.findByTestId('super-topbar-search-button-xs');
  const findSearchModal = () => wrapper.findComponent(SearchModal);
  const findUserCounts = () => wrapper.findComponent(UserCounts);
  const findUserMenu = () => wrapper.findComponent(UserMenu);
  const findPromoMenu = () => wrapper.findComponent(PromoMenu);
  const findBreadcrumbComponent = () => wrapper.findComponent(GlBreadcrumb);
  const findBreadcrumbSlot = () => wrapper.find('#js-super-topbar-breadcrumbs-slot');
  const findAnalyticsDashboardsButton = () =>
    wrapper.findByTestId('topbar-analytics-dashboards-button');
  const findSessionsDrawerLauncher = () => wrapper.findComponent(SessionsDrawerLauncherStub);

  const createComponent = (props = {}, provideOverrides = {}) => {
    wrapper = shallowMountExtended(SuperTopbar, {
      propsData: {
        sidebarData: mockSidebarData,
        ...props,
      },
      provide: {
        isSaas: false,
        ...provideOverrides,
      },
      stubs: {
        OrganizationSwitcher: OrganizationSwitcherStub,
        SessionsDrawerLauncher: SessionsDrawerLauncherStub,
        SearchModal: SearchModalStub,
      },
    });
  };

  describe('template', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders the header element with correct `super-topbar` class', () => {
      expect(wrapper.find('header').classes()).toContain('super-topbar');
    });

    describe('when logged in', () => {
      it('renders skip to main content link', () => {
        expect(findSkipToLink().attributes('href')).toBe('#content-body');
      });
    });

    describe('Mobile sidebar toggle', () => {
      it('is not shown on large screens', () => {
        expect(findSidebarToggle().classes()).toContain('xl:gl-hidden');
      });

      describe('when the sidebar has no menu items', () => {
        beforeEach(() => {
          createComponent({
            sidebarData: { ...mockSidebarData, current_menu_items: [] },
          });
        });

        it('is not shown', () => {
          expect(findSidebarToggle().exists()).toBe(false);
        });
      });
    });

    describe('Organization switcher', () => {
      describe.each`
        orgSwitcher | isLoggedIn | currentOrganization        | hasMultipleOrganizations | expected
        ${false}    | ${false}   | ${undefined}               | ${false}                 | ${false}
        ${false}    | ${true}    | ${mockCurrentOrganization} | ${true}                  | ${false}
        ${true}     | ${false}   | ${undefined}               | ${false}                 | ${false}
        ${true}     | ${false}   | ${mockCurrentOrganization} | ${true}                  | ${false}
        ${true}     | ${true}    | ${undefined}               | ${false}                 | ${false}
        ${true}     | ${true}    | ${undefined}               | ${true}                  | ${false}
        ${true}     | ${true}    | ${mockCurrentOrganization} | ${false}                 | ${false}
        ${true}     | ${true}    | ${mockCurrentOrganization} | ${true}                  | ${true}
      `(
        'when orgSwitcher is $orgSwitcher, logged in state is $isLoggedIn, current organization $currentOrganization, and has_multiple_organizations is $hasMultipleOrganizations',
        ({ orgSwitcher, isLoggedIn, currentOrganization, hasMultipleOrganizations, expected }) => {
          beforeEach(async () => {
            window.gon.current_organization = currentOrganization;
            createComponent(
              {
                sidebarData: {
                  ...mockSidebarData,
                  is_logged_in: isLoggedIn,
                  has_multiple_organizations: hasMultipleOrganizations,
                },
              },
              { glFeatures: { orgSwitcher } },
            );
            await waitForPromises();
          });

          it(`expects organization switcher existence to be ${expected}`, () => {
            expect(findOrganizationSwitcher().exists()).toBe(expected);
          });
        },
      );
    });

    describe('Breadcrumbs', () => {
      const mockBreadcrumbItems = [{ text: 'Project', href: '/project' }];

      beforeEach(() => {
        staticBreadcrumbs.items = mockBreadcrumbItems;
      });

      afterEach(() => {
        staticBreadcrumbs.items = [];
        staticBreadcrumbs.hasInjectedBreadcrumbs = false;
      });

      describe('when pageBreadcrumbsInTopBar feature flag is disabled', () => {
        beforeEach(() => {
          createComponent();
        });

        it('does not render breadcrumbs', () => {
          expect(findBreadcrumbComponent().exists()).toBe(false);
          expect(findBreadcrumbSlot().exists()).toBe(false);
        });
      });

      describe('when pageBreadcrumbsInTopBar feature flag is enabled', () => {
        beforeEach(() => {
          createComponent({}, { glFeatures: { pageBreadcrumbsInTopBar: true } });
        });

        it('renders breadcrumbs', () => {
          expect(findBreadcrumbComponent().exists()).toBe(true);
          expect(findBreadcrumbComponent().props('items')).toEqual(mockBreadcrumbItems);
          expect(findBreadcrumbSlot().exists()).toBe(true);
        });
      });

      describe('when hasInjectedBreadcrumbs is true', () => {
        beforeEach(() => {
          createComponent({}, { glFeatures: { pageBreadcrumbsInTopBar: true } });
          staticBreadcrumbs.hasInjectedBreadcrumbs = true;
        });

        it('hides static GlBreadcrumb', () => {
          expect(wrapper.find('nav.gl-breadcrumbs').exists()).toBe(false);
        });
      });
    });

    describe('Search', () => {
      beforeEach(async () => {
        createComponent();
        await waitForPromises();
      });

      it('should render search button', () => {
        expect(findSearchButton().exists()).toBe(true);
      });

      it('should hide the full search button below sm breakpoint', () => {
        expect(findSearchButton().classes()).toContain('!gl-hidden');
        expect(findSearchButton().classes()).toContain('sm:!gl-flex');
      });

      it('should render a small search button for small screens', () => {
        expect(findSmallSearchButton().exists()).toBe(true);
        expect(findSmallSearchButton().classes()).toContain('sm:!gl-hidden');
        expect(findSmallSearchButton().attributes('icon')).toBe('search');
        expect(findSmallSearchButton().attributes('size')).toBe('small');
      });

      it('should render search modal', () => {
        expect(findSearchModal().exists()).toBe(true);
      });

      describe('drag and drop on search button', () => {
        describe('when text is dropped on search button', () => {
          let dispatchEventSpy;
          let droppedText;
          beforeEach(() => {
            dispatchEventSpy = jest.spyOn(document, 'dispatchEvent');
            droppedText = 'search this text';
            const dropEvent = {
              preventDefault: jest.fn(),
              dataTransfer: {
                getData: jest.fn().mockReturnValue(droppedText),
              },
            };
            findSearchButton().vm.$emit('drop', dropEvent);
          });

          it('dispatches EVENT_OPEN_GLOBAL_SEARCH with dropped text', () => {
            expect(dispatchEventSpy).toHaveBeenCalledWith(
              expect.objectContaining({
                type: EVENT_OPEN_GLOBAL_SEARCH,
                detail: { searchText: droppedText },
              }),
            );

            dispatchEventSpy.mockRestore();
          });
        });

        describe('when dropped text is empty', () => {
          let dispatchEventSpy;
          beforeEach(() => {
            dispatchEventSpy = jest.spyOn(document, 'dispatchEvent');
            const dropEvent = {
              preventDefault: jest.fn(),
              dataTransfer: {
                getData: jest.fn().mockReturnValue(''),
              },
            };
            findSearchButton().vm.$emit('drop', dropEvent);
          });

          it('does not dispatch event', () => {
            expect(dispatchEventSpy).not.toHaveBeenCalledWith(
              expect.objectContaining({
                type: EVENT_OPEN_GLOBAL_SEARCH,
              }),
            );

            dispatchEventSpy.mockRestore();
          });
        });
      });
    });

    describe('"Create new…" menu', () => {
      describe('when there are no menu items for it', () => {
        // This scenario usually happens for an "External" user.
        it('does not render it', () => {
          createComponent({
            sidebarData: { ...mockSidebarData, is_logged_in: true, create_new_menu_groups: [] },
          });
          expect(findCreateMenu().exists()).toBe(false);
        });
      });

      describe('when there are menu items for it', () => {
        it('passes the "Create new…" menu groups to the create-menu component', () => {
          expect(findCreateMenu().props('groups')).toBe(mockSidebarData.create_new_menu_groups);
        });
      });
    });

    it('renders BrandLogo component with correct props', () => {
      expect(findBrandLogo().props('logoUrl')).toBe(mockSidebarData.logo_url);
    });

    describe('when user is logged in', () => {
      it('renders UserMenu', () => {
        expect(findUserMenu().props('data')).toEqual(mockSidebarData);
      });

      it('renders UserCounts component', () => {
        expect(findUserCounts().props('sidebarData')).toEqual(mockSidebarData);
      });
    });

    describe('when user is not logged in', () => {
      beforeEach(() => {
        createComponent({ sidebarData: { ...mockSidebarData, is_logged_in: false } });
      });

      it('does not render UserMenu', () => {
        expect(findUserMenu().exists()).toBe(false);
      });

      it('does not render UserCounts', () => {
        expect(findUserCounts().exists()).toBe(false);
      });
    });

    describe('Admin link', () => {
      describe('when user is admin and admin mode feature is not enabled', () => {
        it('renders', () => {
          createComponent({
            sidebarData: {
              ...mockSidebarData,
              admin_mode: { user_is_admin: true, admin_mode_feature_enabled: false },
            },
          });
          expect(findAdminLink().attributes('href')).toBe('/admin');
        });

        it('provides showAdminAreaLink as true to the search modal', () => {
          createComponent({
            sidebarData: {
              ...mockSidebarData,
              admin_mode: { user_is_admin: true, admin_mode_feature_enabled: false },
            },
          });

          expect(findSearchModal().attributes('data-show-admin-area-link')).toBe('true');
        });
      });

      describe('when user is admin and admin mode is active', () => {
        it('renders', () => {
          createComponent({
            sidebarData: {
              ...mockSidebarData,
              admin_mode: {
                user_is_admin: true,
                admin_mode_feature_enabled: true,
                admin_mode_active: true,
              },
            },
          });
          expect(findAdminLink().attributes('href')).toBe('/admin');
        });
      });

      describe('when user is admin but admin mode feature is enabled and not active', () => {
        it('does not render', () => {
          createComponent({
            sidebarData: {
              ...mockSidebarData,
              admin_mode: {
                user_is_admin: true,
                admin_mode_feature_enabled: true,
                admin_mode_active: false,
              },
            },
          });
          expect(findAdminLink().exists()).toBe(false);
        });
      });

      describe('when user is not admin', () => {
        it('does not render', () => {
          createComponent();
          expect(findAdminLink().exists()).toBe(false);
        });

        it('provides showAdminAreaLink as false to the search modal', () => {
          createComponent();

          expect(findSearchModal().attributes('data-show-admin-area-link')).toBe('false');
        });
      });
    });

    describe('Promo menu', () => {
      describe('when user is logged out', () => {
        it('renders', () => {
          createComponent({
            sidebarData: {
              ...mockSidebarData,
              is_logged_in: false,
            },
          });

          expect(findPromoMenu().exists()).toBe(true);

          createComponent({
            sidebarData: {
              ...mockSidebarData,
              is_logged_in: 'false',
            },
          });

          expect(findPromoMenu().exists()).toBe(true);
        });
      });

      describe('when user is logged in', () => {
        it('does not render', () => {
          createComponent();

          expect(findPromoMenu().exists()).toBe(false);
        });
      });
    });

    describe('Signin button', () => {
      describe('when user is logged out', () => {
        it('renders', () => {
          createComponent({
            sidebarData: {
              ...mockSidebarData,
              is_logged_in: false,
            },
          });
          expect(findSigninButton().attributes('href')).toBe(
            '/users/sign_in?redirect_to_referer=yes',
          );

          createComponent({
            sidebarData: {
              ...mockSidebarData,
              is_logged_in: 'false',
            },
          });
          expect(findSigninButton().attributes('href')).toBe(
            '/users/sign_in?redirect_to_referer=yes',
          );
        });
      });

      describe('when user is logged in', () => {
        it('does not render', () => {
          createComponent();
          expect(findSigninButton().exists()).toBe(false);
        });
      });
    });

    describe('Signup button', () => {
      describe('when user is logged out', () => {
        describe('when signup is not allowed', () => {
          beforeEach(() => {
            createComponent({
              sidebarData: {
                ...mockSidebarData,
                is_logged_in: false,
                allow_signup: false,
              },
            });
          });

          it('does not render', () => {
            expect(findSignupButton().exists()).toBe(false);

            createComponent({
              sidebarData: {
                ...mockSidebarData,
                is_logged_in: 'false',
                allow_signup: 'false',
              },
            });
            expect(findSignupButton().exists()).toBe(false);
          });
        });

        describe('when not in SaaS mode', () => {
          beforeEach(() => {
            createComponent({
              sidebarData: {
                ...mockSidebarData,
                is_logged_in: false,
              },
            });
          });

          it('renders register', () => {
            expect(findSignupButton().text()).toBe('Register');

            createComponent({
              sidebarData: {
                ...mockSidebarData,
                is_logged_in: 'false',
              },
            });
            expect(findSignupButton().text()).toBe('Register');
            expect(findSignupButton().attributes('href')).toBe('/users/sign_up');
          });
        });

        describe('when in Saas Mode', () => {
          beforeEach(() => {
            createComponent(
              {
                sidebarData: {
                  ...mockSidebarData,
                  is_logged_in: false,
                },
              },
              { isSaas: true },
            );
          });

          it('renders free trial', () => {
            expect(findSignupButton().text()).toBe('Get free trial');
            expect(findSignupButton().attributes('href')).toBe(
              mockSidebarData.trial_registration_path,
            );

            createComponent(
              {
                sidebarData: {
                  ...mockSidebarData,
                  is_logged_in: 'false',
                },
              },
              { isSaas: true },
            );
            expect(findSignupButton().text()).toBe('Get free trial');
            expect(findSignupButton().attributes('href')).toBe(
              mockSidebarData.trial_registration_path,
            );
          });
        });

        describe('when trial_registration_path is not available in SaaS mode', () => {
          beforeEach(() => {
            const { trial_registration_path, ...sidebarDataWithoutTrial } = mockSidebarData;
            createComponent(
              {
                sidebarData: {
                  ...sidebarDataWithoutTrial,
                  is_logged_in: false,
                },
              },
              { isSaas: true },
            );
          });

          it('falls back to registration path', () => {
            expect(findSignupButton().text()).toBe('Get free trial');
            expect(findSignupButton().attributes('href')).toBe('/users/sign_up');
          });
        });
      });

      describe('when user is logged in', () => {
        it('does not render', () => {
          createComponent();
          expect(findSignupButton().exists()).toBe(false);
        });
      });
    });

    describe('Analytics dashboards button', () => {
      describe('when sidebar data supplies the path', () => {
        it('renders with correct href', () => {
          createComponent({
            sidebarData: {
              ...mockSidebarData,
              analytics_dashboards_path: '/explore/analytics_dashboards',
            },
          });

          expect(findAnalyticsDashboardsButton().exists()).toBe(true);
          expect(findAnalyticsDashboardsButton().attributes('href')).toBe(
            '/explore/analytics_dashboards',
          );
          expect(findAnalyticsDashboardsButton().attributes('icon')).toBe('chart');
          expect(findAnalyticsDashboardsButton().attributes('size')).toBe('small');
          expect(findAnalyticsDashboardsButton().attributes('aria-label')).toBe(
            'View GitLab Intelligence',
          );
        });
      });

      describe('when sidebar data omits the path', () => {
        it('does not render', () => {
          createComponent({
            sidebarData: {
              ...mockSidebarData,
            },
          });

          expect(findAnalyticsDashboardsButton().exists()).toBe(false);
        });
      });

      describe('when user is not logged in', () => {
        it('does not render', () => {
          createComponent({
            sidebarData: {
              ...mockSidebarData,
              is_logged_in: false,
              analytics_dashboards_path: '/explore/analytics_dashboards',
            },
          });

          expect(findAnalyticsDashboardsButton().exists()).toBe(false);
        });
      });
    });
  });

  describe('Sessions drawer launcher', () => {
    describe.each`
      case                             | isLoggedIn | sdlcSessionsDrawer | expected
      ${'logged in with the flag on'}  | ${true}    | ${true}            | ${true}
      ${'logged in with the flag off'} | ${true}    | ${false}           | ${false}
      ${'logged out with the flag on'} | ${false}   | ${true}            | ${false}
    `('when $case', ({ isLoggedIn, sdlcSessionsDrawer, expected }) => {
      beforeEach(async () => {
        createComponent(
          { sidebarData: { ...mockSidebarData, is_logged_in: isLoggedIn } },
          { glFeatures: { sdlcSessionsDrawer } },
        );
        await waitForPromises();
      });

      it(`renders the launcher: ${expected}`, () => {
        expect(findSessionsDrawerLauncher().exists()).toBe(expected);
      });
    });
  });
});

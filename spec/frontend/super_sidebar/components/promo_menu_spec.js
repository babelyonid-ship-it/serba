import { GlDisclosureDropdown, GlDisclosureDropdownItem } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import PromoMenu from '~/super_sidebar/components/promo_menu.vue';

describe('PromoMenu', () => {
  let wrapper;

  const findDropdown = () => wrapper.findComponent(GlDisclosureDropdown);
  const findMenu = () => wrapper.findByTestId('menu');
  const findSigninButton = () => wrapper.findComponentByTestId('topbar-signin-button');
  const findSignupButton = () => wrapper.findComponentByTestId('topbar-signup-button');

  const createComponent = (props = {}, provideOverrides = {}) => {
    wrapper = shallowMountExtended(PromoMenu, {
      propsData: {
        pricingUrl: '/pricing',
        ...props,
      },
      provide: {
        isSaas: false,
        ...provideOverrides,
      },
      stubs: {
        GlDisclosureDropdown,
        GlDisclosureDropdownItem,
      },
    });
  };

  describe('template', () => {
    describe('when not in SaaS mode', () => {
      beforeEach(() => {
        createComponent();
      });

      it('renders dropdown with only explore item', () => {
        expect(findDropdown().exists()).toBe(true);
        expect(findDropdown().props('items')).toEqual([{ href: '/explore', text: 'Explore' }]);
        expect(findMenu().exists()).toBe(true);
      });
    });

    describe('when in SaaS mode', () => {
      beforeEach(() => {
        createComponent({}, { isSaas: true });
      });

      it('renders all items', () => {
        expect(findMenu().exists()).toBe(true);

        expect(wrapper.vm.visibleItems).toEqual([
          { href: 'https://about.gitlab.com/why-gitlab', text: 'Why GitLab' },
          { href: '/pricing', text: 'Pricing' },
          { href: '/explore', text: 'Explore' },
        ]);

        expect(findDropdown().props('items')).toEqual([
          { href: 'https://about.gitlab.com/why-gitlab', text: 'Why GitLab' },
          { href: '/pricing', text: 'Pricing' },
          {
            extraAttrs: { dataMenuOnly: true },
            href: 'https://about.gitlab.com/sales',
            text: 'Contact Sales',
          },
          { href: '/explore', text: 'Explore' },
        ]);
      });
    });

    it('renders pricingUrl', () => {
      createComponent({ pricingUrl: '/custom-pricing-url' }, { isSaas: true });

      expect(findDropdown().props('items')).toContainEqual(
        expect.objectContaining({
          href: '/custom-pricing-url',
          text: 'Pricing',
        }),
      );
    });

    it('renders buttons in SaaS mode', () => {
      createComponent(
        {
          allowSignUp: true,
          sidebarData: {
            trial_registration_path: '/trial_registrations/new',
          },
        },
        { isSaas: true },
      );

      expect(findSigninButton().props('href')).toBe('/users/sign_in?redirect_to_referer=yes');
      expect(findSignupButton().props('href')).toBe('/trial_registrations/new');
      expect(findSignupButton().text()).toBe('Get free trial');
    });

    it('renders buttons in self-managed mode', () => {
      createComponent({
        allowSignUp: true,
      });

      expect(findSigninButton().props('href')).toBe('/users/sign_in?redirect_to_referer=yes');
      expect(findSignupButton().props('href')).toBe('/users/sign_up');
      expect(findSignupButton().text()).toBe('Register');
    });

    describe('when trial_registration_path is not available in SaaS mode', () => {
      beforeEach(() => {
        createComponent(
          {
            allowSignUp: true,
          },
          { isSaas: true },
        );
      });

      it('falls back to registration path', () => {
        expect(findSignupButton().props('href')).toBe('/users/sign_up');
        expect(findSignupButton().text()).toBe('Get free trial');
      });
    });

    describe('when signup is disabled', () => {
      beforeEach(() => {
        createComponent({
          allowSignUp: false,
        });
      });

      it('does not render register button', () => {
        expect(findSignupButton().exists()).toBe(false);
        expect(findSigninButton().exists()).toBe(true);
      });
    });
  });
});

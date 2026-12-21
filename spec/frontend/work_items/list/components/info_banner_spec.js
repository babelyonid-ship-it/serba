import { shallowMount } from '@vue/test-utils';
import { GlLink, GlButton } from '@gitlab/ui';
import InfoBanner from '~/work_items/list/components/info_banner.vue';

describe('InfoBanner', () => {
  let wrapper;

  const defaultProvide = {
    serviceDeskCalloutSvgPath: 'callout.svg',
    serviceDeskEmailAddress: 'sd@gmail.com',
    canAdminIssue: true,
    canAdminProject: true,
    serviceDeskSettingsPath: 'path/to/project/settings',
    serviceDeskHelpPath: 'path/to/documentation',
    isServiceDeskEnabled: true,
  };

  const findEnableSDButton = () => wrapper.findComponent(GlButton);

  const mountComponent = (provide) => {
    return shallowMount(InfoBanner, {
      provide: {
        ...defaultProvide,
        ...provide,
      },
      stubs: {
        GlLink,
        GlButton,
      },
    });
  };

  beforeEach(() => {
    wrapper = mountComponent();
  });

  describe('Service Desk email address', () => {
    it('renders for a user who can admin issues, with service desk enabled', () => {
      expect(wrapper.text()).toContain('Your users can send emails to this address:');
      expect(wrapper.text()).toContain(wrapper.vm.serviceDeskEmailAddress);
    });

    describe('when user can not admin issues', () => {
      beforeEach(() => {
        wrapper = mountComponent({ canAdminIssue: false });
      });

      it('does not render', () => {
        expect(wrapper.text()).not.toContain('Your users can send emails to this address:');
        expect(wrapper.text()).not.toContain(wrapper.vm.serviceDeskEmailAddress);
      });
    });

    describe('when service desk is not setup', () => {
      beforeEach(() => {
        wrapper = mountComponent({ isServiceDeskEnabled: false });
      });

      it('does not render', () => {
        expect(wrapper.text()).not.toContain('Your users can send emails to this address:');
        expect(wrapper.text()).not.toContain(wrapper.vm.serviceDeskEmailAddress);
      });
    });
  });

  describe('Link to Service Desk settings', () => {
    describe('when user can edit settings and service desk is not enabled', () => {
      beforeEach(() => {
        wrapper = mountComponent({ isServiceDeskEnabled: false });
      });

      it('renders', () => {
        expect(wrapper.text()).toContain('Enable Service Desk');
        expect(findEnableSDButton().exists()).toBe(true);
      });
    });

    describe('when service desk is enabled', () => {
      beforeEach(() => {
        wrapper = mountComponent();
      });

      it('does not render', () => {
        expect(wrapper.text()).not.toContain('Enable Service Desk');
        expect(findEnableSDButton().exists()).toBe(false);
      });
    });

    describe('when user cannot edit settings', () => {
      beforeEach(() => {
        wrapper = mountComponent({ canAdminProject: false });
      });

      it('does not render', () => {
        expect(wrapper.text()).not.toContain('Enable Service Desk');
        expect(findEnableSDButton().exists()).toBe(false);
      });
    });
  });
});

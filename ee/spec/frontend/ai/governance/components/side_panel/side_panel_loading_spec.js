import { GlAlert, GlLoadingIcon } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import GovernanceDrawer from 'ee/ai/governance/components/side_panel/governance_drawer.vue';
import SidePanelLoading from 'ee/ai/governance/components/side_panel/side_panel_loading.vue';

describe('SidePanelLoading', () => {
  let wrapper;

  const createComponent = ({ aiGovernanceGaLayout = true, error = null } = {}) => {
    wrapper = shallowMountExtended(SidePanelLoading, {
      provide: { aiGovernanceGaLayout },
      propsData: { error },
    });
  };

  const findDrawer = () => wrapper.findComponent(GovernanceDrawer);
  const pressKey = (key) => document.dispatchEvent(new KeyboardEvent('keydown', { key }));

  afterEach(() => {
    document.body.classList.remove('modal-open');
  });

  describe('in the GA layout', () => {
    beforeEach(() => {
      createComponent();
    });

    it('opens the drawer with a loading icon', () => {
      expect(findDrawer().props('title')).toBe('Loading');
      expect(findDrawer().findComponent(GlLoadingIcon).exists()).toBe(true);
      expect(findDrawer().findComponent(GlAlert).exists()).toBe(false);
    });

    it('closes from the drawer', () => {
      findDrawer().vm.$emit('close');

      expect(wrapper.emitted('close')).toHaveLength(1);
    });

    it('closes on Escape', () => {
      pressKey('Escape');

      expect(wrapper.emitted('close')).toHaveLength(1);
    });

    it('leaves Escape to an open modal', () => {
      document.body.classList.add('modal-open');
      pressKey('Escape');

      expect(wrapper.emitted('close')).toBeUndefined();
    });

    it('stops listening once unmounted', () => {
      wrapper.destroy();
      pressKey('Escape');

      expect(wrapper.emitted('close')).toBeUndefined();
    });
  });

  describe('when the panel failed to load', () => {
    beforeEach(() => {
      createComponent({ error: new Error('Loading chunk failed') });
    });

    it('says so instead of loading forever', () => {
      expect(findDrawer().props('title')).toBe('Error');
      expect(findDrawer().findComponent(GlAlert).text()).toBe(
        'An error occurred while loading a section of this page.',
      );
      expect(findDrawer().findComponent(GlLoadingIcon).exists()).toBe(false);
    });
  });

  describe('in the older layout', () => {
    beforeEach(() => {
      createComponent({ aiGovernanceGaLayout: false });
    });

    it('renders nothing', () => {
      expect(findDrawer().exists()).toBe(false);
    });
  });
});

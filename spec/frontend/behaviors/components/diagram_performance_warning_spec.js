import { GlAlert } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import DiagramPerformanceWarning from '~/behaviors/components/diagram_performance_warning.vue';

describe('DiagramPerformanceWarning component', () => {
  let wrapper;

  const findAlert = () => wrapper.findComponent(GlAlert);

  beforeEach(() => {
    wrapper = shallowMount(DiagramPerformanceWarning);
  });

  it('renders warning alert with button', () => {
    expect(findAlert().props()).toMatchObject({
      primaryButtonText: 'Display',
      variant: 'warning',
    });
  });

  it('renders warning message', () => {
    expect(findAlert().text()).toBe(
      'Warning: Displaying this diagram might cause performance issues on this page.',
    );
  });

  describe('when closing alert', () => {
    beforeEach(() => {
      findAlert().vm.$emit('dismiss');
    });

    it('emits close-alert', () => {
      expect(wrapper.emitted('close-alert')).toEqual([[]]);
    });
  });

  describe('when accepting alert', () => {
    beforeEach(() => {
      findAlert().vm.$emit('primary-action');
    });

    it('emits show-image', () => {
      expect(wrapper.emitted('show-image')).toEqual([[]]);
    });
  });
});

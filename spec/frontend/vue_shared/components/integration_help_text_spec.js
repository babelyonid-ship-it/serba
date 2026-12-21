import { GlIcon, GlLink, GlSprintf } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';

import IntegrationHelpText from '~/vue_shared/components/integrations_help_text.vue';

describe('IntegrationHelpText component', () => {
  let wrapper;
  const defaultProps = {
    message: 'Click %{linkStart}Bar%{linkEnd}!',
    messageUrl: 'http://bar.com',
  };

  function createComponent(props = {}) {
    return shallowMount(IntegrationHelpText, {
      propsData: {
        ...defaultProps,
        ...props,
      },
      stubs: {
        GlSprintf,
      },
    });
  }

  it('should use the gl components', () => {
    wrapper = createComponent();

    expect(wrapper.findComponent(GlSprintf).exists()).toBe(true);
    expect(wrapper.findComponent(GlIcon).exists()).toBe(true);
    expect(wrapper.findComponent(GlLink).exists()).toBe(true);
  });

  it('should render the help text', () => {
    wrapper = createComponent();

    expect(wrapper.element).toMatchSnapshot();
  });

  it('should not use the gl-link and gl-icon components', () => {
    wrapper = createComponent({ message: 'Click nowhere!' });

    expect(wrapper.findComponent(GlSprintf).exists()).toBe(true);
    expect(wrapper.findComponent(GlIcon).exists()).toBe(false);
    expect(wrapper.findComponent(GlLink).exists()).toBe(false);
  });

  describe('when start and end are not provided', () => {
    beforeEach(() => {
      wrapper = createComponent({ message: 'Click nowhere!' });
    });

    it('should not render the link', () => {
      expect(wrapper.element).toMatchSnapshot();
    });
  });
});

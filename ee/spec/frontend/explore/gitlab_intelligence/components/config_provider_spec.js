import { mount } from '@vue/test-utils';
import GitlabIntelligenceConfigProvider from 'ee/explore/gitlab_intelligence/components/config_provider.vue';

describe('GitlabIntelligenceConfigProvider', () => {
  const Page = {
    inject: ['dataSourceClickhouse'],
    template: '<span>{{ dataSourceClickhouse }}</span>',
  };

  it.each([true, false])('provides dataSourceClickhouse: %s to the pages in it', (value) => {
    const wrapper = mount(GitlabIntelligenceConfigProvider, {
      propsData: { config: { dataSourceClickhouse: value } },
      slots: { default: Page },
    });

    expect(wrapper.text()).toBe(String(value));
  });
});

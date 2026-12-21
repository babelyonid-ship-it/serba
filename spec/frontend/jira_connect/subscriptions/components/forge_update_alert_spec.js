import { GlAlert, GlLink } from '@gitlab/ui';
import { mount } from '@vue/test-utils';
import ForgeUpdateAlert from '~/jira_connect/subscriptions/components/forge_update_alert.vue';

describe('ForgeUpdateAlert', () => {
  let wrapper;

  const findAlert = () => wrapper.findComponent(GlAlert);
  const findLink = () => wrapper.findComponent(GlLink);

  beforeEach(() => {
    wrapper = mount(ForgeUpdateAlert);
  });

  it('displays a non-dismissible warning', () => {
    expect(findAlert().props()).toMatchObject({
      dismissible: false,
      title: 'Upgrade GitLab before the next update of this app',
      variant: 'warning',
    });
    expect(findAlert().text()).toContain('GitLab 19.8 or later');
  });

  it('links to the docs in a new tab', () => {
    expect(findLink().attributes()).toMatchObject({
      href: '/help/integration/jira/connect-app#migration-from-atlassian-connect-to-forge',
      target: '_blank',
    });
  });
});

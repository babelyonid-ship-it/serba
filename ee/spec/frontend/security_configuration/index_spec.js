import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { initSecurityConfiguration } from 'ee/security_configuration';
import { unmountVueApp } from '~/lib/utils/vue3compat/init_vue_app';

jest.mock('ee/security_configuration/routes', () => {
  const Wizard = { name: 'Wizard', render: (h) => h('div') };
  const Step = { render: (h) => h('div') };

  return {
    createRoutes: () => [
      { path: '/', component: Step },
      {
        path: '/first',
        component: Wizard,
        children: [
          { path: 'one', component: Step },
          { path: 'two', component: Step },
        ],
      },
      { path: '/second', component: Wizard, children: [{ path: 'one', component: Step }] },
    ],
  };
});

Vue.use(VueApollo);

describe('initSecurityConfiguration', () => {
  let app;

  const createEl = (scanCoverageBanner) => {
    const el = document.createElement('div');
    Object.assign(el.dataset, {
      groupFullPath: 'group',
      groupId: '7',
      groupName: 'Group',
      rootGroupName: 'Root',
      namespaceId: '1',
      securityInventoryPath: '/inventory',
      canReadAttributes: 'false',
      canManageAttributes: 'false',
      canReadScanProfiles: 'false',
      canApplyProfiles: 'false',
      ...(scanCoverageBanner !== undefined && { scanCoverageBanner }),
    });
    document.body.appendChild(el);
    return el;
  };

  afterEach(() => {
    unmountVueApp(app);
    app = null;
  });

  describe('when el is not provided', () => {
    it('returns null', () => {
      expect(initSecurityConfiguration(null)).toBe(null);
      expect(initSecurityConfiguration(undefined)).toBe(null);
    });
  });

  describe('when the dataset value is the string "null"', () => {
    beforeEach(() => {
      app = initSecurityConfiguration(createEl('null'));
    });

    it('provides scanCoverageBanner as null', () => {
      expect(app.$options.provide.scanCoverageBanner).toBeNull();
    });
  });

  it('provides the parsed scanCoverageBanner object', () => {
    const payload = { variant: 'warning', title: 'No projects are scanned yet' };

    app = initSecurityConfiguration(createEl(JSON.stringify(payload)));

    expect(app.$options.provide.scanCoverageBanner).toEqual(payload);
  });

  describe('when the dataset value is malformed JSON', () => {
    beforeEach(() => {
      app = initSecurityConfiguration(createEl('{not valid json'));
    });

    it('provides scanCoverageBanner as null', () => {
      expect(app.$options.provide.scanCoverageBanner).toBeNull();
    });
  });

  describe('when the dataset attribute is missing', () => {
    beforeEach(() => {
      app = initSecurityConfiguration(createEl(undefined));
    });

    it('provides scanCoverageBanner as null', () => {
      expect(app.$options.provide.scanCoverageBanner).toBeNull();
    });
  });

  it('passes duoSettingsPath to the app', () => {
    const el = createEl();
    el.dataset.duoSettingsPath = '/groups/root/-/settings/gitlab_duo';

    app = initSecurityConfiguration(el);

    expect(app.$options.provide.duoSettingsPath).toBe('/groups/root/-/settings/gitlab_duo');
  });

  it('passes creditsUsagePath to the app', () => {
    const el = createEl();
    el.dataset.creditsUsagePath = '/groups/root/-/usage_quotas#gitlab-credits';

    app = initSecurityConfiguration(el);

    expect(app.$options.provide.creditsUsagePath).toBe(
      '/groups/root/-/usage_quotas#gitlab-credits',
    );
  });

  it('passes canAdminRootGroup to the app as a Boolean', () => {
    const el = createEl();
    el.dataset.canAdminRootGroup = 'true';

    app = initSecurityConfiguration(el);

    expect(app.$options.provide.canAdminRootGroup).toBe(true);
  });

  it('passes the BLSA model selection path to the app', () => {
    const el = createEl();
    el.dataset.blsaModelSelectionPath = '/groups/root/-/settings/gitlab_duo/model_selection';

    app = initSecurityConfiguration(el);

    expect(app.$options.provide.blsaModelSelectionPath).toBe(
      '/groups/root/-/settings/gitlab_duo/model_selection',
    );
  });

  it('passes groupOwnersPath to the app', () => {
    const el = createEl();
    el.dataset.groupOwnersPath = '/groups/root/-/group_members?max_role=static-50';

    app = initSecurityConfiguration(el);

    expect(app.$options.provide.groupOwnersPath).toBe(
      '/groups/root/-/group_members?max_role=static-50',
    );
  });

  describe('root router view', () => {
    const findRootElement = () => app.$el;

    beforeEach(async () => {
      app = initSecurityConfiguration(createEl());
      await app.$router.push('/first/one');
    });

    it('keeps the wizard between steps of one route', async () => {
      const rootElement = findRootElement();

      await app.$router.push('/first/two');

      expect(findRootElement()).toBe(rootElement);
    });

    it('renders a new wizard for another top-level route', async () => {
      const rootElement = findRootElement();

      await app.$router.push('/second/one');

      expect(findRootElement()).not.toBe(rootElement);
    });
  });

  it('passes rootGroupId to the app', () => {
    const el = createEl();
    el.dataset.rootGroupId = '42';

    app = initSecurityConfiguration(el);

    expect(app.$options.provide.rootGroupId).toBe('42');
  });
});

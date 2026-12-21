import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';
import { initArtifactRegistrySettings } from 'ee/packages_and_registries/artifact_registry/settings';

jest.mock('ee/packages_and_registries/artifact_registry/settings/app.vue', () => ({
  name: 'ArtifactRegistrySettingsApp',
  inject: ['organizationGid', 'organizationId', 'clientBaseUrl'],
  props: [
    'gitlabComSubscriptions',
    'canRenewSubscription',
    'subscriptionsUrl',
    'supportUrl',
    'lapseDocsUrl',
    'renewSubscriptionUrl',
  ],
  render(h) {
    return h('div', {
      attrs: {
        id: 'settings-app',
        'data-received': JSON.stringify({
          provide: {
            organizationGid: this.organizationGid,
            organizationId: this.organizationId,
            clientBaseUrl: this.clientBaseUrl,
          },
          props: {
            gitlabComSubscriptions: this.gitlabComSubscriptions,
            canRenewSubscription: this.canRenewSubscription,
            subscriptionsUrl: this.subscriptionsUrl,
            supportUrl: this.supportUrl,
            lapseDocsUrl: this.lapseDocsUrl,
            renewSubscriptionUrl: this.renewSubscriptionUrl,
          },
        }),
      },
    });
  },
}));

describe('initArtifactRegistrySettings', () => {
  const appData = {
    organization_gid: 'gid://gitlab/Organizations::Organization/42',
    client_base_url: 'https://artifact-registry.example.com',
    gitlab_com_subscriptions: true,
    can_renew_subscription: true,
    support_url: 'https://support.gitlab.com',
    lapse_docs_url: 'https://docs.gitlab.com/artifact-central/#renew-your-subscription',
    renew_subscription_url: 'https://customers.gitlab.com/gitlab/namespaces/22/renew',
  };

  const received = () => JSON.parse(document.getElementById('settings-app').dataset.received);

  beforeEach(() => {
    window.gon.subscriptions_url = 'https://customers.gitlab.com';
  });

  afterEach(() => {
    resetHTMLFixture();
  });

  describe('when the page has no mount element', () => {
    beforeEach(() => {
      setHTMLFixture('<div></div>');
    });

    it('mounts nothing', () => {
      expect(initArtifactRegistrySettings()).toBe(false);
    });
  });

  describe('when the page has the mount element', () => {
    beforeEach(() => {
      setHTMLFixture(
        `<div id="js-artifact-registry-settings" data-app-data='${JSON.stringify(appData)}'></div>`,
      );
      initArtifactRegistrySettings();
    });

    it('provides the organization and the client base URL from the app data', () => {
      expect(received().provide).toEqual({
        organizationGid: 'gid://gitlab/Organizations::Organization/42',
        organizationId: '42',
        clientBaseUrl: 'https://artifact-registry.example.com',
      });
    });

    it('passes the alert values from the app data and gon to the app', () => {
      expect(received().props).toEqual({
        gitlabComSubscriptions: true,
        canRenewSubscription: true,
        subscriptionsUrl: 'https://customers.gitlab.com',
        supportUrl: 'https://support.gitlab.com',
        lapseDocsUrl: 'https://docs.gitlab.com/artifact-central/#renew-your-subscription',
        renewSubscriptionUrl: 'https://customers.gitlab.com/gitlab/namespaces/22/renew',
      });
    });
  });

  describe('when the page data refuses renewal', () => {
    beforeEach(() => {
      setHTMLFixture(
        `<div id="js-artifact-registry-settings" data-app-data='${JSON.stringify({
          ...appData,
          can_renew_subscription: false,
        })}'></div>`,
      );
      initArtifactRegistrySettings();
    });

    it('passes the refusal to the app', () => {
      expect(received().props.canRenewSubscription).toBe(false);
    });
  });
});

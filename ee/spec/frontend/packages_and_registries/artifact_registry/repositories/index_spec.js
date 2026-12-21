import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import { initArtifactRegistryRepositories } from 'ee/packages_and_registries/artifact_registry/repositories';

jest.mock('~/lib/utils/vue3compat/init_vue_app');
jest.mock('~/lib/utils/breadcrumbs');

describe('initArtifactRegistryRepositories', () => {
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
      expect(initArtifactRegistryRepositories()).toBe(false);
      expect(initVueApp).not.toHaveBeenCalled();
    });
  });

  describe.each([true, false])('with can_renew_subscription set to %s', (canRenewSubscription) => {
    beforeEach(() => {
      const appData = {
        organization_gid: 'gid://gitlab/Organizations::Organization/42',
        slug: 'acme',
        base_path: '/o/default/-/artifact_central/acme/repositories',
        can_renew_subscription: canRenewSubscription,
      };
      setHTMLFixture(
        `<div id="js-artifact-registry-repositories" data-app-data='${JSON.stringify(appData)}'></div>`,
      );
      initArtifactRegistryRepositories();
    });

    it('passes the renewal decision from the page data to the app', () => {
      expect(initVueApp).toHaveBeenCalledWith(
        expect.objectContaining({ props: expect.objectContaining({ canRenewSubscription }) }),
      );
    });
  });
});

import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';
import { initArtifactRegistrySetup } from 'ee/packages_and_registries/artifact_registry/setup';

jest.mock('ee/packages_and_registries/artifact_registry/setup/app.vue', () => ({
  name: 'ArtifactRegistrySetupApp',
  inject: ['organizationPath', 'organizationGid', 'clientBaseUrl'],
  render(h) {
    return h('div', {
      attrs: {
        id: 'setup-app',
        'data-provided': JSON.stringify({
          organizationPath: this.organizationPath,
          organizationGid: this.organizationGid,
          clientBaseUrl: this.clientBaseUrl,
        }),
      },
    });
  },
}));

describe('initArtifactRegistrySetup', () => {
  const findProvided = () => JSON.parse(document.getElementById('setup-app').dataset.provided);

  afterEach(() => {
    resetHTMLFixture();
  });

  describe('when the page has no mount element', () => {
    it('returns false', () => {
      expect(initArtifactRegistrySetup()).toBe(false);
    });
  });

  describe('when the page has the mount element', () => {
    beforeEach(() => {
      setHTMLFixture(
        `<div id="js-artifact-registry-setup" data-app-data='${JSON.stringify({
          organization_path: 'gitlab-org',
          organization_gid: 'gid://gitlab/Organizations::Organization/42',
          client_base_url: 'https://artifact-registry.example.com',
        })}'></div>`,
      );
    });

    describe('when the app starts', () => {
      beforeEach(() => {
        initArtifactRegistrySetup();
      });

      it('provides the organization path, global ID and client base URL from the app data', () => {
        expect(findProvided()).toEqual({
          organizationPath: 'gitlab-org',
          organizationGid: 'gid://gitlab/Organizations::Organization/42',
          clientBaseUrl: 'https://artifact-registry.example.com',
        });
      });
    });
  });
});

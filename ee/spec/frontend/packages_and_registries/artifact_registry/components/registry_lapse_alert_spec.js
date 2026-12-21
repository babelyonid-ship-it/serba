import { GlAlert, GlLink, GlSprintf } from '@gitlab/ui';
import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import RegistryLapseAlert from 'ee/packages_and_registries/artifact_registry/components/registry_lapse_alert.vue';
import getArtifactRegistrySuspensionQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_artifact_registry_suspension.query.graphql';
import {
  ORGANIZATION_GID,
  mockArtifactRegistry,
  mockArtifactRegistryResponse,
} from 'ee_jest/packages_and_registries/artifact_registry/mock_data';

Vue.use(VueApollo);

const RENEW_SUBSCRIPTION_URL = 'https://customers.gitlab.com/gitlab/namespaces/22/renew';
const LAPSE_DOCS_URL = 'https://docs.gitlab.com/artifact-central/#renew-your-subscription';

describe('ArtifactRegistryLapseAlert', () => {
  let wrapper;
  let mockApollo;
  let registryHandler;

  const findAlert = () => wrapper.findComponent(GlAlert);
  const findLink = () => wrapper.findComponent(GlLink);

  const createComponent = ({ canRenewSubscription = false } = {}) => {
    registryHandler = jest.fn().mockResolvedValue(mockArtifactRegistryResponse());
    mockApollo = createControlledMockApollo([
      [getArtifactRegistrySuspensionQuery, registryHandler],
    ]);

    wrapper = shallowMountExtended(RegistryLapseAlert, {
      apolloProvider: mockApollo.apolloProvider,
      provide: { organizationGid: ORGANIZATION_GID },
      propsData: {
        canRenewSubscription,
        renewSubscriptionUrl: RENEW_SUBSCRIPTION_URL,
        docsUrl: LAPSE_DOCS_URL,
      },
      stubs: { GlAlert, GlSprintf },
    });
  };

  const answerRegistry = async (overrides) => {
    await waitForPromises();
    await mockApollo.resolveQuery(
      getArtifactRegistrySuspensionQuery,
      mockArtifactRegistryResponse(mockArtifactRegistry(overrides)),
    );
  };

  it('reads the registry of the organization', async () => {
    createComponent();
    await answerRegistry();

    expect(registryHandler).toHaveBeenCalledWith({ organizationId: ORGANIZATION_GID });
  });

  it('renders no alert until the registry query answers', () => {
    createComponent();

    expect(findAlert().exists()).toBe(false);
  });

  describe.each`
    case                                     | overrides
    ${'the registry has no suspension date'} | ${{ suspensionDate: null }}
    ${'the registry is already suspended'}   | ${{ suspensionDate: '2026-12-21', status: 'suspended' }}
    ${'pushes are already usage-blocked'}    | ${{ suspensionDate: '2026-12-21', status: 'limit_blocked' }}
  `('when $case', ({ overrides }) => {
    it('renders no alert', async () => {
      createComponent();
      await answerRegistry(overrides);

      expect(findAlert().exists()).toBe(false);
    });
  });

  describe('when the registry query fails', () => {
    beforeEach(async () => {
      jest.spyOn(Sentry, 'captureException');
      createComponent();
      await waitForPromises();
      await mockApollo.rejectQuery(getArtifactRegistrySuspensionQuery, new Error('GraphQL error'));
    });

    it('renders no alert', () => {
      expect(findAlert().exists()).toBe(false);
    });

    it('reports the failure to Sentry', () => {
      expect(Sentry.captureException).toHaveBeenCalledWith(expect.any(Error));
    });
  });

  describe('when the registry has a suspension date', () => {
    const SUSPENSION = { suspensionDate: '2026-12-21' };

    describe('for a user who can renew', () => {
      beforeEach(async () => {
        createComponent({ canRenewSubscription: true });
        await answerRegistry(SUSPENSION);
      });

      it('names the date and offers to renew', () => {
        expect(findAlert().props()).toMatchObject({
          variant: 'warning',
          dismissible: false,
          title: 'Your GitLab subscription no longer includes Artifact Central',
          primaryButtonText: 'Renew subscription',
          primaryButtonLink: RENEW_SUBSCRIPTION_URL,
        });
        expect(findAlert().text()).toContain(
          'Artifact Central becomes read-only on Dec 21, 2026. Renew your subscription before then to keep full access. Learn what happens next.',
        );
      });

      it('links to the docs on what happens next', () => {
        expect(findLink().attributes('href')).toBe(LAPSE_DOCS_URL);
        expect(findLink().attributes('target')).toBe('_blank');
        expect(findLink().props('showExternalIcon')).toBe(true);
      });

      it('does not carry the id that read-only controls point to', () => {
        expect(findAlert().attributes('id')).toBeUndefined();
      });
    });

    describe('for a user who cannot renew', () => {
      beforeEach(async () => {
        createComponent();
        await answerRegistry(SUSPENSION);
      });

      it('names the date and tells the user to contact the subscription owner, with no button', () => {
        expect(findAlert().props()).toMatchObject({
          title: 'Your GitLab subscription no longer includes Artifact Central',
          primaryButtonText: '',
          primaryButtonLink: '',
        });
        expect(findAlert().text()).toContain(
          'Artifact Central becomes read-only on Dec 21, 2026. Contact your subscription owner to renew before then to keep full access. Learn what happens next.',
        );
        expect(findLink().attributes('href')).toBe(LAPSE_DOCS_URL);
      });
    });
  });
});

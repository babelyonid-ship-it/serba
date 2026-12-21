import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import createDefaultClient from '~/lib/graphql';
import dismissUserCalloutMutation from '~/graphql_shared/mutations/dismiss_user_callout.mutation.graphql';
import orbitDiscoveryCardQuery from 'ee/orbit/graphql/queries/orbit_discovery_card.query.graphql';

// The app creates its client when the module loads, so the mock client has to exist before the import.
jest.mock('~/lib/graphql');

describe('initOrbitDiscoveryInfo', () => {
  let cardHandler;
  let dismissHandler;
  let initOrbitDiscoveryInfo;

  const findDismiss = () => document.querySelector('[data-testid="orbit-discovery-card-dismiss"]');

  beforeAll(async () => {
    cardHandler = jest.fn();
    dismissHandler = jest.fn();
    createDefaultClient.mockReturnValue(
      createMockApollo([
        [orbitDiscoveryCardQuery, cardHandler],
        [dismissUserCalloutMutation, dismissHandler],
      ]).defaultClient,
    );

    ({ initOrbitDiscoveryInfo } = await import('ee/pages/projects/show/init_orbit_discovery_info'));
  });

  beforeEach(() => {
    cardHandler.mockResolvedValue({
      data: {
        group: {
          __typename: 'Group',
          id: 'gid://gitlab/Group/1',
          orbit: {
            __typename: 'OrbitNamespace',
            discoveryCard: {
              __typename: 'OrbitDiscoveryCard',
              show: true,
              experimentContext: {
                __typename: 'OrbitDiscoveryCardExperimentContext',
                experiment: 'orbit_discovery_card',
                key: 'abc',
                variant: 'candidate',
              },
            },
          },
        },
      },
    });
    dismissHandler.mockResolvedValue({
      data: {
        userCalloutCreate: {
          errors: [],
          userCallout: { dismissedAt: '2026-12-03T00:00:00Z', featureName: 'ORBIT_DISCOVERY_CARD' },
        },
      },
    });
  });

  afterEach(() => {
    resetHTMLFixture();
  });

  describe('when the page has no mount element', () => {
    beforeEach(() => {
      setHTMLFixture('<div></div>');
    });

    it('does not mount the app', () => {
      expect(initOrbitDiscoveryInfo()).toBeNull();
    });
  });

  describe('when the page has the mount element', () => {
    beforeEach(async () => {
      setHTMLFixture(
        '<div id="js-orbit-discovery-info" data-group-path="fernbrook" data-settings-path="/groups/fernbrook/-/settings/orbit"></div>',
      );
      initOrbitDiscoveryInfo();
      await waitForPromises();
    });

    it('renders the card after asking the server about the group', () => {
      expect(cardHandler).toHaveBeenCalledWith({ fullPath: 'fernbrook', page: 'PROJECT_OVERVIEW' });
      expect(findDismiss()).not.toBeNull();
    });

    it('saves the dismissal through Apollo', async () => {
      findDismiss().click();
      await waitForPromises();

      expect(dismissHandler).toHaveBeenCalledWith({
        input: { featureName: 'orbit_discovery_card' },
      });
    });
  });
});

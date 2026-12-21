import Vue from 'vue';
import VueApollo from 'vue-apollo';
import createMockApollo from 'helpers/mock_apollo_helper';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import dismissUserCalloutMutation from '~/graphql_shared/mutations/dismiss_user_callout.mutation.graphql';
import getUserCalloutsQuery from '~/graphql_shared/queries/get_user_callouts.query.graphql';
import UserCalloutDismisser from '~/vue_shared/components/user_callout_dismisser.vue';
import OrbitDiscoveryOffer from 'ee/orbit/components/discovery/orbit_discovery_offer.vue';
import orbitDiscoveryCardQuery from 'ee/orbit/graphql/queries/orbit_discovery_card.query.graphql';

Vue.use(VueApollo);

jest.mock('~/sentry/sentry_browser_wrapper');

describe('OrbitDiscoveryOffer', () => {
  let wrapper;
  let cardHandler;
  let calloutsHandler;
  let dismissHandler;

  const experimentContext = {
    __typename: 'OrbitDiscoveryCardExperimentContext',
    experiment: 'orbit_discovery_card',
    key: 'abc',
    variant: 'candidate',
  };

  const cardResponse = (discoveryCard) => ({
    data: {
      group: {
        __typename: 'Group',
        id: 'gid://gitlab/Group/1',
        orbit: { __typename: 'OrbitNamespace', discoveryCard },
      },
    },
  });

  const shownCard = { __typename: 'OrbitDiscoveryCard', show: true, experimentContext };
  const hiddenCard = { __typename: 'OrbitDiscoveryCard', show: false, experimentContext: null };

  const findOffer = () => wrapper.findByTestId('offer');

  const createComponent = async () => {
    wrapper = shallowMountExtended(OrbitDiscoveryOffer, {
      propsData: { groupPath: 'fernbrook', page: 'project_overview' },
      apolloProvider: createMockApollo([
        [orbitDiscoveryCardQuery, cardHandler],
        [getUserCalloutsQuery, calloutsHandler],
        [dismissUserCalloutMutation, dismissHandler],
      ]),
      scopedSlots: {
        default:
          '<button data-testid="offer" :data-context="JSON.stringify(props.experimentContext)" @click="props.dismiss">Offer</button>',
      },
      stubs: { UserCalloutDismisser },
    });

    await waitForPromises();
  };

  beforeEach(() => {
    cardHandler = jest.fn().mockResolvedValue(cardResponse(shownCard));
    calloutsHandler = jest.fn();
    dismissHandler = jest.fn().mockResolvedValue({
      data: {
        userCalloutCreate: {
          errors: [],
          userCallout: { dismissedAt: '2026-12-03T00:00:00Z', featureName: 'ORBIT_DISCOVERY_CARD' },
        },
      },
    });
  });

  describe('when the server says to show the offer', () => {
    beforeEach(async () => {
      await createComponent();
    });

    it('asks the server about the group and the page', () => {
      expect(cardHandler).toHaveBeenCalledWith({ fullPath: 'fernbrook', page: 'PROJECT_OVERVIEW' });
    });

    it('renders the offer with the experiment context for its events', () => {
      expect(JSON.parse(findOffer().attributes('data-context'))).toEqual({
        experiment: 'orbit_discovery_card',
        key: 'abc',
        variant: 'candidate',
      });
    });

    it('does not read the dismissal, which the server checked', () => {
      expect(calloutsHandler).not.toHaveBeenCalled();
    });

    describe('when the offer is dismissed', () => {
      beforeEach(async () => {
        findOffer().trigger('click');
        await waitForPromises();
      });

      it('hides the offer', () => {
        expect(findOffer().exists()).toBe(false);
      });

      it('saves the dismissal for the user', () => {
        expect(dismissHandler).toHaveBeenCalledWith({
          input: { featureName: 'orbit_discovery_card' },
        });
      });
    });
  });

  describe.each`
    reason                                     | response
    ${'the server says not to show the offer'} | ${cardResponse(hiddenCard)}
    ${'the server gives no card'}              | ${cardResponse(null)}
    ${'the server gives no GitLab Orbit data'} | ${{ data: { group: { __typename: 'Group', id: 'gid://gitlab/Group/1', orbit: null } } }}
    ${'the server gives no group'}             | ${{ data: { group: null } }}
  `('when $reason', ({ response }) => {
    beforeEach(async () => {
      cardHandler.mockResolvedValue(response);
      await createComponent();
    });

    it('renders nothing', () => {
      expect(findOffer().exists()).toBe(false);
      expect(Sentry.captureException).not.toHaveBeenCalled();
    });
  });

  describe('when the request fails', () => {
    beforeEach(async () => {
      cardHandler.mockRejectedValue(new Error('Network error'));
      await createComponent();
    });

    it('renders nothing and reports the error', () => {
      expect(findOffer().exists()).toBe(false);
      expect(Sentry.captureException).toHaveBeenCalled();
    });
  });
});

import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlBadge, GlTable } from '@gitlab/ui';
import CreateSpendProfileModal from 'ee/usage_quotas/wallet_agnostic_credits_dashboard/credit_caps/components/create_spend_profile_modal.vue';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import SpendProfilesList from 'ee/usage_quotas/wallet_agnostic_credits_dashboard/credit_caps/components/spend_profiles_list.vue';
import getSpendProfilesQuery from 'ee/usage_quotas/wallet_agnostic_credits_dashboard/credit_caps/graphql/get_spend_profiles.query.graphql';
import { shallowMountExtended, mountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import createMockApollo from 'helpers/mock_apollo_helper';
import { logError } from '~/lib/logger';
import { captureException } from '~/sentry/sentry_browser_wrapper';
import {
  mockSpendProfilesData,
  mockSpendProfilesEmpty,
  mockSpendProfilesNull,
  mockSpendProfile,
} from 'ee_jest/usage_quotas/wallet_agnostic_credits_dashboard/credit_caps/mock_data';

jest.mock('~/lib/logger');
jest.mock('~/sentry/sentry_browser_wrapper');

Vue.use(VueApollo);

describe('CreditCapsSpendProfilesList', () => {
  /** @type {import('helpers/vue_test_utils_helper').ExtendedWrapper} */
  let wrapper;
  /** @type {jest.Mock} */
  let getSpendProfilesHandler;

  const createComponent = ({ provide = {}, mountFn = shallowMountExtended } = {}) => {
    const apolloProvider = createMockApollo([[getSpendProfilesQuery, getSpendProfilesHandler]]);

    wrapper = mountFn(SpendProfilesList, {
      apolloProvider,
      provide: {
        namespacePath: null,
        organizationId: null,
        ...provide,
      },
      stubs: { CrudComponent },
    });
  };

  const findCrudComponent = () => wrapper.findComponent(CrudComponent);
  const findTable = () => wrapper.findComponent(GlTable);
  const findNewButton = () => wrapper.findComponentByTestId('new-spend-profile-button');
  const findCreateModal = () => wrapper.findComponent(CreateSpendProfileModal);
  const findErrorAlert = () => wrapper.findComponentByTestId('spend-profiles-error-alert');

  beforeEach(() => {
    getSpendProfilesHandler = jest.fn().mockResolvedValue(mockSpendProfilesData);
  });

  describe('loading state', () => {
    beforeEach(() => {
      getSpendProfilesHandler = jest.fn().mockReturnValue(new Promise(() => {}));
      createComponent();
    });

    it('passes isLoading to the crud component', () => {
      expect(findCrudComponent().props('isLoading')).toBe(true);
    });

    it('does not show the table', () => {
      expect(findTable().exists()).toBe(false);
    });

    it('does not show the error alert', () => {
      expect(findErrorAlert().exists()).toBe(false);
    });
  });

  describe('when data loads successfully', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('passes isLoading false to the crud component', () => {
      expect(findCrudComponent().props('isLoading')).toBe(false);
    });

    it('does not show the error alert', () => {
      expect(findErrorAlert().exists()).toBe(false);
    });

    it('renders the table', () => {
      expect(findTable().exists()).toBe(true);
    });

    it('passes spend profiles as table items', () => {
      expect(findTable().props('items')).toHaveLength(2);
    });

    it('passes the correct fields to the table', () => {
      expect(
        findTable()
          .props('fields')
          .map((f) => f.key),
      ).toEqual(['name', 'sharedCap', 'sharedCreditsUsed', 'membersCount']);
    });
  });

  describe('create spend profile modal', () => {
    beforeEach(async () => {
      createComponent({ mountFn: mountExtended });
      await waitForPromises();
    });

    it('renders the New spend profile button', () => {
      expect(findNewButton().text()).toBe('New spend profile');
    });

    it('renders the modal hidden', () => {
      expect(findCreateModal().props('visible')).toBe(false);
    });

    it('shows the modal after clicking the button', async () => {
      await findNewButton().trigger('click');

      expect(findCreateModal().props('visible')).toBe(true);
    });

    it('hides the modal on hidden', async () => {
      await findNewButton().trigger('click');
      findCreateModal().vm.$emit('hidden');
      await nextTick();

      expect(findCreateModal().props('visible')).toBe(false);
    });

    it('refetches spend profiles on saved', async () => {
      expect(getSpendProfilesHandler).toHaveBeenCalledTimes(1);

      findCreateModal().vm.$emit('saved');
      await waitForPromises();

      expect(getSpendProfilesHandler).toHaveBeenCalledTimes(2);
    });
  });

  describe('when spend profiles list is empty', () => {
    beforeEach(async () => {
      getSpendProfilesHandler = jest.fn().mockResolvedValue(mockSpendProfilesEmpty);
      createComponent();
      await waitForPromises();
    });

    it('renders the table with no items', () => {
      expect(findTable().exists()).toBe(true);
      expect(findTable().props('items')).toHaveLength(0);
    });
  });

  describe('when spendProfiles is null', () => {
    beforeEach(async () => {
      getSpendProfilesHandler = jest.fn().mockResolvedValue(mockSpendProfilesNull);
      createComponent();
      await waitForPromises();
    });

    it('does not render the table', () => {
      expect(findTable().exists()).toBe(false);
    });

    it('does not show an error alert', () => {
      expect(findErrorAlert().exists()).toBe(false);
    });
  });

  describe('when query fails', () => {
    beforeEach(async () => {
      getSpendProfilesHandler = jest.fn().mockRejectedValue(new Error('Network error'));
      createComponent();
      await waitForPromises();
    });

    it('shows the error alert', () => {
      expect(findErrorAlert().exists()).toBe(true);
    });

    it('renders the error alert as non-dismissible with danger variant', () => {
      expect(findErrorAlert().props('variant')).toBe('danger');
      expect(findErrorAlert().props('dismissible')).toBe(false);
    });

    it('does not show the table', () => {
      expect(findTable().exists()).toBe(false);
    });

    it('logs the error', () => {
      expect(logError).toHaveBeenCalledWith(expect.any(Error));
    });

    it('captures the exception in Sentry', () => {
      expect(captureException).toHaveBeenCalledWith(expect.any(Error));
    });
  });

  describe('when namespacePath is provided', () => {
    beforeEach(async () => {
      createComponent({ provide: { namespacePath: 'my-group' } });
      await waitForPromises();
    });

    it('passes namespacePath to the query', () => {
      expect(getSpendProfilesHandler).toHaveBeenCalledWith({
        namespacePath: 'my-group',
        organizationId: null,
      });
    });
  });

  describe('when organizationId is provided', () => {
    const organizationId = 'gid://gitlab/Organizations::Organization/1';

    beforeEach(async () => {
      createComponent({ provide: { organizationId } });
      await waitForPromises();
    });

    it('passes organizationId to the query', () => {
      expect(getSpendProfilesHandler).toHaveBeenCalledWith({
        namespacePath: null,
        organizationId,
      });
    });
  });

  describe('cell rendering', () => {
    const findRows = () => wrapper.findAll('tbody tr');
    const findCells = (rowIndex) => findRows().at(rowIndex).findAll('td');

    beforeEach(async () => {
      createComponent({ mountFn: mountExtended });
      await waitForPromises();
    });

    describe('name cell', () => {
      it('renders the profile name', () => {
        expect(findCells(1).at(0).text()).toContain(mockSpendProfile.name);
      });

      it('renders the Default badge for the default profile', () => {
        expect(findCells(0).at(0).findComponent(GlBadge).exists()).toBe(true);
      });

      it('does not render a badge for a non-default profile', () => {
        expect(findCells(1).at(0).findComponent(GlBadge).exists()).toBe(false);
      });
    });

    describe('sharedCap cell', () => {
      it('renders "Off" for the profile with cap disabled', () => {
        expect(findCells(0).at(1).text()).toBe('Off');
      });

      it('renders formatted credits for the profile with cap set', () => {
        expect(findCells(1).at(1).text()).toBe('1,000 credits');
      });

      it('renders "No cap" for a profile with cap enabled but no cap value', async () => {
        getSpendProfilesHandler = jest.fn().mockResolvedValue({
          data: {
            subscriptionUsage: {
              budgetCaps: {
                spendProfiles: [{ ...mockSpendProfile, sharedCap: null, sharedCapEnabled: true }],
              },
            },
          },
        });
        createComponent({ mountFn: mountExtended });
        await waitForPromises();

        expect(wrapper.find('tbody tr td:nth-child(2)').text()).toBe('No cap');
      });
    });

    describe('sharedCreditsUsed cell', () => {
      it('renders "—" for null sharedCreditsUsed', () => {
        expect(findCells(0).at(2).text()).toBe('—');
      });

      it('renders the formatted credits used', () => {
        expect(findCells(1).at(2).text()).toBe('450');
      });
    });

    describe('membersCount cell', () => {
      it('renders "—" for the default profile', () => {
        expect(findCells(0).at(3).text()).toBe('—');
      });

      it('renders the member count for a non-default profile', () => {
        expect(findCells(1).at(3).text()).toBe('12 members');
      });
    });
  });
});

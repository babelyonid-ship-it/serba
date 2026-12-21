import { ApolloError } from '@apollo/client/core';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlTokenSelector } from '@gitlab/ui';
import UserOverrideSelect from 'ee/usage_quotas/wallet_agnostic_credits_dashboard/credit_caps/components/user_override_select.vue';
import searchAllUsersQuery from '~/graphql_shared/queries/users_search_all.query.graphql';
import searchGroupUsersQuery from '~/graphql_shared/queries/group_users_search.query.graphql';
import searchOrganizationUsersQuery from 'ee/usage_quotas/wallet_agnostic_credits_dashboard/credit_caps/graphql/get_organization_users.query.graphql';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import createMockApollo from 'helpers/mock_apollo_helper';
import { logError } from '~/lib/logger';
import { captureException } from '~/sentry/sentry_browser_wrapper';
import {
  mockSearchAllUsersResult,
  mockSearchGroupUsersResult,
  mockSearchOrganizationUsersResult,
  mockSearchUsers,
} from 'ee_jest/usage_quotas/wallet_agnostic_credits_dashboard/credit_caps/mock_data';

jest.mock('~/lib/logger');
jest.mock('~/sentry/sentry_browser_wrapper');

Vue.use(VueApollo);

describe('CreditCapsUserOverrideSelect', () => {
  /** @type {import('helpers/vue_test_utils_helper').ExtendedWrapper} */
  let wrapper;
  /** @type {jest.Mock} */
  let searchAllUsersHandler;
  /** @type {jest.Mock} */
  let searchGroupUsersHandler;
  /** @type {jest.Mock} */
  let searchOrganizationUsersHandler;

  const createComponent = ({ provide = {}, props = {} } = {}) => {
    const apolloProvider = createMockApollo([
      [searchAllUsersQuery, searchAllUsersHandler],
      [searchGroupUsersQuery, searchGroupUsersHandler],
      [searchOrganizationUsersQuery, searchOrganizationUsersHandler],
    ]);

    wrapper = shallowMountExtended(UserOverrideSelect, {
      apolloProvider,
      propsData: { value: [], ...props },
      provide: { namespacePath: null, ...provide },
    });
  };

  const findTokenSelector = () => wrapper.findComponent(GlTokenSelector);
  const findErrorAlert = () => wrapper.findByTestId('user-override-select-error-alert');

  const search = async (term) => {
    findTokenSelector().vm.$emit('text-input', term);
    await nextTick();
    jest.runAllTimers();
    await waitForPromises();
  };

  beforeEach(() => {
    searchAllUsersHandler = jest.fn().mockResolvedValue(mockSearchAllUsersResult);
    searchGroupUsersHandler = jest.fn().mockResolvedValue(mockSearchGroupUsersResult);
    searchOrganizationUsersHandler = jest.fn().mockResolvedValue(mockSearchOrganizationUsersResult);
  });

  describe('rendering', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders the token selector', () => {
      expect(findTokenSelector().exists()).toBe(true);
    });

    it('passes disabled=false by default', () => {
      expect(findTokenSelector().attributes('disabled')).toBeUndefined();
    });

    it('passes disabled prop to the token selector', () => {
      createComponent({ props: { value: [], disabled: true } });
      expect(findTokenSelector().attributes('disabled')).toBeDefined();
    });

    it('does not show an error alert', () => {
      expect(findErrorAlert().exists()).toBe(false);
    });
  });

  describe('placeholder text', () => {
    describe('when no users selected', () => {
      beforeEach(() => {
        createComponent({ props: { value: [] } });
      });

      it('shows placeholder', () => {
        expect(findTokenSelector().props('placeholder')).toBe('Search for a user');
      });
    });

    describe('when users are selected', () => {
      beforeEach(() => {
        createComponent({ props: { value: [mockSearchUsers[0]] } });
      });

      it('hides placeholder', () => {
        expect(findTokenSelector().props('placeholder')).toBe('');
      });
    });
  });

  describe('user search', () => {
    beforeEach(() => {
      jest.useFakeTimers();
    });

    afterEach(() => {
      jest.useRealTimers();
    });

    describe('on SM (namespacePath=null)', () => {
      it('uses searchAllUsers query', async () => {
        createComponent({ provide: { namespacePath: null } });
        await search('diana');
        expect(searchAllUsersHandler).toHaveBeenLastCalledWith(
          expect.objectContaining({ search: 'diana' }),
        );
      });

      it('does not call searchGroupUsers', async () => {
        createComponent({ provide: { namespacePath: null } });
        await search('diana');
        expect(searchGroupUsersHandler).not.toHaveBeenCalled();
      });
    });

    describe('on SaaS (namespacePath set)', () => {
      it('uses searchGroupUsers query with fullPath', async () => {
        createComponent({ provide: { namespacePath: 'my-group' } });
        await search('diana');
        expect(searchGroupUsersHandler).toHaveBeenLastCalledWith(
          expect.objectContaining({ search: 'diana', fullPath: 'my-group' }),
        );
      });

      it('does not call searchAllUsers', async () => {
        createComponent({ provide: { namespacePath: 'my-group' } });
        await search('diana');
        expect(searchAllUsersHandler).not.toHaveBeenCalled();
      });
    });

    describe('on an Organization (organizationId set)', () => {
      const organizationId = 'gid://gitlab/Organizations::Organization/1';

      beforeEach(async () => {
        createComponent({ provide: { organizationId } });
        await search('diana');
      });

      it('uses the Organization users query with organizationId', () => {
        expect(searchOrganizationUsersHandler).toHaveBeenLastCalledWith(
          expect.objectContaining({ search: 'diana', organizationId }),
        );
      });

      it('does not search the group or all users', () => {
        expect(searchGroupUsersHandler).not.toHaveBeenCalled();
        expect(searchAllUsersHandler).not.toHaveBeenCalled();
      });

      it('lists the Organization users', () => {
        expect(findTokenSelector().props('dropdownItems')).toEqual(mockSearchUsers);
      });
    });

    describe('when fewer than 3 characters typed', () => {
      beforeEach(async () => {
        createComponent();
        findTokenSelector().vm.$emit('text-input', 'di');
        jest.runAllTimers();
        await waitForPromises();
      });

      it('skips query', () => {
        expect(searchAllUsersHandler).not.toHaveBeenCalledWith(
          expect.objectContaining({ search: 'di' }),
        );
      });
    });

    describe('when the search term is cleared', () => {
      beforeEach(async () => {
        createComponent();
        await search('diana');
        await search('');
      });

      it('does not skip the query', () => {
        expect(searchAllUsersHandler).toHaveBeenLastCalledWith(
          expect.objectContaining({ search: '' }),
        );
      });
    });
  });

  describe('when the search query fails', () => {
    beforeEach(async () => {
      jest.useFakeTimers();
      createComponent();
      await waitForPromises();
      await search('diana');
      searchAllUsersHandler.mockRejectedValue(new Error('Network error'));
      await search('clark');
    });

    afterEach(() => {
      jest.useRealTimers();
    });

    it('shows an error alert', () => {
      expect(findErrorAlert().exists()).toBe(true);
      expect(findErrorAlert().text()).toBe('Something went wrong while searching for users.');
    });

    it('clears stale search results', () => {
      expect(findTokenSelector().props('dropdownItems')).toEqual([]);
    });

    it('logs the error', () => {
      expect(logError).toHaveBeenCalledWith(expect.any(Error));
    });

    it('captures the error in Sentry', () => {
      expect(captureException).toHaveBeenCalledWith(expect.any(Error));
    });

    describe('when a new search is triggered', () => {
      beforeEach(async () => {
        searchAllUsersHandler.mockResolvedValue(mockSearchAllUsersResult);
        await search('bob');
      });

      it('hides the alert', () => {
        expect(findErrorAlert().exists()).toBe(false);
      });
    });
  });

  describe('when the search fails with search_too_broad', () => {
    const tooBroadError = new ApolloError({
      graphQLErrors: [
        {
          message: 'The user search took too long. Try a more specific search term.',
          extensions: { code: 'search_too_broad' },
        },
      ],
    });

    beforeEach(async () => {
      jest.useFakeTimers();
      createComponent({
        provide: { organizationId: 'gid://gitlab/Organizations::Organization/1' },
      });
      await waitForPromises();
      await search('diana');
      searchOrganizationUsersHandler.mockRejectedValueOnce(tooBroadError);
      await search('ali');
    });

    afterEach(() => {
      jest.useRealTimers();
    });

    it('shows the specific error message', () => {
      expect(findErrorAlert().exists()).toBe(true);
      expect(findErrorAlert().text()).toBe(
        'The user search took too long. Try a more specific search term.',
      );
    });

    it('clears stale search results', () => {
      expect(findTokenSelector().props('dropdownItems')).toEqual([]);
    });

    it('logs the error locally without sending it to Sentry', () => {
      expect(logError).toHaveBeenCalledWith(expect.any(Error));
      expect(captureException).not.toHaveBeenCalled();
    });

    describe('when the next search fails with mixed GraphQL errors', () => {
      const mixedError = new ApolloError({
        graphQLErrors: [
          tooBroadError.graphQLErrors[0],
          { message: 'Something else failed', extensions: { code: 'internal_error' } },
        ],
      });

      beforeEach(async () => {
        searchOrganizationUsersHandler.mockRejectedValueOnce(mixedError);
        await search('bob');
      });

      it('shows the generic message and sends the error to Sentry', () => {
        expect(findErrorAlert().text()).toBe('Something went wrong while searching for users.');
        expect(captureException).toHaveBeenCalledWith(mixedError);
      });
    });

    describe('when the next search fails with another error', () => {
      beforeEach(async () => {
        searchOrganizationUsersHandler.mockRejectedValueOnce(new Error('Network error'));
        await search('bob');
      });

      it('restores the generic error message and Sentry reporting', () => {
        expect(findErrorAlert().text()).toBe('Something went wrong while searching for users.');
        expect(captureException).toHaveBeenCalledWith(expect.any(Error));
      });
    });
  });

  describe('no results message', () => {
    describe('when fewer than 3 characters typed', () => {
      beforeEach(async () => {
        createComponent();
        findTokenSelector().vm.$emit('text-input', 'di');
        await nextTick();
      });

      it('shows too-short message', () => {
        expect(findTokenSelector().props('placeholder')).not.toBeNull();
        expect(wrapper.text()).toContain('Type at least 3 characters to search for users.');
      });
    });

    it('shows no users found message otherwise', () => {
      createComponent();
      expect(wrapper.text()).toContain('No users found.');
    });
  });

  describe('emitting input', () => {
    describe('when token selector emits input', () => {
      beforeEach(async () => {
        createComponent();
        findTokenSelector().vm.$emit('input', [mockSearchUsers[0]]);
        await nextTick();
      });

      it('emits input', () => {
        expect(wrapper.emitted('input')).toEqual([[[mockSearchUsers[0]]]]);
      });
    });
  });
});

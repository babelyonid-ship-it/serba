import { ApolloError } from '@apollo/client/core';
import { GlAvatar, GlCollapsibleListbox } from '@gitlab/ui';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import createMockApollo from 'helpers/mock_apollo_helper';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import OrganizationUsersSelect from 'ee/organizations/access/components/organization_users_select.vue';
import searchOrganizationUsers from 'ee/organizations/access/graphql/queries/search_organization_users.query.graphql';
import { DEFAULT_DEBOUNCE_AND_THROTTLE_MS } from '~/lib/utils/constants';

Vue.use(VueApollo);

const ORGANIZATION_GID = 'gid://gitlab/Organizations::Organization/1';

const user = (id, name, username) => ({
  __typename: 'UserCore',
  id: `gid://gitlab/User/${id}`,
  name,
  username,
  avatarUrl: null,
});

const CASEY = user(7, 'Casey Wu', 'cwu');
const DREW = user(8, 'Drew Park', 'dpark');
const ROBIN = user(9, 'Robin Hale', 'rhale');

const usersResponse = (users) => ({
  data: {
    organization: {
      __typename: 'Organization',
      id: ORGANIZATION_GID,
      organizationUsers: {
        __typename: 'OrganizationUserConnection',
        nodes: users.map((u, index) => ({
          __typename: 'OrganizationUser',
          id: `gid://gitlab/Organizations::OrganizationUser/${index}`,
          user: u,
        })),
      },
    },
  },
});

describe('OrganizationAccessUsersSelect', () => {
  let wrapper;
  let usersHandler;

  const createComponent = ({
    handler = jest.fn().mockResolvedValue(usersResponse([CASEY, DREW, ROBIN])),
  } = {}) => {
    usersHandler = handler;
    wrapper = shallowMountExtended(OrganizationUsersSelect, {
      apolloProvider: createMockApollo([[searchOrganizationUsers, usersHandler]]),
      provide: { organizationGid: ORGANIZATION_GID },
      propsData: { toggleId: 'members-toggle' },
      stubs: { GlCollapsibleListbox },
    });
  };

  const findListbox = () => wrapper.findComponent(GlCollapsibleListbox);
  const findErrorAlert = () => wrapper.findByTestId('organization-users-select-error-alert');
  const findItemValues = () =>
    findListbox()
      .props('items')
      .map(({ value }) => value);
  const select = async (ids) => {
    findListbox().vm.$emit('select', ids);
    await waitForPromises();
  };
  // The query is debounced, including the first load.
  const settle = async () => {
    jest.advanceTimersByTime(DEFAULT_DEBOUNCE_AND_THROTTLE_MS);
    await waitForPromises();
  };
  const search = async (term) => {
    findListbox().vm.$emit('search', term);
    await nextTick();
    await settle();
  };

  describe('when it loads', () => {
    beforeEach(async () => {
      createComponent();
      await settle();
    });

    it('lists organization members from organizationUsers', () => {
      expect(usersHandler).toHaveBeenCalledWith({
        organizationId: ORGANIZATION_GID,
        search: null,
        first: 20,
      });
      expect(findItemValues()).toEqual([CASEY.id, DREW.id, ROBIN.id]);
    });

    it('renders a searchable multi-select with the toggle id', () => {
      expect(findListbox().props()).toMatchObject({
        toggleId: 'members-toggle',
        multiple: true,
        searchable: true,
        toggleText: 'Select members',
        noResultsText: 'No matching organization members.',
      });
    });

    it('renders each member with an avatar and username', () => {
      expect(wrapper.findAllComponents(GlAvatar)).toHaveLength(3);
      expect(findListbox().text()).toContain('@cwu');
    });

    it('does not show the error alert', () => {
      expect(findErrorAlert().exists()).toBe(false);
    });

    it('marks the avatars as decorative', () => {
      expect(wrapper.findComponent(GlAvatar).props('alt')).toBe('');
    });
  });

  describe('when members are selected', () => {
    beforeEach(async () => {
      createComponent();
      await settle();
    });

    it('emits the selected users', async () => {
      await select([CASEY.id, DREW.id]);

      expect(wrapper.emitted('input')).toEqual([[[CASEY, DREW]]]);
    });

    it('names up to two members in the toggle', async () => {
      await select([CASEY.id, DREW.id]);

      expect(findListbox().props('toggleText')).toBe('Casey Wu, Drew Park');
    });

    describe('when more than two are selected', () => {
      beforeEach(async () => {
        await select([CASEY.id, DREW.id, ROBIN.id]);
      });

      it('counts the rest', () => {
        expect(findListbox().props('toggleText')).toBe('Casey Wu, Drew Park, and 1 more');
      });
    });
  });

  describe('when the user searches', () => {
    beforeEach(async () => {
      createComponent();
      await settle();
      await select([CASEY.id]);
      usersHandler.mockResolvedValue(usersResponse([ROBIN]));
      await search('  rob ');
    });

    it('searches organizationUsers with the trimmed term', () => {
      expect(usersHandler).toHaveBeenLastCalledWith({
        organizationId: ORGANIZATION_GID,
        search: 'rob',
        first: 20,
      });
    });

    it('keeps the selected member listed above the results', () => {
      expect(findItemValues()).toEqual([CASEY.id, ROBIN.id]);
      expect(findListbox().props('selected')).toEqual([CASEY.id]);
    });
  });

  describe('when the search fails', () => {
    beforeEach(async () => {
      createComponent({ handler: jest.fn().mockRejectedValue(new Error('denied')) });
      await settle();
    });

    it('says the members could not be searched', () => {
      expect(findListbox().props('noResultsText')).toBe(
        'Members could not be searched. Try again later.',
      );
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
      createComponent();
      await settle();
      usersHandler.mockRejectedValueOnce(tooBroadError);
      await search('al');
    });

    it('clears stale results and asks for a more specific search term', () => {
      expect(findItemValues()).toEqual([]);
      expect(findListbox().props('noResultsText')).toBe(
        'The user search took too long. Try a more specific search term.',
      );
    });

    describe('when the input changes only by whitespace', () => {
      beforeEach(async () => {
        await search('al ');
      });

      it('does not search again and keeps the error message', () => {
        expect(usersHandler).toHaveBeenCalledTimes(2);
        expect(findListbox().props('noResultsText')).toBe(
          'The user search took too long. Try a more specific search term.',
        );
      });
    });

    describe('when the next search succeeds', () => {
      beforeEach(async () => {
        usersHandler.mockResolvedValueOnce(usersResponse([ROBIN]));
        await search('robin hale');
      });

      it('clears the error message', () => {
        expect(findListbox().props('noResultsText')).toBe('No matching organization members.');
      });
    });

    describe('when the next search fails with another error', () => {
      beforeEach(async () => {
        usersHandler.mockRejectedValueOnce(new Error('Network error'));
        await search('bob');
      });

      it('shows the generic message', () => {
        expect(findListbox().props('noResultsText')).toBe(
          'Members could not be searched. Try again later.',
        );
      });
    });

    describe('when the next search fails with mixed GraphQL errors', () => {
      const mixedError = new ApolloError({
        graphQLErrors: [
          tooBroadError.graphQLErrors[0],
          { message: 'Something else failed', extensions: { code: 'internal_error' } },
        ],
      });

      beforeEach(async () => {
        usersHandler.mockRejectedValueOnce(mixedError);
        await search('bob');
      });

      it('shows the generic message', () => {
        expect(findListbox().props('noResultsText')).toBe(
          'Members could not be searched. Try again later.',
        );
      });
    });

    describe('when members are already selected', () => {
      beforeEach(async () => {
        usersHandler.mockResolvedValueOnce(usersResponse([CASEY, DREW]));
        await search('casey');
        await select([CASEY.id]);
      });

      it('does not show the error alert', () => {
        expect(findErrorAlert().exists()).toBe(false);
      });

      describe('when the next search fails with search_too_broad', () => {
        beforeEach(async () => {
          usersHandler.mockRejectedValueOnce(tooBroadError);
          await search('al');
        });

        it('keeps the selected member and shows the error alert in the footer', () => {
          expect(findItemValues()).toEqual([CASEY.id]);
          expect(findErrorAlert().text()).toBe(
            'The user search took too long. Try a more specific search term.',
          );
        });
      });
    });
  });
});

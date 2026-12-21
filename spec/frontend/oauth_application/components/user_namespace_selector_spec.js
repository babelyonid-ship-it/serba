import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { createAlert } from '~/alert';
import UserNamespaceSelector from '~/oauth_application/components/user_namespace_selector.vue';
import getUserGroupsAndProjects from '~/personal_access_tokens/graphql/get_user_groups_and_projects.query.graphql';
import GranularNamespaceSelector from '~/vue_shared/access_tokens/components/granular_namespace_selector.vue';
import { DEBOUNCE_DELAY } from '~/vue_shared/components/filtered_search_bar/constants';

Vue.use(VueApollo);

jest.mock('~/alert');

describe('UserNamespaceSelector', () => {
  let wrapper;

  const group = {
    id: 'gid://gitlab/Group/2',
    name: 'Widgets',
    fullPath: 'acme/widgets',
    projectsCount: 1,
    descendantGroupsCount: 0,
    __typename: 'Group',
  };
  const project = {
    id: 'gid://gitlab/Project/3',
    name: 'Site',
    fullPath: 'acme/widgets/site',
    __typename: 'Project',
  };

  const mockResponse = {
    data: {
      projects: { nodes: [project], __typename: 'ProjectConnection' },
      user: {
        id: 'gid://gitlab/User/1',
        groups: { nodes: [group], __typename: 'GroupConnection' },
        __typename: 'UserCore',
      },
    },
  };

  const mockQueryHandler = jest.fn().mockResolvedValue(mockResponse);
  const membershipSearch = (search) => ({
    id: 'gid://gitlab/User/1',
    search,
    fullPath: '',
    hasSearch: false,
  });

  const createComponent = ({ queryHandler = mockQueryHandler, props = {} } = {}) => {
    wrapper = shallowMountExtended(UserNamespaceSelector, {
      apolloProvider: createMockApollo([[getUserGroupsAndProjects, queryHandler]]),
      propsData: props,
    });
  };

  const findSelector = () => wrapper.findComponent(GranularNamespaceSelector);
  const search = (term) => findSelector().vm.$emit('search', term);

  const waitForQuery = async () => {
    jest.advanceTimersByTime(DEBOUNCE_DELAY);
    await waitForPromises();
  };

  beforeEach(() => {
    window.gon = { current_user_id: 1 };
    createComponent();
  });

  it('passes the value and the error through to the namespace list', () => {
    createComponent({
      props: { value: [group], error: 'At least one group or project is required.' },
    });

    expect(findSelector().props()).toMatchObject({
      value: [group],
      error: 'At least one group or project is required.',
      searchHint: '',
    });
  });

  it('searches the memberships of the user on mount', async () => {
    await waitForQuery();

    expect(mockQueryHandler).toHaveBeenCalledWith(membershipSearch(''));
  });

  describe('when the term changes', () => {
    it('searches the memberships again, without the full path lookup', async () => {
      await search('acme/widgets');
      await waitForQuery();

      expect(mockQueryHandler).toHaveBeenCalledWith(membershipSearch('acme/widgets'));
    });
  });

  describe('when the term is too short', () => {
    it('skips the query', async () => {
      await search('w');
      await waitForQuery();

      expect(mockQueryHandler).not.toHaveBeenCalledWith(membershipSearch('w'));
    });
  });

  it('offers the groups and projects of the user', async () => {
    await waitForQuery();

    expect(findSelector().props('groups')).toEqual([group]);
    expect(findSelector().props('projects')).toEqual([project]);
  });

  it('re-emits `input` from the namespace list', () => {
    findSelector().vm.$emit('input', [project]);

    expect(wrapper.emitted('input')).toEqual([[[project]]]);
  });

  describe('when the query fails', () => {
    it('shows an alert', async () => {
      const error = new Error('GraphQL error');

      createComponent({ queryHandler: jest.fn().mockRejectedValue(error) });
      await waitForQuery();

      expect(createAlert).toHaveBeenCalledWith({
        message: 'Error loading groups and projects. Please refresh page.',
        captureError: true,
        error,
      });
    });
  });
});

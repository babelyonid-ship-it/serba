import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { createAlert } from '~/alert';
import GranularNamespaceSelector from '~/vue_shared/access_tokens/components/granular_namespace_selector.vue';
import InstanceNamespaceSelector from '~/oauth_application/components/instance_namespace_selector.vue';
import instanceGroupSearchQuery from '~/oauth_application/graphql/instance_group_search.query.graphql';
import instanceProjectSearchQuery from '~/oauth_application/graphql/instance_project_search.query.graphql';
import { DEBOUNCE_DELAY } from '~/vue_shared/components/filtered_search_bar/constants';

Vue.use(VueApollo);

jest.mock('~/alert');

describe('InstanceNamespaceSelector', () => {
  let wrapper;

  const group = {
    id: 'gid://gitlab/Group/1',
    name: 'Acme',
    fullPath: 'acme',
    __typename: 'Group',
  };
  const project = {
    id: 'gid://gitlab/Project/3',
    name: 'Site',
    fullPath: 'other/site',
    __typename: 'Project',
  };

  let groupQueryHandler;
  let projectQueryHandler;

  const createComponent = ({
    groupHandler = groupQueryHandler,
    projectHandler = projectQueryHandler,
    props = {},
  } = {}) => {
    wrapper = shallowMountExtended(InstanceNamespaceSelector, {
      apolloProvider: createMockApollo([
        [instanceGroupSearchQuery, groupHandler],
        [instanceProjectSearchQuery, projectHandler],
      ]),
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
    groupQueryHandler = jest.fn().mockResolvedValue({
      data: { groups: { nodes: [group], __typename: 'GroupConnection' } },
    });
    projectQueryHandler = jest.fn().mockResolvedValue({
      data: { projects: { nodes: [project], __typename: 'ProjectConnection' } },
    });

    createComponent();
  });

  describe('rendering', () => {
    it('titles the namespace list', () => {
      expect(findSelector().props('title')).toBe('Groups and projects');
    });

    describe('with a value and an error', () => {
      beforeEach(() => {
        createComponent({
          props: { value: [group], error: 'At least one group or project is required.' },
        });
      });

      it('passes them through to the namespace list', () => {
        expect(findSelector().props()).toMatchObject({
          value: [group],
          error: 'At least one group or project is required.',
        });
      });
    });
  });

  describe('GraphQL queries', () => {
    it('searches all groups and projects on mount', async () => {
      await waitForQuery();

      expect(groupQueryHandler).toHaveBeenCalledWith({ search: '' });
      expect(projectQueryHandler).toHaveBeenCalledWith({ search: '' });
    });

    describe('when the term changes', () => {
      beforeEach(async () => {
        await search('acm');
        await waitForQuery();
      });

      it('searches again', () => {
        expect(groupQueryHandler).toHaveBeenCalledWith({ search: 'acm' });
        expect(projectQueryHandler).toHaveBeenCalledWith({ search: 'acm' });
      });
    });

    describe('when the term is too short', () => {
      beforeEach(async () => {
        await search('a');
        await waitForQuery();
      });

      it('skips the queries', () => {
        expect(groupQueryHandler).toHaveBeenCalledTimes(1);
        expect(projectQueryHandler).toHaveBeenCalledTimes(1);
        expect(groupQueryHandler).not.toHaveBeenCalledWith({ search: 'a' });
        expect(projectQueryHandler).not.toHaveBeenCalledWith({ search: 'a' });
      });
    });

    it('offers the groups and projects found', async () => {
      await waitForQuery();

      expect(findSelector().props('groups')).toEqual([group]);
      expect(findSelector().props('projects')).toEqual([project]);
    });
  });

  describe('events', () => {
    it('re-emits `input` from the namespace list', () => {
      findSelector().vm.$emit('input', [project]);

      expect(wrapper.emitted('input')).toEqual([[[project]]]);
    });
  });

  describe('error handling', () => {
    describe('when the project search fails', () => {
      const error = new Error('GraphQL error');

      beforeEach(async () => {
        createComponent({ projectHandler: jest.fn().mockRejectedValue(error) });
        await waitForQuery();
      });

      it('shows an alert', () => {
        expect(createAlert).toHaveBeenCalledWith({
          message: 'Error loading groups and projects. Please refresh page.',
          captureError: true,
          error,
        });
      });

      it('still offers the groups found', () => {
        expect(findSelector().props('groups')).toEqual([group]);
      });
    });
  });
});

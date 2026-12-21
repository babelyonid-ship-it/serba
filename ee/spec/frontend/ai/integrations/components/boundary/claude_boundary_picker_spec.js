import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { GlAlert } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import GranularNamespaceSelector from '~/vue_shared/access_tokens/components/granular_namespace_selector.vue';
import { DEBOUNCE_DELAY } from '~/vue_shared/components/filtered_search_bar/constants';
import ClaudeBoundaryPicker from 'ee/ai/integrations/components/boundary/claude_boundary_picker.vue';
import getClaudeBoundarySearchQuery from 'ee/ai/integrations/graphql/boundary/claude_boundary_search.query.graphql';

jest.mock('~/sentry/sentry_browser_wrapper');

Vue.use(VueApollo);

const GROUP_PATH = 'acme';

const subgroup = {
  __typename: 'Group',
  id: 'gid://gitlab/Group/2',
  name: 'Widgets',
  fullPath: 'acme/widgets',
  projectsCount: 10,
  descendantGroupsCount: 1,
};
const project = {
  __typename: 'Project',
  id: 'gid://gitlab/Project/3',
  name: 'Site',
  fullPath: 'acme/widgets/site',
};

const response = (group) => ({ data: { group } });
const hierarchy = ({ groups = [subgroup], projects = [project] } = {}) =>
  response({
    __typename: 'Group',
    id: 'gid://gitlab/Group/1',
    descendantGroups: { __typename: 'GroupConnection', nodes: groups },
    projects: { __typename: 'ProjectConnection', nodes: projects },
  });

const selection = (count) =>
  Array.from({ length: count }, (_, id) => ({
    __typename: 'Project',
    id: `gid://gitlab/Project/${id + 100}`,
    name: `Project ${id}`,
    fullPath: `acme/project-${id}`,
  }));

describe('ClaudeBoundaryPicker', () => {
  let wrapper;
  let searchHandler;
  let mockApollo;

  const createComponent = ({ props = {} } = {}) => {
    searchHandler = jest.fn().mockResolvedValue(hierarchy());
    mockApollo = createControlledMockApollo([[getClaudeBoundarySearchQuery, searchHandler]]);

    wrapper = shallowMountExtended(ClaudeBoundaryPicker, {
      apolloProvider: mockApollo.apolloProvider,
      propsData: { groupFullPath: GROUP_PATH, mode: 'ALLOW', ...props },
    });
  };

  const findSelector = () => wrapper.findComponent(GranularNamespaceSelector);
  const findSearchError = () => wrapper.findComponent(GlAlert);
  const settle = async ({ fail = false } = {}) => {
    jest.advanceTimersByTime(DEBOUNCE_DELAY);
    await waitForPromises();
    await (fail
      ? mockApollo.rejectQuery(getClaudeBoundarySearchQuery, new Error('boom'))
      : mockApollo.resolveQuery(getClaudeBoundarySearchQuery));
  };
  const type = async (term) => {
    findSelector().vm.$emit('search', term);
    await Vue.nextTick();
  };
  const search = async (term, options) => {
    await type(term);
    await settle(options);
  };

  describe.each([
    ['ALLOW', 'Allowed groups and projects'],
    ['DENY', 'Denied groups and projects'],
  ])('in the %s mode', (mode, title) => {
    beforeEach(() => {
      createComponent({ props: { mode } });
    });

    it('names what the list is for', () => {
      expect(findSelector().props('title')).toBe(title);
    });
  });

  describe('once the first results have loaded', () => {
    beforeEach(async () => {
      createComponent();
      await settle();
    });

    it('asks for the groups and projects of the top-level group', () => {
      expect(searchHandler).toHaveBeenCalledTimes(1);
      expect(searchHandler).toHaveBeenCalledWith({ fullPath: GROUP_PATH, search: '' });
    });

    it('offers the subgroups and projects, without the top-level group', () => {
      expect(findSelector().props()).toMatchObject({
        groups: [subgroup],
        projects: [project],
        isLoading: false,
        value: [],
        error: '',
        searchHint: '',
      });
    });

    it('shows no search error', () => {
      expect(findSearchError().exists()).toBe(false);
    });

    it('passes a selection on with the full items', () => {
      findSelector().vm.$emit('input', [subgroup, project]);

      expect(wrapper.emitted('input')).toEqual([[[subgroup, project]]]);
    });

    it.each(['a', 'ab'])('does not search for %j', async (term) => {
      await search(term);

      expect(searchHandler).toHaveBeenCalledTimes(1);
    });

    it('waits for a pause in the typing before it searches', async () => {
      await type('sit');
      jest.advanceTimersByTime(DEBOUNCE_DELAY - 1);
      await waitForPromises();

      expect(searchHandler).toHaveBeenCalledTimes(1);

      jest.advanceTimersByTime(1);
      await waitForPromises();

      expect(searchHandler).toHaveBeenCalledTimes(2);
    });

    describe('after a search that fails', () => {
      beforeEach(() => search('sit', { fail: true }));

      it('offers nothing instead of the results of the search before, and says so', () => {
        expect(findSelector().props()).toMatchObject({
          groups: [],
          projects: [],
          searchHint: 'Could not load groups and projects. Try again.',
        });
        expect(findSearchError().exists()).toBe(true);
      });
    });

    describe('after a search of three characters', () => {
      beforeEach(async () => {
        searchHandler.mockResolvedValue(hierarchy({ groups: [], projects: [project] }));
        await search('sit');
      });

      it('asks for the matching groups and projects', () => {
        expect(searchHandler).toHaveBeenLastCalledWith({ fullPath: GROUP_PATH, search: 'sit' });
      });

      it('offers only what the search returned', () => {
        expect(findSelector().props()).toMatchObject({ groups: [], projects: [project] });
      });
    });
  });

  describe('while results load', () => {
    beforeEach(async () => {
      createComponent();
      jest.advanceTimersByTime(DEBOUNCE_DELAY);
      await waitForPromises();
    });

    it('shows the selector as loading', () => {
      expect(findSelector().props('isLoading')).toBe(true);
    });
  });

  describe('with a selection and an error from the form', () => {
    beforeEach(() => {
      createComponent({ props: { value: [subgroup], error: 'Select at least one.' } });
    });

    it('passes both to the selector', () => {
      expect(findSelector().props()).toMatchObject({
        value: [subgroup],
        error: 'Select at least one.',
      });
    });
  });

  describe('with results loaded and then a search for which the group cannot be read', () => {
    beforeEach(async () => {
      createComponent();
      await settle();
      searchHandler.mockResolvedValue(response(null));
      await search('widgets');
    });

    it('offers nothing, without an error', () => {
      expect(findSelector().props()).toMatchObject({ groups: [], projects: [] });
      expect(findSearchError().exists()).toBe(false);
    });
  });

  describe('when the search fails', () => {
    beforeEach(async () => {
      createComponent();
      await settle({ fail: true });
    });

    it('says so under the picker with our own text', () => {
      expect(findSearchError().text()).toBe('Could not load groups and projects. Try again.');
      expect(findSearchError().props()).toMatchObject({ variant: 'danger', dismissible: false });
      expect(wrapper.text()).not.toContain('boom');
    });

    it('reports the error once', () => {
      expect(Sentry.captureException).toHaveBeenCalledTimes(1);
    });

    describe('and a later search works', () => {
      beforeEach(async () => {
        searchHandler.mockResolvedValue(hierarchy());
        await search('widgets');
      });

      it('removes the message and offers the results', () => {
        expect(findSearchError().exists()).toBe(false);
        expect(findSelector().props('groups')).toEqual([subgroup]);
      });
    });
  });

  describe('with one fewer selected than the limit', () => {
    const value = selection(99);

    beforeEach(() => {
      createComponent({ props: { value } });
    });

    it('shows no limit hint', () => {
      expect(findSelector().props('searchHint')).toBe('');
    });

    it('accepts one more', () => {
      findSelector().vm.$emit('input', [...value, subgroup]);

      expect(wrapper.emitted('input')).toEqual([[[...value, subgroup]]]);
    });
  });

  describe('with as many selected as the limit', () => {
    const value = selection(100);

    beforeEach(() => {
      createComponent({ props: { value } });
    });

    it('says how many can be selected', () => {
      expect(findSelector().props('searchHint')).toBe(
        'You can select up to 100 groups and projects.',
      );
    });

    it('ignores one more', () => {
      findSelector().vm.$emit('input', [...value, subgroup]);

      expect(wrapper.emitted('input')).toBeUndefined();
    });

    it('still lets one be removed', () => {
      findSelector().vm.$emit('input', value.slice(1));

      expect(wrapper.emitted('input')).toEqual([[value.slice(1)]]);
    });
  });

  describe('with more selected than the limit', () => {
    const value = selection(102);

    beforeEach(() => {
      createComponent({ props: { value } });
    });

    it('still lets one be removed', () => {
      findSelector().vm.$emit('input', value.slice(1));

      expect(wrapper.emitted('input')).toEqual([[value.slice(1)]]);
    });
  });
});

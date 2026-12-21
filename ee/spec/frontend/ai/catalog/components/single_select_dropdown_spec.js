import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { omit } from 'lodash-es';
import { GlBadge, GlCollapsibleListbox } from '@gitlab/ui';
import { mount, shallowMount } from '@vue/test-utils';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import getProjects from '~/graphql_shared/queries/get_users_projects.query.graphql';
import SingleSelectDropdown from 'ee/ai/catalog/components/single_select_dropdown.vue';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { PAGE_SIZE } from 'ee/ai/catalog/constants';
import {
  mockPageInfo,
  mockProjects,
  mockProjectsResponse,
  mockNextPageProjectsResponse,
  mockEmptyProjectsResponse,
} from '../mock_data';

jest.mock('~/sentry/sentry_browser_wrapper');

Vue.use(VueApollo);

// This spec drives the dropdown with the generic `getProjects` query, which selects
// fewer fields than the shared fixture carries, so Apollo strips the rest.
const mockQueryProjects = mockProjects.map((project) => omit(project, ['webPath', 'webUrl']));

describe('SingleSelectDropdown', () => {
  let wrapper;
  let mockApollo;

  const defaultProps = {
    id: 'test-dropdown',
    query: getProjects,
    queryVariables: {
      sort: 'similarity',
    },
    dataKey: 'projects',
    placeholderText: 'Select an item',
    itemTextFn: (item) => item?.nameWithNamespace,
    itemLabelFn: (item) => item?.name,
    itemSubLabelFn: (item) => item?.nameWithNamespace,
  };

  const mockQueryHandler = jest.fn().mockResolvedValue(mockProjectsResponse);

  const createComponent = ({ props = {} } = {}) => {
    mockApollo = createMockApollo([[getProjects, mockQueryHandler]]);

    wrapper = shallowMount(SingleSelectDropdown, {
      apolloProvider: mockApollo,
      propsData: {
        ...defaultProps,
        ...props,
      },
    });
  };

  const findListbox = () => wrapper.findComponent(GlCollapsibleListbox);

  beforeEach(() => {
    createComponent();
  });

  describe('component rendering', () => {
    it('renders listbox with correct props', () => {
      expect(findListbox().props()).toMatchObject({
        toggleId: 'test-dropdown',
        toggleText: 'Select an item',
        state: true,
        headerText: 'Select an item',
        loading: true,
        searchable: false,
        block: true,
        fluidWidth: true,
        isCheckCentered: true,
        disabled: false,
      });
    });

    describe('when isValid is false', () => {
      beforeEach(() => {
        createComponent({ props: { isValid: false } });
      });

      it('applies validation state', () => {
        expect(findListbox().props('state')).toBe(false);
      });
    });

    it('passes disabled prop to listbox', () => {
      createComponent({ props: { disabled: true } });

      expect(findListbox().props('disabled')).toBe(true);
    });

    it('passes searchable prop to listbox', () => {
      createComponent({ props: { searchable: true } });

      expect(findListbox().props('searchable')).toBe(true);
    });
  });

  describe('Apollo query', () => {
    it('calls query with correct variables', () => {
      expect(mockQueryHandler).toHaveBeenCalledWith({
        search: '',
        after: '',
        first: PAGE_SIZE,
        sort: 'similarity',
        // default fields on the getProjects query
        membership: true,
        searchNamespaces: false,
      });
    });

    describe('when request succeeds', () => {
      beforeEach(async () => {
        await waitForPromises();
      });

      it('updates items list', () => {
        const expectedItems = mockQueryProjects.map((item) => ({
          ...item,
          text: item.nameWithNamespace,
          value: String(item.id),
          disabled: false,
        }));

        expect(findListbox().props('items')).toEqual(expectedItems);
      });

      it('sets loading state to false after query completes', () => {
        expect(findListbox().props('loading')).toBe(false);
      });

      describe('when value is provided', () => {
        beforeEach(async () => {
          createComponent({ props: { value: mockProjects[0].id } });
          await waitForPromises();
        });

        it('shows selected item text', () => {
          expect(findListbox().props('toggleText')).toBe(mockProjects[0].nameWithNamespace);
        });
      });
    });

    describe('when request fails', () => {
      it('handles query error and emits error event', async () => {
        mockQueryHandler.mockRejectedValue(new Error('GraphQL error'));

        createComponent();
        await waitForPromises();

        expect(wrapper.emitted('error')).toHaveLength(1);
      });
    });

    describe('when response is empty', () => {
      beforeEach(async () => {
        mockQueryHandler.mockResolvedValue(mockEmptyProjectsResponse);
        createComponent();
        await waitForPromises();
      });

      it('handles empty response', () => {
        expect(findListbox().props('items')).toEqual([]);
      });

      it('shows correct no results text', () => {
        expect(findListbox().props('noResultsText')).toBe('No results found');
      });
    });
  });

  describe('search functionality', () => {
    const searchAndWait = async (query) => {
      findListbox().vm.$emit('search', query);
      jest.advanceTimersByTime(250); // DEFAULT_DEBOUNCE_AND_THROTTLE_MS
      await waitForPromises();
    };

    beforeEach(async () => {
      await waitForPromises();
    });

    describe('when searching', () => {
      beforeEach(async () => {
        await searchAndWait('test query');
      });

      it('updates search query', () => {
        expect(mockQueryHandler).toHaveBeenCalledWith(
          expect.objectContaining({
            search: 'test query',
          }),
        );
      });
    });

    it('shows searching state during search', async () => {
      // Mock a pending query
      mockQueryHandler.mockReturnValue(new Promise(() => {}));

      await searchAndWait('test');

      expect(findListbox().props('searching')).toBe(true);
    });

    it('shows appropriate no results text for short queries', async () => {
      await searchAndWait('te');

      expect(findListbox().props('noResultsText')).toBe(
        'Enter at least three characters to search',
      );
    });

    it('shows default no results text for empty results', async () => {
      mockQueryHandler.mockResolvedValue(mockEmptyProjectsResponse);

      await searchAndWait('test query');

      expect(findListbox().props('noResultsText')).toBe('No results found');
    });
  });

  describe('infinite scrolling', () => {
    beforeEach(async () => {
      mockQueryHandler.mockClear();
      mockQueryHandler
        .mockResolvedValueOnce(mockProjectsResponse)
        .mockResolvedValueOnce(mockNextPageProjectsResponse);

      createComponent();
      await waitForPromises();
    });

    describe('when there are more pages', () => {
      it('enables infinite scroll', () => {
        expect(findListbox().props('infiniteScroll')).toBe(true);
      });
    });

    describe('when bottom is reached', () => {
      beforeEach(async () => {
        findListbox().vm.$emit('bottom-reached');
        await waitForPromises();
      });

      it('fetches next page', () => {
        expect(mockQueryHandler).toHaveBeenCalledWith(
          expect.objectContaining({
            after: mockPageInfo.endCursor,
          }),
        );
      });
    });
  });

  describe('item selection', () => {
    beforeEach(async () => {
      mockQueryHandler.mockResolvedValue(mockProjectsResponse);

      createComponent();
      await waitForPromises();
    });

    describe('when item is selected', () => {
      beforeEach(() => {
        findListbox().vm.$emit('select', mockProjects[1].id);
      });

      it('emits input event', () => {
        expect(wrapper.emitted('input')).toEqual([[mockQueryProjects[1]]]);
      });
    });

    describe('when the selected id is not in the rendered list', () => {
      beforeEach(() => {
        findListbox().vm.$emit('select', 'gid://gitlab/Project/does-not-exist');
      });

      it('does not emit input', () => {
        expect(wrapper.emitted('input')).toBeUndefined();
      });
    });
  });

  describe('per-item disabled state', () => {
    const itemDisabledFn = (item) => item?.id === mockProjects[1].id;

    beforeEach(async () => {
      mockQueryHandler.mockResolvedValue(mockProjectsResponse);
      createComponent({ props: { itemDisabledFn } });
      await waitForPromises();
    });

    it('marks matching items as disabled in the listbox item list', () => {
      const items = findListbox().props('items');

      expect(items).toHaveLength(2);
      expect(items[0].disabled).toBe(false);
      expect(items[1].disabled).toBe(true);
    });

    describe('when a disabled item is selected', () => {
      beforeEach(() => {
        findListbox().vm.$emit('select', mockProjects[1].id);
      });

      it('does not emit input', () => {
        expect(wrapper.emitted('input')).toBeUndefined();
      });
    });

    describe('when a non-disabled item is selected', () => {
      beforeEach(() => {
        findListbox().vm.$emit('select', mockProjects[0].id);
      });

      it('still emits input', () => {
        expect(wrapper.emitted('input')).toEqual([[mockQueryProjects[0]]]);
      });
    });
  });

  describe('per-item trailing label', () => {
    const itemTrailingLabelFn = (item) =>
      item?.id === mockProjects[1].id ? 'Already enabled' : null;

    const findBadges = () => wrapper.findAllComponents(GlBadge);

    const mountWithSlot = async (extraProps = {}) => {
      mockQueryHandler.mockResolvedValue(mockProjectsResponse);
      mockApollo = createMockApollo([[getProjects, mockQueryHandler]]);
      wrapper = mount(SingleSelectDropdown, {
        apolloProvider: mockApollo,
        propsData: { ...defaultProps, itemTrailingLabelFn, ...extraProps },
      });
      await waitForPromises();
    };

    it('renders a GlBadge only for rows where the fn returns a string', async () => {
      await mountWithSlot();

      const badges = findBadges();

      // mockProjects has 2 entries; only the second returns a string.
      expect(badges).toHaveLength(1);
      expect(badges.at(0).text()).toBe('Already enabled');
    });

    it('uses the "neutral" variant for the badge', async () => {
      await mountWithSlot();

      expect(findBadges().at(0).props('variant')).toBe('neutral');
    });
  });

  describe('when query fails', () => {
    it('reports error to Sentry', async () => {
      const error = new Error('GraphQL error');
      mockQueryHandler.mockRejectedValue(error);
      createComponent();
      await waitForPromises();

      expect(Sentry.captureException).toHaveBeenCalledWith(error);
    });
  });

  describe('when pagination fails', () => {
    it('reports error to Sentry', async () => {
      const error = new Error('fetchMore error');
      mockQueryHandler.mockResolvedValueOnce(mockProjectsResponse).mockRejectedValueOnce(error);
      createComponent();
      await waitForPromises();

      findListbox().vm.$emit('bottom-reached');
      await waitForPromises();

      expect(Sentry.captureException).toHaveBeenCalledWith(error);
    });
  });
});

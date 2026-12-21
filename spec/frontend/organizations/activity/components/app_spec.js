import { GlEmptyState, GlKeysetPagination, GlLoadingIcon, GlFilteredSearchToken } from '@gitlab/ui';
import AxiosMockAdapter from 'axios-mock-adapter';
import { HTTP_STATUS_OK } from '@gitlab/frontend-utils';
import events from 'test_fixtures/controller/users/activity.json';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { DEFAULT_PER_PAGE } from '~/api';
import axios from '~/lib/utils/axios_utils';
import OrganizationsActivityApp from '~/organizations/activity/components/app.vue';
import {
  CONTRIBUTION_TYPE_FILTER_TYPE,
  RECENT_SEARCHES_STORAGE_KEY,
  FILTERED_SEARCH_NAMESPACE,
} from '~/organizations/activity/filters';
import { OPERATORS_IS } from '~/vue_shared/components/filtered_search_bar/constants';
import FilteredSearchBar from '~/vue_shared/components/filtered_search_bar/filtered_search_bar_root.vue';
import ContributionEvents from '~/contribution_events/components/contribution_events.vue';
import { createAlert } from '~/alert';
import waitForPromises from 'helpers/wait_for_promises';
import {
  MOCK_ALL_EVENT,
  MOCK_EVENT_TYPES,
  MOCK_SELECTED_CONTRIBUTION_TYPE,
  MOCK_CONTRIBUTION_TYPE_VALUE,
} from '../mock_data';

jest.mock('~/alert');

const defaultProps = {
  organizationActivityPath: '/o/default/-/activity.json',
  organizationActivityEventTypes: MOCK_EVENT_TYPES,
  organizationActivityAllEvent: MOCK_ALL_EVENT,
};

describe('OrganizationsActivityApp', () => {
  let wrapper;
  let axiosMock;

  const createComponent = () => {
    wrapper = shallowMountExtended(OrganizationsActivityApp, {
      propsData: defaultProps,
    });
  };

  beforeEach(() => {
    axiosMock = new AxiosMockAdapter(axios);
  });

  afterEach(() => {
    axiosMock.restore();
  });

  const findGlLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);
  const findGlEmptyState = () => wrapper.findComponent(GlEmptyState);
  const findGlKeysetPagination = () => wrapper.findComponent(GlKeysetPagination);
  const findContributionEvents = () => wrapper.findComponent(ContributionEvents);
  const findFilteredSearchBar = () => wrapper.findComponent(FilteredSearchBar);

  describe('mounted', () => {
    beforeEach(() => {
      jest.spyOn(axios, 'get');

      createComponent();
    });

    it('calls API with correct params', () => {
      expect(axios.get).toHaveBeenCalledWith(defaultProps.organizationActivityPath, {
        params: {
          offset: 0,
          limit: DEFAULT_PER_PAGE,
          event_filter: MOCK_ALL_EVENT,
        },
      });
    });
  });

  describe('events', () => {
    beforeEach(async () => {
      axiosMock
        .onGet(defaultProps.organizationActivityPath)
        .reply(HTTP_STATUS_OK, { events, has_next_page: true });
      jest.spyOn(axios, 'get');

      createComponent();
      await waitForPromises();

      axios.get.mockClear();
    });

    describe('when next page is fetched', () => {
      beforeEach(() => {
        findGlKeysetPagination().vm.$emit('next');
      });

      it('calls API with correct params', async () => {
        expect(axios.get).toHaveBeenCalledWith(defaultProps.organizationActivityPath, {
          params: {
            offset: DEFAULT_PER_PAGE,
            limit: DEFAULT_PER_PAGE,
            event_filter: MOCK_ALL_EVENT,
          },
        });

        await waitForPromises();
        expect(findGlKeysetPagination().props()).toMatchObject({
          hasNextPage: true,
          hasPreviousPage: true,
        });
      });
    });

    describe('when previous page is fetched', () => {
      beforeEach(async () => {
        // First go to page 2
        findGlKeysetPagination().vm.$emit('next');
        await waitForPromises();
        axios.get.mockClear();

        // Then go back to page 1
        findGlKeysetPagination().vm.$emit('prev');
      });

      it('calls API with correct params', async () => {
        expect(axios.get).toHaveBeenCalledWith(defaultProps.organizationActivityPath, {
          params: {
            offset: 0,
            limit: DEFAULT_PER_PAGE,
            event_filter: MOCK_ALL_EVENT,
          },
        });

        await waitForPromises();
        expect(findGlKeysetPagination().props()).toMatchObject({
          hasNextPage: true,
          hasPreviousPage: false,
        });
      });
    });

    describe('when filter is updated with empty value', () => {
      beforeEach(() => {
        findFilteredSearchBar().vm.$emit('on-filter', []);
      });

      it('calls API with event_filter: all', () => {
        expect(axios.get).toHaveBeenCalledWith(defaultProps.organizationActivityPath, {
          params: {
            offset: 0,
            limit: DEFAULT_PER_PAGE,
            event_filter: MOCK_ALL_EVENT,
          },
        });
      });
    });

    describe(`when filter is updated with ${MOCK_SELECTED_CONTRIBUTION_TYPE.type}: ${MOCK_CONTRIBUTION_TYPE_VALUE.data}`, () => {
      beforeEach(() => {
        findFilteredSearchBar().vm.$emit('on-filter', [MOCK_SELECTED_CONTRIBUTION_TYPE]);
      });

      it(`calls API with event_filter: ${MOCK_CONTRIBUTION_TYPE_VALUE.data}`, () => {
        expect(axios.get).toHaveBeenCalledWith(defaultProps.organizationActivityPath, {
          params: {
            offset: 0,
            limit: DEFAULT_PER_PAGE,
            event_filter: MOCK_CONTRIBUTION_TYPE_VALUE.data,
          },
        });
      });
    });
  });

  describe('filtered search', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders with correct params and available tokens', () => {
      const expectedTokens = [
        {
          title: 'Contribution type',
          icon: 'comparison',
          type: CONTRIBUTION_TYPE_FILTER_TYPE,
          unique: true,
          token: GlFilteredSearchToken,
          operators: OPERATORS_IS,
          options: MOCK_EVENT_TYPES,
        },
      ];

      expect(findFilteredSearchBar().props('recentSearchesStorageKey')).toBe(
        RECENT_SEARCHES_STORAGE_KEY,
      );
      expect(findFilteredSearchBar().props('namespace')).toBe(FILTERED_SEARCH_NAMESPACE);
      expect(findFilteredSearchBar().props('tokens')).toStrictEqual(expectedTokens);
    });
  });

  describe('when activity API request is loading', () => {
    beforeEach(() => {
      axiosMock
        .onGet(defaultProps.organizationActivityPath)
        .reply(HTTP_STATUS_OK, { events, has_next_page: false });

      createComponent();
    });

    it('renders loading icon', () => {
      expect(findGlLoadingIcon().exists()).toBe(true);
    });

    it('renders filtered search bar', () => {
      expect(findFilteredSearchBar().exists()).toBe(true);
    });

    it('does not render pagination', () => {
      expect(findGlKeysetPagination().exists()).toBe(false);
    });

    it('does not render empty state', () => {
      expect(findGlEmptyState().exists()).toBe(false);
    });
  });

  describe('when activity API request is successful and returns 0 events', () => {
    beforeEach(async () => {
      axiosMock
        .onGet(defaultProps.organizationActivityPath)
        .reply(HTTP_STATUS_OK, { events: [], has_next_page: false });

      createComponent();
      await waitForPromises();
    });

    it('does not render loading icon', () => {
      expect(findGlLoadingIcon().exists()).toBe(false);
    });

    it('renders filtered search bar', () => {
      expect(findFilteredSearchBar().exists()).toBe(true);
    });

    it('does not render pagination', () => {
      expect(findGlKeysetPagination().exists()).toBe(false);
    });

    it('renders empty state', () => {
      expect(findGlEmptyState().exists()).toBe(true);
    });
  });

  describe('when activity API request is successful and returns events', () => {
    beforeEach(async () => {
      axiosMock
        .onGet(defaultProps.organizationActivityPath)
        .reply(HTTP_STATUS_OK, { events, has_next_page: false });

      createComponent();
      await waitForPromises();
    });

    it('does not render loading icon', () => {
      expect(findGlLoadingIcon().exists()).toBe(false);
    });

    it('renders filtered search bar', () => {
      expect(findFilteredSearchBar().exists()).toBe(true);
    });

    it('renders pagination', () => {
      expect(findGlKeysetPagination().exists()).toBe(true);
    });

    it('does not render empty state', () => {
      expect(findGlEmptyState().exists()).toBe(false);
    });

    it('renders Contribution Events', () => {
      expect(findContributionEvents().exists()).toBe(true);
      expect(findContributionEvents().props('events')).toStrictEqual(events);
    });
  });

  describe('when activity API request is not successful', () => {
    beforeEach(async () => {
      axiosMock.onGet(defaultProps.organizationActivityPath).networkError();

      createComponent();
      await waitForPromises();
    });

    it('calls createAlert', () => {
      expect(createAlert).toHaveBeenCalledWith({
        message: 'An error occurred loading the activity. Please refresh the page to try again.',
        error: new Error('Network Error'),
        captureError: true,
      });
    });
  });
});

import { GlDisclosureDropdown, GlDisclosureDropdownItem } from '@gitlab/ui';
import { mount } from '@vue/test-utils';
import Vue, { nextTick } from 'vue';
import AxiosMockAdapter from 'axios-mock-adapter';
import { PiniaVuePlugin } from 'pinia';
import { createTestingPinia } from '@pinia/testing';
import { HTTP_STATUS_OK } from '@gitlab/frontend-utils';
import { TEST_HOST } from 'helpers/test_constants';
import createEventHub from '~/helpers/event_hub_factory';
import * as urlUtility from '~/lib/utils/url_utility';
import axios from '~/lib/utils/axios_utils';
import DiscussionFilter from '~/notes/components/discussion_filter.vue';
import LocalStorageSync from '~/vue_shared/components/local_storage_sync.vue';
import Tracking from '~/tracking';
import {
  DISCUSSION_FILTERS_DEFAULT_VALUE,
  DISCUSSION_FILTER_TYPES,
  ASC,
  DESC,
} from '~/notes/constants';

import { useNotes } from '~/notes/store/legacy_notes';
import { useDiscussions } from '~/notes/store/discussions';
import { globalAccessorPlugin } from '~/pinia/plugins';
import { useLegacyDiffs } from '~/diffs/stores/legacy_diffs';
import { discussionFiltersMock, discussionMock } from '../mock_data';

Vue.use(PiniaVuePlugin);

const DISCUSSION_PATH = `${TEST_HOST}/example`;

describe('DiscussionFilter component', () => {
  let wrapper;
  let pinia;
  let eventHub;
  let mock;

  const findFilter = (filterType) =>
    wrapper.findComponent(`.gl-new-dropdown-item[data-filter-type="${filterType}"]`);
  const findGlDisclosureDropdownItem = () => wrapper.findComponent(GlDisclosureDropdownItem);

  const findLocalStorageSync = () => wrapper.findComponent(LocalStorageSync);

  const mountComponent = ({ propsData = {} } = {}) => {
    const discussions = [
      {
        ...discussionMock,
        id: discussionMock.id,
        notes: [{ ...discussionMock.notes[0], resolvable: true, resolved: true }],
      },
    ];

    useNotes().notesData.discussionsPath = DISCUSSION_PATH;

    useDiscussions().discussions = discussions;

    wrapper = mount(DiscussionFilter, {
      global: { plugins: [pinia] },
      propsData: {
        filters: discussionFiltersMock,
        selectedValue: DISCUSSION_FILTERS_DEFAULT_VALUE,
        ...propsData,
      },
    });
  };

  beforeEach(() => {
    pinia = createTestingPinia({ plugins: [globalAccessorPlugin], stubActions: false });
    useLegacyDiffs();
    useNotes();
    mock = new AxiosMockAdapter(axios);

    // We are mocking the discussions retrieval,
    // as it doesn't matter for our tests here
    mock.onGet(DISCUSSION_PATH).reply(HTTP_STATUS_OK, '');
    window.mrTabs = undefined;
    jest.spyOn(Tracking, 'event');
  });

  afterEach(() => {
    mock.restore();
  });

  describe('default', () => {
    beforeEach(() => {
      mountComponent();
    });

    it('has local storage sync with the correct props', () => {
      expect(findLocalStorageSync().props('asString')).toBe(true);
    });

    describe('when update is emitted', () => {
      it('calls setDiscussionSortDirection', () => {
        findLocalStorageSync().vm.$emit('input', ASC);

        expect(useNotes().setDiscussionSortDirection).toHaveBeenCalledWith({ direction: ASC });
      });
    });
  });

  describe('when asc', () => {
    beforeEach(() => {
      mountComponent();
    });

    describe('when the dropdown is clicked', () => {
      it('calls the right actions', () => {
        wrapper.findComponent('.js-newest-first').vm.$emit('action');

        expect(useNotes().setDiscussionSortDirection).toHaveBeenCalledWith({
          direction: DESC,
        });
        expect(Tracking.event).toHaveBeenCalledWith(undefined, 'change_discussion_sort_direction', {
          property: DESC,
        });
      });
    });
  });

  describe('when desc', () => {
    beforeEach(() => {
      mountComponent();
      useNotes().discussionSortOrder = DESC;
    });

    describe('when the dropdown item is clicked', () => {
      it('calls the right actions', () => {
        wrapper.findComponent('.js-oldest-first').vm.$emit('action');

        expect(useNotes().setDiscussionSortDirection).toHaveBeenCalledWith({
          direction: ASC,
        });
        expect(Tracking.event).toHaveBeenCalledWith(undefined, 'change_discussion_sort_direction', {
          property: ASC,
        });
      });

      it('sets is-selected to true on the active button in the dropdown', () => {
        expect(findGlDisclosureDropdownItem().attributes('is-selected')).toBe('true');
      });
    });
  });

  describe('discussion filter functionality', () => {
    beforeEach(() => {
      mountComponent();
    });

    it('renders the all filters', () => {
      expect(wrapper.findAll('.discussion-filter-container .gl-new-dropdown-item')).toHaveLength(
        discussionFiltersMock.length,
      );
    });

    it('renders the default selected item', () => {
      expect(wrapper.find('.discussion-filter-container .gl-new-dropdown-item').text().trim()).toBe(
        discussionFiltersMock[0].title,
      );
    });

    describe('when discussions are loading', () => {
      beforeEach(() => {
        useNotes().isLoading = true;
      });

      it('disables the dropdown', () => {
        expect(wrapper.findComponent(GlDisclosureDropdown).props('disabled')).toBe(true);
      });
    });

    it('updates to the selected item', () => {
      const filterItem = findFilter(DISCUSSION_FILTER_TYPES.ALL);

      filterItem.vm.$emit('action');

      expect(filterItem.text().trim()).toBe('Show all activity');
    });

    describe('when the current filter is selected again', () => {
      it('does not fetch discussions', () => {
        findFilter(DISCUSSION_FILTER_TYPES.ALL).vm.$emit('action');

        expect(useNotes().filterDiscussion).not.toHaveBeenCalled();
      });
    });

    it('disables timeline view if it was enabled', () => {
      useNotes().isTimelineEnabled = true;

      findFilter(DISCUSSION_FILTER_TYPES.HISTORY).vm.$emit('action');

      expect(useNotes().isTimelineEnabled).toBe(false);
    });

    describe('when "Show history only" filter is applied', () => {
      it('disables commenting', () => {
        findFilter(DISCUSSION_FILTER_TYPES.HISTORY).vm.$emit('action');

        expect(useNotes().commentsDisabled).toBe(true);
      });
    });

    describe('when "Show history only" filter is not applied', () => {
      it('enables commenting', () => {
        findFilter(DISCUSSION_FILTER_TYPES.ALL).vm.$emit('action');

        expect(useNotes().commentsDisabled).toBe(false);
      });
    });
  });

  describe('Merge request tabs', () => {
    eventHub = createEventHub();

    beforeEach(() => {
      window.mrTabs = {
        eventHub,
        currentTab: 'show',
      };

      mountComponent();
    });

    afterEach(() => {
      window.mrTabs = undefined;
    });

    describe('when another merge request tab is active', () => {
      it('does not render', async () => {
        eventHub.$emit('MergeRequestTabChange', 'commit');

        await nextTick();
        expect(wrapper.find('*').exists()).toBe(false);
      });
    });
  });

  describe('URL with Links to notes', () => {
    const findGlDisclosureDropdownItems = () => wrapper.findAllComponents(GlDisclosureDropdownItem);

    afterEach(() => {
      window.location.hash = '';
    });

    describe('when the current filter is "Show all activity"', () => {
      let filtered;

      beforeEach(async () => {
        window.location.hash = `note_${discussionMock.notes[0].id}`;
        mountComponent();
        await nextTick();
        filtered = findGlDisclosureDropdownItems().filter((el) => el.classes('is-active'));
      });

      it('does not update the filter', () => {
        expect(filtered).toHaveLength(1);
        expect(filtered.at(0).text()).toBe(discussionFiltersMock[0].title);
      });
    });

    describe('when the URL hash is not a note link', () => {
      let filtered;

      beforeEach(async () => {
        window.location.hash = `testing123`;
        mountComponent();
        await nextTick();
        filtered = findGlDisclosureDropdownItems().filter((el) => el.classes('is-active'));
      });

      it('keeps the default filter', () => {
        expect(filtered).toHaveLength(1);
        expect(filtered.at(0).text()).toBe(discussionFiltersMock[0].title);
      });
    });

    describe('when there is no hash', () => {
      beforeEach(async () => {
        mountComponent();
        await nextTick();
      });

      it('does not fetch discussions', () => {
        expect(useNotes().filterDiscussion).not.toHaveBeenCalled();
      });
    });

    describe('selected value is not default state', () => {
      beforeEach(() => {
        mountComponent({
          propsData: { selectedValue: 2 },
        });
      });
      describe('when there is hash', () => {
        beforeEach(async () => {
          jest.spyOn(urlUtility, 'getLocationHash').mockReturnValueOnce('note_123');
          window.dispatchEvent(new Event('hashchange'));
          await nextTick();
        });

        it('fetch discussions', () => {
          expect(useNotes().filterDiscussion).toHaveBeenCalledWith({
            filter: 0,
            path: 'http://test.host/example',
            persistFilter: false,
          });
        });
      });
    });
  });
});

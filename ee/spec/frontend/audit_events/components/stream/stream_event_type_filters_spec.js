import { GlCollapsibleListbox } from '@gitlab/ui';
import fuzzaldrinPlus from 'fuzzaldrin-plus';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import StreamEventTypeFilters from 'ee/audit_events/components/stream/stream_event_type_filters.vue';
import { AUDIT_STREAMS_FILTERING } from 'ee/audit_events/constants';
import { mockExternalDestinations, mockAuditEventDefinitions } from '../../mock_data';

const EXPECTED_ITEMS = [
  {
    text: 'Selected',
    options: [
      { text: 'Add gpg key', value: 'add_gpg_key' },
      { text: 'User created', value: 'user_created' },
    ],
  },
  { text: 'User management', options: [{ text: 'User blocked', value: 'user_blocked' }] },
  {
    text: 'Compliance management',
    options: [{ text: 'Project unarchived', value: 'project_unarchived' }],
  },
];

describe('StreamEventTypeFilters', () => {
  let wrapper;

  const createComponent = (props) => {
    wrapper = shallowMountExtended(StreamEventTypeFilters, {
      propsData: {
        value: mockExternalDestinations[1].eventTypeFilters,
        ...props,
      },
      provide: {
        auditEventDefinitions: mockAuditEventDefinitions,
      },
    });
  };

  const findCollapsibleListbox = () => wrapper.findComponent(GlCollapsibleListbox);
  const findSelectionCount = () => wrapper.findByTestId('event-type-filter-selection-count');

  beforeEach(() => {
    createComponent();
  });

  it('renders correctly', () => {
    expect(findCollapsibleListbox().props()).toMatchObject({
      items: EXPECTED_ITEMS,
      selected: mockExternalDestinations[1].eventTypeFilters,
      showSelectAllButtonLabel: AUDIT_STREAMS_FILTERING.SELECT_ALL,
      resetButtonLabel: AUDIT_STREAMS_FILTERING.UNSELECT_ALL,
      headerText: AUDIT_STREAMS_FILTERING.SELECT_EVENTS,
      noResultsText: 'No results found',
      searchPlaceholder: 'Search',
      multiple: true,
      searchable: true,
      toggleClass: 'gl-max-w-full',
    });
    expect(findCollapsibleListbox().classes('gl-max-w-full')).toBe(true);
  });

  describe('toggleText', () => {
    describe('when no events are selected', () => {
      beforeEach(() => {
        createComponent({ value: [] });
      });

      it('displays a placeholder', () => {
        expect(findCollapsibleListbox().props('toggleText')).toBe(
          AUDIT_STREAMS_FILTERING.SELECT_EVENTS,
        );
      });
    });

    describe('when 1 event is selected', () => {
      beforeEach(() => {
        createComponent({ value: ['add_gpg_key'] });
      });

      it('displays a humanized event name', () => {
        expect(findCollapsibleListbox().props('toggleText')).toBe('Add gpg key');
      });
    });

    describe('when 3 events are selected', () => {
      beforeEach(() => {
        createComponent({
          value: ['add_gpg_key', 'user_created', 'user_blocked'],
        });
      });

      it('displays a comma-separated list of humanized event names', () => {
        expect(findCollapsibleListbox().props('toggleText')).toBe(
          'Add gpg key, User created, User blocked',
        );
      });
    });

    describe('when 4 events are selected', () => {
      beforeEach(() => {
        createComponent({
          value: ['add_gpg_key', 'user_created', 'user_blocked', 'project_unarchived'],
        });
      });

      it('appends "+1 more"', () => {
        expect(findCollapsibleListbox().props('toggleText')).toBe(
          'Add gpg key, User created, User blocked +1 more',
        );
      });
    });
  });

  describe('events', () => {
    describe('when selecting event', () => {
      beforeEach(() => {
        findCollapsibleListbox().vm.$emit('select', mockExternalDestinations[1].eventTypeFilters);
      });

      it('emits `input` event', () => {
        expect(wrapper.emitted('input')).toStrictEqual([
          [mockExternalDestinations[1].eventTypeFilters],
        ]);
      });
    });

    describe('when unselecting all', () => {
      beforeEach(() => {
        findCollapsibleListbox().vm.$emit('reset');
      });

      it('emits `input` with empty array', () => {
        expect(wrapper.emitted('input')).toEqual([[[]]]);
      });
    });

    describe('when selecting all', () => {
      beforeEach(() => {
        findCollapsibleListbox().vm.$emit('select-all');
      });

      it('emits `input` with all events', () => {
        expect(wrapper.emitted('input')).toEqual([
          [mockAuditEventDefinitions.map((definition) => definition.event_name)],
        ]);
      });
    });
  });

  describe('search', () => {
    beforeEach(() => {
      jest.spyOn(fuzzaldrinPlus, 'filter');
    });

    it('does not filter items if searchTerm is empty string', async () => {
      await findCollapsibleListbox().vm.$emit('search', '');

      expect(fuzzaldrinPlus.filter).not.toHaveBeenCalled();
      expect(findCollapsibleListbox().props('items')).toMatchObject(EXPECTED_ITEMS);
    });

    describe('when searching with a fuzzy term', () => {
      let expected;

      beforeEach(async () => {
        await findCollapsibleListbox().vm.$emit('search', 'usr');

        expected = [
          {
            text: 'Selected',
            options: [{ text: 'User created', value: 'user_created' }],
          },
          {
            text: 'User management',
            options: [{ text: 'User blocked', value: 'user_blocked' }],
          },
        ];
      });

      it('filters items correctly', () => {
        expect(findCollapsibleListbox().props('items')).toMatchObject(expected);
        expect(fuzzaldrinPlus.filter).toHaveBeenCalled();
      });
    });
  });

  describe('groups', () => {
    it('renders "Selected" group with selected items', () => {
      createComponent({
        value: ['add_gpg_key', 'user_created', 'user_blocked'],
      });

      const expected = [
        {
          text: 'Selected',
          options: [
            { text: 'Add gpg key', value: 'add_gpg_key' },
            { text: 'User created', value: 'user_created' },
            { text: 'User blocked', value: 'user_blocked' },
          ],
        },
        {
          text: 'Compliance management',
          options: [{ text: 'Project unarchived', value: 'project_unarchived' }],
        },
      ];
      expect(findCollapsibleListbox().props('items')).toMatchObject(expected);
    });

    it('does not render "Selected" group if no items are selected', () => {
      createComponent({
        value: [],
      });

      expect(
        findCollapsibleListbox()
          .props('items')
          .map((group) => group.text),
      ).not.toContain('Selected');
    });

    it('renders only "Selected" group if all items are selected', () => {
      createComponent({
        value: ['add_gpg_key', 'user_created', 'user_blocked', 'project_unarchived'],
      });

      const items = findCollapsibleListbox().props('items');
      expect(items).toHaveLength(1);
      expect(items[0].text).toBe('Selected');
    });
  });

  describe('selection counter', () => {
    describe('when no events are selected', () => {
      beforeEach(() => {
        createComponent({ value: [] });
      });

      it('is not rendered', () => {
        expect(findSelectionCount().exists()).toBe(false);
      });
    });

    describe('when two events are selected', () => {
      beforeEach(() => {
        createComponent({ value: mockExternalDestinations[1].eventTypeFilters });
      });

      it('shows "2 selected"', () => {
        expect(findSelectionCount().text()).toBe('2 selected');
      });
    });

    describe('when four events are selected', () => {
      beforeEach(() => {
        createComponent({
          value: ['add_gpg_key', 'user_created', 'user_blocked', 'project_unarchived'],
        });
      });

      it('shows "4 selected"', () => {
        expect(findSelectionCount().text()).toBe('4 selected');
      });
    });
  });
});

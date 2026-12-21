import { GlButton, GlCollapsibleListbox } from '@gitlab/ui';
import MockAdapter from 'axios-mock-adapter';
import { nextTick } from 'vue';
import { mount } from '@vue/test-utils';
import { HTTP_STATUS_OK } from '@gitlab/frontend-utils';
import axios from '~/lib/utils/axios_utils';
import waitForPromises from 'helpers/wait_for_promises';
import { DEFAULT_PER_PAGE } from '~/api';
import { sprintf } from '~/locale';
import TagSearch from '~/releases/components/tag_search.vue';
import createStore from '~/releases/stores';
import createEditNewModule from '~/releases/stores/modules/edit_new';
import { createRefModule } from '~/vue_shared/components/ref/stores';
import { CREATE, SEARCH } from '~/releases/stores/modules/edit_new/constants';

const TEST_TAG_NAME = 'test-tag-name';
const TEST_PROJECT_ID = '1234';
const TAGS = [{ name: 'v1' }, { name: 'v2' }, { name: 'v3' }];

describe('releases/components/tag_search', () => {
  let store;
  let wrapper;
  let mock;

  const createWrapper = (propsData = {}, scopedSlots = {}, mountOptions = {}) => {
    wrapper = mount(TagSearch, {
      store,
      propsData: {
        toggleId: 'release-tag-name',
        toggleText: 'Search or create tag name',
        headerText: 'Tags',
        ...propsData,
      },
      scopedSlots,
      ...mountOptions,
    });
  };

  beforeEach(() => {
    store = createStore({
      modules: {
        editNew: createEditNewModule({
          projectId: TEST_PROJECT_ID,
        }),
        ref: createRefModule(),
      },
    });

    store.state.editNew.release = {};

    mock = new MockAdapter(axios);
    gon.api_version = 'v4';
  });

  afterEach(() => mock.restore());

  const findListbox = () => wrapper.findComponent(GlCollapsibleListbox);
  const findToggle = () => wrapper.find('#release-tag-name');
  const findCreate = () => wrapper.findComponent('[data-testid="create-tag-button"]');
  const findItemTexts = () =>
    findListbox()
      .props('items')
      .map(({ text }) => text);

  describe('init', () => {
    beforeEach(async () => {
      mock
        .onGet(`/api/v4/projects/${TEST_PROJECT_ID}/repository/tags`)
        .reply(HTTP_STATUS_OK, TAGS, { 'x-total': TAGS.length });

      createWrapper();

      await waitForPromises();
    });

    it('renders a searchable listbox with the toggle and header', () => {
      expect(findListbox().props()).toMatchObject({
        toggleId: 'release-tag-name',
        toggleText: 'Search or create tag name',
        headerText: 'Tags',
        searchable: true,
      });
    });

    it('displays a set of results immediately', () => {
      expect(findItemTexts()).toEqual(TAGS.map(({ name }) => name));
    });

    it('has a disabled button', () => {
      const button = findCreate();
      expect(button.text()).toBe('Or type a new tag name');
      expect(button.findComponent(GlButton).props('disabled')).toBe(true);
    });

    describe('when a tag is selected', () => {
      beforeEach(() => {
        findListbox().vm.$emit('select', 'v2');
      });

      it('emits select', () => {
        expect(wrapper.emitted('select')).toEqual([['v2']]);
      });
    });

    describe('when the listbox is hidden', () => {
      beforeEach(() => {
        findListbox().vm.$emit('hidden');
      });

      it('emits hidden', () => {
        expect(wrapper.emitted('hidden')).toHaveLength(1);
      });
    });

    describe('when the search has no results', () => {
      const query = TEST_TAG_NAME;

      beforeEach(async () => {
        mock.reset();
        mock
          .onGet(`/api/v4/projects/${TEST_PROJECT_ID}/repository/tags`, {
            params: { search: query, per_page: DEFAULT_PER_PAGE },
          })
          .reply(HTTP_STATUS_OK, [], { 'x-total': 0 });

        findListbox().vm.$emit('search', query);

        await nextTick();
        await waitForPromises();
      });

      it('shows "No results found"', () => {
        expect(findListbox().props('items')).toEqual([]);
        expect(wrapper.text()).toContain('No results found');
      });

      it('searches with the given input', () => {
        expect(mock.history.get[0].params.search).toBe(query);
      });

      it('emits the query', () => {
        expect(wrapper.emitted('change')).toEqual([[query]]);
      });
    });
  });

  describe('with query', () => {
    const query = TEST_TAG_NAME;

    beforeEach(async () => {
      mock
        .onGet(`/api/v4/projects/${TEST_PROJECT_ID}/repository/tags`, {
          params: { search: query, per_page: DEFAULT_PER_PAGE },
        })
        .reply(HTTP_STATUS_OK, TAGS, { 'x-total': TAGS.length });

      createWrapper({ query });

      await waitForPromises();
    });

    it('displays a set of results immediately', () => {
      expect(findItemTexts()).toEqual(TAGS.map(({ name }) => name));
    });

    it('has an enabled button', () => {
      const button = findCreate();
      expect(button.text()).toMatchInterpolatedText(sprintf('Create tag %{tag}', { tag: query }));
      expect(button.findComponent(GlButton).props('disabled')).toBe(false);
    });

    describe('when the create button is clicked', () => {
      beforeEach(() => {
        findCreate().vm.$emit('click');
      });

      it('emits a create event', () => {
        expect(wrapper.emitted('create')).toEqual([[query]]);
      });
    });
  });

  describe('with a selected tag that is not in the results', () => {
    beforeEach(async () => {
      mock
        .onGet(`/api/v4/projects/${TEST_PROJECT_ID}/repository/tags`)
        .reply(HTTP_STATUS_OK, TAGS, { 'x-total': TAGS.length });

      store.state.editNew.release = { tagName: 'v0' };
      createWrapper();

      await waitForPromises();
    });

    it('shows the selected tag first and marks it as selected', () => {
      expect(findItemTexts()).toEqual(['v0', ...TAGS.map(({ name }) => name)]);
      expect(findListbox().props('selected')).toBe('v0');
    });
  });

  describe('when creating a tag', () => {
    beforeEach(async () => {
      mock
        .onGet(`/api/v4/projects/${TEST_PROJECT_ID}/repository/tags`)
        .reply(HTTP_STATUS_OK, TAGS, { 'x-total': TAGS.length });

      store.state.editNew.step = CREATE;

      createWrapper(
        { headerText: 'Create tag' },
        { create: '<div data-testid="create-slot">create form</div>' },
      );

      await waitForPromises();
    });

    it('hides the search and the results', () => {
      expect(findListbox().props()).toMatchObject({
        items: [],
        searchable: false,
        noResultsText: '',
        headerText: 'Create tag',
      });
    });

    it('renders the create slot in place of the create button', () => {
      expect(wrapper.find('[data-testid="create-slot"]').exists()).toBe(true);
      expect(findCreate().exists()).toBe(false);
    });

    describe('when closed by the parent', () => {
      let closeAndFocus;

      beforeEach(() => {
        const parent = mount(
          {
            components: { TagSearch },
            template:
              '<tag-search ref="tagSearch" toggle-id="release-tag-name" toggle-text="Create" header-text="Create tag" />',
          },
          { store },
        );
        closeAndFocus = jest.spyOn(parent.findComponent(GlCollapsibleListbox).vm, 'closeAndFocus');

        parent.vm.$refs.tagSearch.close();
      });

      it('closes the listbox and returns focus to the toggle', () => {
        expect(closeAndFocus).toHaveBeenCalledTimes(1);
      });
    });
  });

  describe('when going back from creating a tag to the search', () => {
    beforeEach(async () => {
      mock
        .onGet(`/api/v4/projects/${TEST_PROJECT_ID}/repository/tags`)
        .reply(HTTP_STATUS_OK, TAGS, { 'x-total': TAGS.length });

      store.state.editNew.step = CREATE;

      createWrapper({ query: TEST_TAG_NAME }, {}, { attachTo: document.body });
      await waitForPromises();
      await findToggle().trigger('click');

      store.state.editNew.step = SEARCH;
      await nextTick();
      await nextTick();
    });

    it('moves focus to the search input', () => {
      expect(document.activeElement).toBe(wrapper.find('input[type="search"]').element);
    });

    it('clears the query so the create button matches the empty search input', () => {
      expect(wrapper.emitted('change')).toEqual([['']]);
      expect(findCreate().text()).toBe('Or type a new tag name');
    });

    it('keeps the listbox open', () => {
      expect(findToggle().attributes('aria-expanded')).toBe('true');
    });
  });

  describe('when the create form is left while the listbox is closed', () => {
    beforeEach(async () => {
      mock
        .onGet(`/api/v4/projects/${TEST_PROJECT_ID}/repository/tags`)
        .reply(HTTP_STATUS_OK, TAGS, { 'x-total': TAGS.length });

      store.state.editNew.step = CREATE;

      createWrapper({}, {}, { attachTo: document.body });
      await waitForPromises();

      store.state.editNew.step = SEARCH;
      await nextTick();
      await nextTick();
    });

    it('does not open the listbox', () => {
      expect(findToggle().attributes('aria-expanded')).toBe('false');
    });
  });

  describe('listbox search text', () => {
    const typeSearch = async (text) => {
      const input = wrapper.find('input[type="search"]');
      await input.setValue(text);
      await nextTick();
    };

    const searchInputValue = () => wrapper.find('input[type="search"]').element.value;

    beforeEach(async () => {
      mock
        .onGet(`/api/v4/projects/${TEST_PROJECT_ID}/repository/tags`)
        .reply(HTTP_STATUS_OK, TAGS, { 'x-total': TAGS.length });

      createWrapper({}, {}, { attachTo: document.body });
      await waitForPromises();
    });

    it('clears the search text after Select another tag', async () => {
      await typeSearch('v9');
      expect(searchInputValue()).toBe('v9');

      store.state.editNew.step = CREATE;
      await nextTick();
      store.state.editNew.step = SEARCH;
      await nextTick();
      await nextTick();

      expect(searchInputValue()).toBe('');
      expect(findCreate().text()).toBe('Or type a new tag name');
    });

    describe('when the listbox closes', () => {
      beforeEach(async () => {
        await findToggle().trigger('click');
        await typeSearch('v9');

        findListbox().vm.closeAndFocus();
        await waitForPromises();
      });

      it('returns focus to the toggle', () => {
        expect(document.activeElement).toBe(findToggle().element);
        expect(searchInputValue()).toBe('');
      });
    });

    describe('when the listbox is hidden', () => {
      it('clears the search text', async () => {
        await typeSearch('v9');
        expect(searchInputValue()).toBe('v9');

        findListbox().vm.$emit('hidden');
        await nextTick();

        expect(searchInputValue()).toBe('');
      });
    });
  });
});

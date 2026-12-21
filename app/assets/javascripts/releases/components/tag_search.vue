<script>
import {
  GlCollapsibleListbox,
  GlCollapsibleListboxFooter,
  GlCollapsibleListboxFooterButton,
  GlSprintf,
} from '@gitlab/ui';
// eslint-disable-next-line no-restricted-imports
import { mapState, mapActions, mapGetters } from 'vuex';
import { debounce } from 'lodash-es';
import { REF_TYPE_TAGS, SEARCH_DEBOUNCE_MS } from '~/vue_shared/components/ref/constants';
import { __, s__ } from '~/locale';

export default {
  name: 'TagSearch',
  components: {
    GlCollapsibleListbox,
    GlCollapsibleListboxFooter,
    GlCollapsibleListboxFooterButton,
    GlSprintf,
  },
  model: {
    prop: 'query',
    event: 'change',
  },
  props: {
    query: {
      type: String,
      required: false,
      default: '',
    },
    toggleId: {
      type: String,
      required: true,
    },
    toggleText: {
      type: String,
      required: true,
    },
    headerText: {
      type: String,
      required: true,
    },
  },
  emits: ['change', 'create', 'select', 'hidden'],
  data() {
    return {
      localQuery: this.query,
      // Remounting the listbox is the only supported way to bring back its search input
      // empty after the create form replaced it.
      listboxKey: 0,
      isOpen: false,
    };
  },
  computed: {
    ...mapState('ref', ['matches']),
    ...mapState('editNew', ['projectId', 'release']),
    ...mapGetters('editNew', ['isCreating']),
    tags() {
      return this.matches?.tags?.list || [];
    },
    items() {
      if (this.isCreating) {
        return [];
      }

      const items = this.tags.map(({ name }) => ({ value: name, text: name }));

      if (this.selectedNotShown) {
        items.unshift({ value: this.release.tagName, text: this.release.tagName });
      }

      return items;
    },
    createText() {
      return this.localQuery
        ? s__('Release|Create tag %{tag}')
        : s__('Release|Or type a new tag name');
    },
    noResultsText() {
      return this.isCreating ? '' : __('No results found');
    },
    selectedNotShown() {
      return this.release.tagName && !this.tags.some((tag) => tag.name === this.release.tagName);
    },
  },
  watch: {
    query(newVal) {
      this.localQuery = newVal;
    },
    isCreating(isCreating) {
      if (!isCreating) {
        this.onSearch('');
        this.remountListbox();
      }
    },
  },
  created() {
    this.debouncedSearch = debounce(this.search, SEARCH_DEBOUNCE_MS);
  },
  mounted() {
    this.setProjectId(this.projectId);
    this.setEnabledRefTypes([REF_TYPE_TAGS]);
    this.search(this.localQuery);
  },
  methods: {
    ...mapActions('ref', ['setEnabledRefTypes', 'setProjectId', 'search']),
    onSearch(searchQuery = '') {
      this.localQuery = searchQuery.trim();
      this.$emit('change', this.localQuery);
      this.debouncedSearch(this.localQuery);
    },
    onShown() {
      this.isOpen = true;
    },
    onHidden() {
      this.isOpen = false;
      this.clearSearchText();
      this.$emit('hidden');
    },
    // GlCollapsibleListbox keeps its search text internally, so clear it the way typing would.
    // Keeping the same listbox mounted leaves the focus on the toggle after it closes.
    clearSearchText() {
      this.$refs.listbox.$refs.searchBox?.$emit('input', '');
    },
    remountListbox() {
      const reopen = this.isOpen;
      this.listboxKey += 1;

      if (!reopen) {
        return;
      }

      this.$nextTick(() => {
        // The listbox was open on the create form, so reopen it and refocus the search.
        this.$refs.listbox.open();
        this.$refs.listbox.focusSearchInput();
      });
    },
    // eslint-disable-next-line vue/no-unused-properties -- close() is part of the component's public API.
    close() {
      this.$refs.listbox.closeAndFocus();
    },
  },
};
</script>
<template>
  <gl-collapsible-listbox
    :key="listboxKey"
    ref="listbox"
    data-testid="tag-name-search"
    :toggle-id="toggleId"
    :toggle-text="toggleText"
    :header-text="headerText"
    :items="items"
    :selected="release.tagName"
    :searchable="!isCreating"
    :no-results-text="noResultsText"
    class="gl-w-30"
    block
    @search="onSearch"
    @select="$emit('select', $event)"
    @shown="onShown"
    @hidden="onHidden"
  >
    <template #footer>
      <slot v-if="isCreating" name="create" />
      <gl-collapsible-listbox-footer v-else>
        <gl-collapsible-listbox-footer-button
          data-testid="create-tag-button"
          :disabled="!localQuery"
          @click="$emit('create', localQuery)"
        >
          <gl-sprintf :message="createText">
            <template #tag>
              <span class="gl-font-bold">{{ localQuery }}</span>
            </template>
          </gl-sprintf>
        </gl-collapsible-listbox-footer-button>
      </gl-collapsible-listbox-footer>
    </template>
  </gl-collapsible-listbox>
</template>

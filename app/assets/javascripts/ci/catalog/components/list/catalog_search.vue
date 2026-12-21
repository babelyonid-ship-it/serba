<script>
import { GlFilteredSearch, GlSorting } from '@gitlab/ui';
import { s__, __ } from '~/locale';
import {
  OPERATORS_IS,
  OPERATORS_OR,
  OPERATOR_OR,
  OPERATOR_IS,
} from '~/vue_shared/components/filtered_search_bar/constants';
import {
  DEFAULT_SORT_VALUE,
  SORT_ASC,
  SORT_DESC,
  SORT_OPTION_RELEASED,
  SORT_OPTION_STAR_COUNT,
  SORT_OPTION_POPULARITY,
} from '../../constants';
import TopicToken from '../tokens/topic_token.vue';
import GroupToken from '../tokens/group_token.vue';
import VerificationLevelToken from '../tokens/verification_level_token.vue';

const DEFAULT_TOKENS = [
  {
    type: 'verificationLevel',
    title: s__('CiCatalog|Verification level'),
    unique: true,
    token: VerificationLevelToken,
    operators: OPERATORS_IS,
  },
  {
    type: 'topic',
    title: s__('CiCatalog|Topic'),
    unique: true,
    multiSelect: true,
    token: TopicToken,
    operators: OPERATORS_OR,
  },
  {
    type: 'group',
    title: s__('CiCatalog|Group'),
    unique: true,
    multiSelect: true,
    token: GroupToken,
    operators: OPERATORS_OR,
  },
];

const DEFAULT_SORT_OPTIONS = [
  { value: SORT_OPTION_POPULARITY, text: __('Popularity') },
  { value: SORT_OPTION_RELEASED, text: __('Released date') },
  { value: SORT_OPTION_STAR_COUNT, text: __('Star count') },
];

export default {
  name: 'CatalogSearch',
  components: {
    GlFilteredSearch,
    GlSorting,
  },
  props: {
    initialSearchTerm: {
      default: '',
      required: false,
      type: String,
    },
    initialVerificationLevel: {
      default: null,
      required: false,
      type: String,
    },
    initialTopics: {
      default: () => [],
      required: false,
      type: Array,
    },
    initialGroups: {
      default: () => [],
      required: false,
      type: Array,
    },
    initialSorting: {
      default: DEFAULT_SORT_VALUE,
      required: false,
      type: String,
    },
    availableTokens: {
      default: () => DEFAULT_TOKENS,
      required: false,
      type: Array,
    },
    sortOptions: {
      default: () => DEFAULT_SORT_OPTIONS,
      required: false,
      type: Array,
    },
    placeholder: {
      default: __('Search or filter catalog…'),
      required: false,
      type: String,
    },
    excludedVerificationLevels: {
      default: () => [],
      required: false,
      type: Array,
    },
  },
  emits: ['update-sorting', 'update-filters'],
  data() {
    const filteredSearchValue = [];

    if (this.initialVerificationLevel) {
      filteredSearchValue.push({
        type: 'verificationLevel',
        value: { data: this.initialVerificationLevel, operator: OPERATOR_IS },
      });
    }

    if (this.initialTopics.length) {
      filteredSearchValue.push({
        type: 'topic',
        value: { data: this.initialTopics, operator: OPERATOR_OR },
      });
    }

    if (this.initialGroups.length) {
      filteredSearchValue.push({
        type: 'group',
        value: { data: this.initialGroups, operator: OPERATOR_OR },
      });
    }

    if (this.initialSearchTerm) {
      filteredSearchValue.push(this.initialSearchTerm);
    }

    return {
      currentSortOption: this.initialSorting.replace(
        new RegExp(`_(${SORT_ASC}|${SORT_DESC})$`),
        '',
      ),
      isAscending: this.initialSorting.endsWith(`_${SORT_ASC}`),
      filteredSearchValue,
    };
  },
  computed: {
    tokens() {
      if (!this.excludedVerificationLevels.length) return this.availableTokens;

      return this.availableTokens.map((token) =>
        token.type === 'verificationLevel'
          ? { ...token, excludedLevels: this.excludedVerificationLevels }
          : token,
      );
    },
    currentSortDirection() {
      return this.isAscending ? SORT_ASC : SORT_DESC;
    },
    currentSorting() {
      return `${this.currentSortOption}_${this.currentSortDirection}`;
    },
    currentSortText() {
      const currentSort = this.sortOptions.find((sort) => sort.value === this.currentSortOption);
      return currentSort.text;
    },
  },
  watch: {
    currentSorting(newSorting) {
      this.$emit('update-sorting', newSorting);
    },
  },
  methods: {
    onSubmit(filters) {
      const searchTerm =
        filters
          .filter((f) => typeof f === 'string')
          .join(' ')
          .trim() || null;

      const verificationLevel =
        filters.find((f) => f.type === 'verificationLevel')?.value?.data || null;

      const topics = this.getFilterValue(filters, 'topic');
      const groups = this.getFilterValue(filters, 'group');

      this.$emit('update-filters', { searchTerm, verificationLevel, topics, groups });
    },
    onSortDirectionChange() {
      this.isAscending = !this.isAscending;
    },
    setSelectedSortOption(sortingItem) {
      this.currentSortOption = sortingItem;
    },
    getFilterValue(filters, type) {
      const filter = filters.find((f) => f.type === type);
      return filter ? [filter.value?.data].flat().filter(Boolean) : [];
    },
  },
};
</script>
<template>
  <div class="gl-border-b gl-flex gl-gap-3 gl-bg-subtle gl-p-5">
    <div class="gl-min-w-0 gl-grow" data-testid="catalog-search-bar">
      <gl-filtered-search
        :placeholder="placeholder"
        :available-tokens="tokens"
        :value="filteredSearchValue"
        :search-text-option-label="__('Search for this text')"
        terms-as-tokens
        show-friendly-text
        @submit="onSubmit"
      />
    </div>
    <gl-sorting
      :is-ascending="isAscending"
      :text="currentSortText"
      :sort-options="sortOptions"
      :sort-by="currentSortOption"
      data-testid="catalog-sorting-option-button"
      @sort-by-change="setSelectedSortOption"
      @sort-direction-change="onSortDirectionChange"
    />
  </div>
</template>

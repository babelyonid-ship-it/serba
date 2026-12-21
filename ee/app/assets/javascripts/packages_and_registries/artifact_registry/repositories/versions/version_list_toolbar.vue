<script>
import { isEqual } from 'lodash-es';
import { formatNumber, s__, sprintf } from '~/locale';
import {
  FILTERED_SEARCH_TERM,
  OPERATOR_IS,
  OPERATORS_IS,
} from '~/vue_shared/components/filtered_search_bar/constants';
import FilteredSearchBarRoot from '~/vue_shared/components/filtered_search_bar/filtered_search_bar_root.vue';
import ArchitectureToken from './architecture_token.vue';
import {
  ARCHITECTURE_MAX_LENGTH,
  PUBLISHED_DAYS_MAX,
  PUBLISHED_DAYS_MIN,
  invalidSearchMessage,
  isValidArchitecture,
  isValidSearch,
  normalizeArchitecture,
  normalizeSearch,
  toFilterQuery,
  toFilterVariables,
  toPublishedDays,
} from './list_filters';
import PublishedToken from './published_token.vue';

const PUBLISHED_TOKEN_TYPE = 'published';
const ARCHITECTURE_TOKEN_TYPE = 'architecture';
const OPERATOR_MORE_THAN = '>';
const OPERATOR_LESS_THAN = '<';
const OPERATORS = [OPERATOR_MORE_THAN, OPERATOR_LESS_THAN];

// Not `unique`: the bar applies that per token type, and each operator may appear once.
const PUBLISHED_TOKEN = {
  type: PUBLISHED_TOKEN_TYPE,
  title: s__('ArtifactRegistry|Published'),
  token: PublishedToken,
  operators: [
    { value: OPERATOR_MORE_THAN, description: s__('ArtifactRegistry|more than') },
    { value: OPERATOR_LESS_THAN, description: s__('ArtifactRegistry|less than') },
  ],
};

const publishedToken = (operator, days) => ({
  type: PUBLISHED_TOKEN_TYPE,
  value: { data: String(days), operator },
});

const architectureToken = (architecture) => ({
  type: ARCHITECTURE_TOKEN_TYPE,
  value: { data: architecture, operator: OPERATOR_IS },
});

export default {
  name: 'ArtifactRegistryVersionListToolbar',
  components: {
    FilteredSearchBarRoot,
  },
  inject: ['organizationGid'],
  props: {
    filters: {
      type: Object,
      required: true,
    },
    searchable: {
      type: Boolean,
      required: false,
      default: false,
    },
    byArchitecture: {
      type: Boolean,
      required: false,
      default: false,
    },
    architectures: {
      type: Array,
      required: false,
      default: null,
    },
  },
  emits: ['apply-filters'],
  data() {
    return {
      errors: [],
    };
  },
  computed: {
    tokens() {
      if (!this.byArchitecture) return [PUBLISHED_TOKEN];

      return [
        {
          type: ARCHITECTURE_TOKEN_TYPE,
          title: s__('ArtifactRegistry|Architecture'),
          token: ArchitectureToken,
          unique: true,
          operators: OPERATORS_IS,
          architectures: this.architectures,
        },
      ];
    },
    initialFilterValue() {
      const { moreThanDays, lessThanDays, search, architecture } = this.filters;

      return [
        moreThanDays && publishedToken(OPERATOR_MORE_THAN, moreThanDays),
        lessThanDays && publishedToken(OPERATOR_LESS_THAN, lessThanDays),
        this.searchable && search && { type: FILTERED_SEARCH_TERM, value: { data: search } },
        this.byArchitecture && architecture && architectureToken(architecture),
      ].filter(Boolean);
    },
    placeholder() {
      if (this.byArchitecture) return s__('ArtifactRegistry|Filter by architecture');

      return this.searchable
        ? s__('ArtifactRegistry|Search or filter versions')
        : s__('ArtifactRegistry|Filter by published date');
    },
  },
  watch: {
    // The page rebuilds the filters on any route change, and the bar keeps a refused token until
    // the values change, so only a change of values clears the error.
    filters(newFilters, oldFilters) {
      if (!isEqual(newFilters, oldFilters)) this.errors = [];
    },
  },
  methods: {
    readPublished(tokens) {
      const published = tokens.filter(({ type }) => type === PUBLISHED_TOKEN_TYPE);
      const operators = published.map(({ value }) => value.operator);
      const days = published.map(({ value }) => toPublishedDays(value.data));

      if (new Set(operators).size < operators.length) {
        return { error: s__('ArtifactRegistry|Use each Published operator only once.') };
      }
      if (days.includes(null) || operators.some((operator) => !OPERATORS.includes(operator))) {
        return {
          error: sprintf(
            s__('ArtifactRegistry|Published takes a whole number of days from %{min} to %{max}.'),
            { min: formatNumber(PUBLISHED_DAYS_MIN), max: formatNumber(PUBLISHED_DAYS_MAX) },
          ),
        };
      }

      const daysFor = (operator) => days[operators.indexOf(operator)] ?? null;

      return {
        moreThanDays: daysFor(OPERATOR_MORE_THAN),
        lessThanDays: daysFor(OPERATOR_LESS_THAN),
      };
    },
    readSearch(tokens) {
      if (!this.searchable) return {};

      const search = normalizeSearch(
        tokens
          .filter(({ type }) => type === FILTERED_SEARCH_TERM)
          .map(({ value }) => value.data)
          .join(' '),
      );
      if (!search) return { search: null };

      if (isValidSearch(search)) return { search };

      return { error: invalidSearchMessage() };
    },
    readArchitecture(tokens) {
      if (!this.byArchitecture) return {};

      const token = tokens.find(({ type }) => type === ARCHITECTURE_TOKEN_TYPE);
      if (!token) return { architecture: null };

      const { data } = token.value;
      const architecture = typeof data === 'string' ? normalizeArchitecture(data) : '';
      if (isValidArchitecture(architecture)) return { architecture };

      return {
        error: sprintf(
          s__(
            'ArtifactRegistry|Architecture must be 1 to %{maxLength} letters, numbers, or underscores (_).',
          ),
          { maxLength: formatNumber(ARCHITECTURE_MAX_LENGTH) },
        ),
      };
    },
    applyTokens(tokens) {
      const published = this.readPublished(tokens);
      const { search = null, error: searchError } = this.readSearch(tokens);
      const { architecture = null, error: architectureError } = this.readArchitecture(tokens);

      this.errors = [published.error, searchError, architectureError].filter(Boolean);
      if (this.errors.length) return;

      const filters = {
        moreThanDays: published.moreThanDays,
        lessThanDays: published.lessThanDays,
        search,
        architecture,
      };

      this.$emit('apply-filters', {
        query: toFilterQuery(filters),
        variables: toFilterVariables(filters, Date.now()),
      });
    },
  },
};
</script>

<template>
  <div>
    <filtered-search-bar-root
      :namespace="organizationGid"
      :tokens="tokens"
      :initial-filter-value="initialFilterValue"
      :search-input-placeholder="placeholder"
      :no-matching-filters-label="s__('ArtifactRegistry|Raw text search not supported')"
      terms-as-tokens
      :disable-search-terms="!searchable"
      sync-filter-and-sort
      show-friendly-text
      @on-filter="applyTokens"
    />

    <div v-if="errors.length" role="alert" class="gl-mt-2 gl-text-danger">
      <p v-for="error in errors" :key="error" class="gl-mb-0">{{ error }}</p>
    </div>
  </div>
</template>

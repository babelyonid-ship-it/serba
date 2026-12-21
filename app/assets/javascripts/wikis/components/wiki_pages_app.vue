<script>
import { GlButton, GlTooltipDirective } from '@gitlab/ui';
import { __, s__ } from '~/locale';
import { getParameterByName, mergeUrlParams, updateHistory } from '~/lib/utils/url_utility';
import PanelActionsPortal from '~/vue_shared/components/panel_actions_portal.vue';
import {
  BACK_URL_PARAM,
  WIKI_PAGES_FILTER_PAGES,
  WIKI_PAGES_SORT_DIRECTION_ASC,
  WIKI_PAGES_SORT_DIRECTION_DESC,
} from '../constants';
import WikiMoreDropdown from './wiki_more_dropdown.vue';
import WikiPagesList from './wiki_pages_list.vue';

export default {
  name: 'WikiPagesApp',
  components: {
    GlButton,
    PanelActionsPortal,
    WikiMoreDropdown,
    WikiPagesList,
  },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  inject: ['canCreate', 'newPageUrl', 'sortDirection'],
  data() {
    return {
      currentSortDirection: this.sortDirection,
      currentUrl: window.location.href,
      sortStatus: '',
    };
  },
  computed: {
    isDescending() {
      return this.currentSortDirection === WIKI_PAGES_SORT_DIRECTION_DESC;
    },
    sortTitle() {
      return this.isDescending ? __('Sort direction: Descending') : __('Sort direction: Ascending');
    },
    sortIcon() {
      return this.isDescending ? 'sort-highest' : 'sort-lowest';
    },
    newPageHref() {
      return mergeUrlParams({ [BACK_URL_PARAM]: this.currentUrl }, this.newPageUrl);
    },
  },
  mounted() {
    window.addEventListener('popstate', this.onPopState);
  },
  beforeUnmount() {
    window.removeEventListener('popstate', this.onPopState);
  },
  methods: {
    toggleSortDirection() {
      this.currentSortDirection = this.isDescending
        ? WIKI_PAGES_SORT_DIRECTION_ASC
        : WIKI_PAGES_SORT_DIRECTION_DESC;
      this.sortStatus = this.isDescending
        ? s__('Wiki|Pages sorted in descending order')
        : s__('Wiki|Pages sorted in ascending order');

      updateHistory({
        url: mergeUrlParams({ direction: this.currentSortDirection }, window.location.href),
        title: document.title,
      });
      this.currentUrl = window.location.href;
    },
    onPopState() {
      this.currentSortDirection =
        getParameterByName('direction') === WIKI_PAGES_SORT_DIRECTION_DESC
          ? WIKI_PAGES_SORT_DIRECTION_DESC
          : WIKI_PAGES_SORT_DIRECTION_ASC;
      this.currentUrl = window.location.href;
      this.sortStatus = '';
    },
  },
  WIKI_PAGES_FILTER_PAGES,
};
</script>

<template>
  <div>
    <panel-actions-portal>
      <gl-button
        v-if="canCreate"
        variant="confirm"
        size="small"
        :href="newPageHref"
        data-testid="wiki-new-page-button"
      >
        {{ s__('Wiki|New page') }}
      </gl-button>
      <wiki-more-dropdown />
    </panel-actions-portal>

    <wiki-pages-list
      :heading="s__('Wiki|Wiki pages')"
      :filter="$options.WIKI_PAGES_FILTER_PAGES"
      :sort-direction="currentSortDirection"
    >
      <template #filters>
        <gl-button
          v-gl-tooltip
          :title="sortTitle"
          :aria-label="sortTitle"
          :icon="sortIcon"
          category="tertiary"
          data-testid="wiki-pages-sort-button"
          @click="toggleSortDirection"
        />
      </template>
    </wiki-pages-list>
    <div role="status" class="gl-sr-only" data-testid="wiki-pages-sort-status">
      {{ sortStatus }}
    </div>
  </div>
</template>

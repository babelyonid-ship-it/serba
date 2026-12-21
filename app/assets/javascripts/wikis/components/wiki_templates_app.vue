<script>
import { GlButton, GlTooltipDirective } from '@gitlab/ui';
import { __ } from '~/locale';
import { mergeUrlParams } from '~/lib/utils/url_utility';
import PanelActionsPortal from '~/vue_shared/components/panel_actions_portal.vue';
import {
  WIKI_PAGES_FILTER_TEMPLATES,
  WIKI_PAGES_SORT_DIRECTION_ASC,
  WIKI_PAGES_SORT_DIRECTION_DESC,
} from '../constants';
import WikiMoreDropdown from './wiki_more_dropdown.vue';
import WikiPagesList from './wiki_pages_list.vue';
import WikiTemplatesListEntry from './wiki_templates_list_entry.vue';

export default {
  name: 'WikiTemplatesApp',
  components: {
    GlButton,
    PanelActionsPortal,
    WikiMoreDropdown,
    WikiPagesList,
    WikiTemplatesListEntry,
  },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  inject: ['canCreate', 'newTemplateUrl', 'templatesUrl', 'sortDirection'],
  computed: {
    isDescending() {
      return this.sortDirection === WIKI_PAGES_SORT_DIRECTION_DESC;
    },
    sortTitle() {
      return this.isDescending ? __('Sort direction: Descending') : __('Sort direction: Ascending');
    },
    sortIcon() {
      return this.isDescending ? 'sort-highest' : 'sort-lowest';
    },
    sortUrl() {
      return mergeUrlParams(
        {
          direction: this.isDescending
            ? WIKI_PAGES_SORT_DIRECTION_ASC
            : WIKI_PAGES_SORT_DIRECTION_DESC,
        },
        this.templatesUrl,
      );
    },
  },
  WIKI_PAGES_FILTER_TEMPLATES,
};
</script>

<template>
  <div>
    <panel-actions-portal>
      <wiki-more-dropdown />
    </panel-actions-portal>

    <wiki-pages-list
      :heading="s__('Wiki|Wiki templates')"
      :filter="$options.WIKI_PAGES_FILTER_TEMPLATES"
      :sort-direction="sortDirection"
      :card-title="s__('Wiki|Templates')"
      card-icon="template"
      :error-message="s__('Wiki|Could not load the wiki templates.')"
      list-class="wiki-templates-list content-list-items-padding"
    >
      <template #actions>
        <div>
          <gl-button
            v-gl-tooltip
            :title="sortTitle"
            :aria-label="sortTitle"
            :icon="sortIcon"
            :href="sortUrl"
            data-testid="wiki-templates-sort-button"
          />
        </div>
      </template>
      <template v-if="canCreate" #card-actions>
        <gl-button size="small" :href="newTemplateUrl" data-testid="wiki-new-template-button">
          {{ s__('Wiki|New template') }}
        </gl-button>
      </template>
      <template #row="{ entry }">
        <wiki-templates-list-entry :key="entry.slug" :page="entry" />
      </template>
      <template #empty>
        <ul class="wiki-pages-list content-list wiki-templates-list content-list-items-padding">
          <li class="no-wiki-pages gl-px-3" data-testid="wiki-templates-empty">
            {{ s__('Wiki|No templates found') }}
          </li>
        </ul>
      </template>
    </wiki-pages-list>
  </div>
</template>

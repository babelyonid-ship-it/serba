<script>
import { GlButton, GlCollapse, GlIcon, GlLink, GlSprintf, GlTooltipDirective } from '@gitlab/ui';
import { joinPaths, mergeUrlParams } from '~/lib/utils/url_utility';
import { __, n__, s__, sprintf } from '~/locale';
import TimeAgoTooltip from '~/vue_shared/components/time_ago_tooltip.vue';
import { WIKI_NOTES_LIST_ID } from '../constants';
import { withBackUrl } from '../utils';
import WikiListItemDropdown from './wiki_list_item_dropdown.vue';

export default {
  name: 'WikiPagesListEntry',
  components: {
    GlButton,
    GlCollapse,
    GlIcon,
    GlLink,
    GlSprintf,
    TimeAgoTooltip,
    WikiListItemDropdown,
  },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  inject: {
    canCreate: { default: false },
  },
  props: {
    page: {
      type: Object,
      required: true,
    },
  },
  data() {
    return {
      isCollapsed: false,
      isMenuOpen: false,
    };
  },
  computed: {
    hasChildren() {
      return this.page.children.length > 0;
    },
    hasPage() {
      return this.page.hasPage !== false && this.page.hasPage !== null;
    },
    linksToPage() {
      return this.page.hasPage !== false;
    },
    canCreatePage() {
      return this.page.hasPage === false && this.canCreate;
    },
    pageTitle() {
      if (this.page.slug === 'home' && this.page.title.toLowerCase() === 'home') {
        return s__('Wiki|Home');
      }
      return this.page.title;
    },
    pageIcon() {
      if (this.page.slug === 'home') return 'home';
      if (this.hasChildren) return this.isCollapsed ? 'folder' : 'folder-open';
      return 'document';
    },
    toggleLabel() {
      const label = this.isCollapsed
        ? __('Expand %{accessibleLabel}')
        : __('Collapse %{accessibleLabel}');
      return sprintf(label, { accessibleLabel: this.pageTitle }, false);
    },
    author() {
      return this.page.lastVersion?.author ?? null;
    },
    authorName() {
      return this.author?.name || this.page.lastVersion?.authorName;
    },
    updatedAt() {
      return this.page.lastVersion?.authoredDate;
    },
    editUrl() {
      return joinPaths(this.page.path, 'edit');
    },
    editLabel() {
      return sprintf(s__('Wiki|Edit %{pageTitle}'), { pageTitle: this.pageTitle }, false);
    },
    createPageUrl() {
      return withBackUrl(mergeUrlParams({ view: 'create' }, this.page.path));
    },
    createPageLabel() {
      return sprintf(
        s__('Wiki|Create page for %{folderTitle}'),
        { folderTitle: this.pageTitle },
        false,
      );
    },
    historyUrl() {
      return joinPaths(this.page.path, 'history');
    },
    commentsUrl() {
      return `${this.page.path}#${WIKI_NOTES_LIST_ID}`;
    },
    commentsLabel() {
      return n__('%d comment', '%d comments', this.page.userNotesCount);
    },
  },
  methods: {
    toggleCollapsed() {
      this.isCollapsed = !this.isCollapsed;
    },
    onRowClick(event) {
      if (this.linksToPage || event.target.closest('a, button')) return;

      this.toggleCollapsed();
    },
  },
};
</script>

<template>
  <li dir="auto" :data-testid="hasChildren ? 'wiki-directory-content' : 'wiki-pages-list-item'">
    <div
      class="gl-border-b gl-relative gl-flex gl-cursor-pointer gl-items-start gl-gap-3 gl-px-3 gl-py-3 hover:gl-bg-subtle"
      data-testid="wiki-pages-list-entry-row"
      @click="onRowClick"
    >
      <a
        v-if="linksToPage"
        tabindex="-1"
        :href="page.path"
        class="gl-absolute gl-left-0 gl-top-0 gl-z-1 gl-h-full gl-w-full"
        aria-hidden="true"
        data-testid="wiki-pages-list-entry-overlay"
      ></a>
      <gl-button
        v-if="hasChildren"
        icon="chevron-right"
        size="small"
        category="tertiary"
        class="gl-relative gl-z-2 gl-shrink-0 gl-transition-all motion-reduce:gl-transition-none"
        :class="{ 'gl-rotate-90': !isCollapsed }"
        :aria-label="toggleLabel"
        :aria-expanded="String(!isCollapsed)"
        data-testid="wiki-pages-list-entry-toggle"
        @click="toggleCollapsed"
      />
      <span v-else class="gl-h-6 gl-w-6 gl-shrink-0"></span>
      <div class="gl-flex gl-min-w-0 gl-grow gl-items-start gl-gap-2">
        <span class="gl-flex gl-h-6 gl-shrink-0 gl-items-center">
          <gl-icon :name="pageIcon" variant="subtle" />
        </span>
        <div class="gl-min-w-0 gl-grow gl-pt-1">
          <gl-link
            v-if="linksToPage"
            :href="page.path"
            :data-qa-page-name="page.slug"
            class="gl-relative gl-z-2 gl-font-semibold gl-text-default gl-wrap-anywhere"
            :data-testid="hasChildren ? 'wiki-dir-page-link' : 'wiki-page-link'"
          >
            {{ pageTitle }}
          </gl-link>
          <span v-else class="gl-font-semibold gl-wrap-anywhere" data-testid="wiki-dir-title">
            {{ pageTitle }}
          </span>
          <div
            v-if="authorName"
            class="gl-mt-1 gl-text-sm gl-text-subtle"
            data-testid="wiki-page-last-edited-by"
          >
            <gl-sprintf :message="s__('Wiki|Last edited by %{author}')">
              <template #author>
                <gl-link
                  v-if="author"
                  :href="author.webPath"
                  variant="meta"
                  class="gl-relative gl-z-2 gl-text-sm"
                >
                  {{ author.name }}
                </gl-link>
                <template v-else>{{ authorName }}</template>
              </template>
            </gl-sprintf>
          </div>
        </div>
      </div>
      <div
        v-if="hasPage || canCreatePage"
        class="gl-flex gl-shrink-0 gl-items-center gl-gap-5 gl-self-center gl-text-subtle"
      >
        <gl-link
          v-if="page.userNotesCount"
          v-gl-tooltip
          :href="commentsUrl"
          :title="__('Comments')"
          :aria-label="commentsLabel"
          variant="meta"
          class="gl-relative gl-z-2 gl-hidden gl-items-center gl-gap-2 gl-text-sm @sm/panel:gl-flex"
          data-testid="wiki-page-comments"
        >
          <gl-icon name="comments" />
          {{ page.userNotesCount }}
        </gl-link>
        <span
          v-if="updatedAt"
          class="gl-relative gl-z-2 gl-hidden gl-text-sm gl-text-subtle @sm/panel:gl-inline"
          data-testid="wiki-page-updated"
        >
          <gl-sprintf :message="__('updated %{timeAgo}')">
            <template #timeAgo>
              <time-ago-tooltip :time="updatedAt" />
            </template>
          </gl-sprintf>
        </span>
        <div
          class="gl-relative gl-flex gl-items-center gl-gap-3"
          :class="isMenuOpen ? 'gl-z-3' : 'gl-z-2'"
        >
          <gl-button
            v-if="!hasPage"
            size="small"
            :href="createPageUrl"
            :aria-label="createPageLabel"
            data-testid="wiki-page-create-button"
          >
            {{ s__('Wiki|Create page') }}
          </gl-button>
          <gl-button
            v-else-if="canCreate"
            size="small"
            :href="editUrl"
            :aria-label="editLabel"
            class="gl-hidden @sm/panel:gl-inline-flex"
            data-testid="wiki-page-edit-button"
          >
            {{ __('Edit') }}
          </gl-button>
          <span v-if="!hasPage" class="gl-w-6 gl-shrink-0"></span>
          <wiki-list-item-dropdown
            v-else
            :page-heading="pageTitle"
            :wiki-url="page.path"
            :history-url="historyUrl"
            :can-delete="canCreate"
            @shown="isMenuOpen = true"
            @hidden="isMenuOpen = false"
          />
        </div>
      </div>
    </div>
    <gl-collapse v-if="hasChildren" :visible="!isCollapsed">
      <ul class="gl-m-0 gl-list-none gl-p-0 gl-pl-3 @sm/panel:gl-pl-6">
        <wiki-pages-list-entry v-for="child in page.children" :key="child.slug" :page="child" />
      </ul>
    </gl-collapse>
  </li>
</template>

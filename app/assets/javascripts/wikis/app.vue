<script>
import { defineAsyncComponent } from 'vue';
import { GlAlert, GlAvatar, GlLink, GlSprintf } from '@gitlab/ui';
import { isMetaClick } from '~/lib/utils/common_utils';
import { mergeUrlParams, removeParams, updateHistory } from '~/lib/utils/url_utility';
import { BV_SHOW_MODAL } from '~/lib/utils/constants';
import { PanelBreakpointInstance } from '~/panel_breakpoint_instance';
import DetailLayout from '~/vue_shared/components/detail_layout.vue';
import DetailLayoutSidebarSkeleton from '~/vue_shared/components/detail_layout_sidebar_skeleton.vue';
import LocalStorageSync from '~/vue_shared/components/local_storage_sync.vue';
import TimeAgo from '~/vue_shared/components/time_ago_tooltip.vue';
import ZenMode from '~/zen_mode';
import glFeatureFlagMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';
import { draftMatchesPage, clearDraftsAt, flattenHeadings } from './utils';
import { WIKI_HISTORY_PANEL_PARAM } from './constants';
import WikiHeader from './components/wiki_header.vue';
import WikiContent from './components/wiki_content.vue';
import WikiForm from './components/wiki_form.vue';
import WikiAlert from './components/wiki_alert.vue';
import TableOfContents from './components/table_of_contents.vue';
import WikiNotesApp from './wiki_notes/components/wiki_notes_app.vue';

// The portal overlays the page while it is absolutely positioned, see .paneled-view-portal in layouts/panel.scss.
const isHistoryPanelDocked = () => {
  const portal = document.getElementById('contextual-panel-portal');

  return Boolean(portal) && getComputedStyle(portal).position !== 'absolute';
};

export default {
  name: 'WikisApp',
  components: {
    GlAlert,
    GlAvatar,
    GlLink,
    GlSprintf,
    DetailLayout,
    DetailLayoutSidebarSkeleton,
    LocalStorageSync,
    TimeAgo,
    WikiHeader,
    WikiContent,
    WikiForm,
    WikiAlert,
    TableOfContents,
    WikiNotesApp,
    WikiHistoryPanel: defineAsyncComponent(() => import('./components/wiki_history_panel.vue')),
  },
  mixins: [glFeatureFlagMixin()],
  inject: {
    isFluidLayout: { from: 'fluidLayout', default: () => window.gon?.fluid_layout ?? false },
    pageHeading: { default: null },
    lastVersion: { default: null },
    pageVersion: { default: null },
    authorUrl: { default: null },
    authorAvatarUrl: { default: null },
    authorId: { default: null },
    isPageHistorical: { default: null },
    wikiUrl: { default: null },
    historyUrl: { default: null },
    error: { default: null },
    pagePersisted: { default: false },
    pageInfo: { default: null },
    pageChanged: { default: false },
  },
  provide() {
    return {
      openHistoryPanel: this.canOpenHistoryPanel ? () => this.openHistoryPanel() : null,
    };
  },
  data() {
    return {
      isEditing: false,
      // Only the form the failed save redirected to reports it, not one opened later.
      showPageChanged: this.pageChanged,
      headings: [],
      isLoadingContent: false,
      isPanelMdUp: PanelBreakpointInstance.isBreakpointUp('md'),
      isTableOfContentsVisible: true,
      isHistoryPanelOpen: false,
    };
  },
  computed: {
    canOpenHistoryPanel() {
      return Boolean(this.glFeatures.wikiVuePages && this.historyUrl);
    },
    showWikiNotes() {
      return !this.isCustomSidebar && (!this.isEditing || this.pagePersisted);
    },
    showTableOfContents() {
      return !this.isEditing && flattenHeadings(this.headings).length > 1;
    },
    showSidebar() {
      return this.showTableOfContents || this.showSidebarSkeleton;
    },
    // Keep in sync with the @md breakpoint in table_of_contents.vue.
    showSidebarSkeleton() {
      return this.isPanelMdUp && !this.isEditing && this.isLoadingContent;
    },
    showAlerts() {
      return Boolean(this.isPageHistorical || this.error);
    },
    mostRecentVersionUrl() {
      return this.isHistoryPanelOpen
        ? mergeUrlParams({ [WIKI_HISTORY_PANEL_PARAM]: 'true' }, this.wikiUrl)
        : this.wikiUrl;
    },
    isCustomSidebar() {
      return this.wikiUrl.endsWith('_sidebar');
    },
  },
  watch: {
    isEditing() {
      // sync the mode with the URL to ensure the state survives a page reload
      const url = new URL(window.location);

      if (this.isEditing) {
        url.searchParams.set('edit', 'true');
        url.searchParams.delete(WIKI_HISTORY_PANEL_PARAM);
      } else {
        url.searchParams.delete('edit');
        url.searchParams.delete('view');
      }

      window.history.pushState({}, '', url);
    },
    isHistoryPanelOpen(isOpen) {
      const url = isOpen
        ? mergeUrlParams({ [WIKI_HISTORY_PANEL_PARAM]: 'true' }, window.location.href)
        : removeParams([WIKI_HISTORY_PANEL_PARAM]);

      updateHistory({ url, replace: true });
    },
  },
  mounted() {
    this.zenMode = new ZenMode();
    this.checkEditingMode();
    this.clearSavedDrafts();
    this.checkOpenCloneModal();
    this.syncHistoryPanel();
    window.addEventListener('popstate', this.onPopState);
    PanelBreakpointInstance.addBreakpointListener(this.onBreakpointChange);
  },
  beforeUnmount() {
    window.removeEventListener('popstate', this.onPopState);
    PanelBreakpointInstance.removeBreakpointListener(this.onBreakpointChange);
    this.zenMode.destroy();
  },
  methods: {
    openHistoryPanel(opener = null) {
      this.historyPanelOpener = opener;

      if (this.isHistoryPanelOpen) {
        this.$refs.historyPanel?.focusHeader();
        return;
      }

      this.isHistoryPanelOpen = true;
    },
    browseHistory(event) {
      if (!this.canOpenHistoryPanel || isMetaClick(event) || event.shiftKey) return;

      event.preventDefault();
      this.openHistoryPanel(event.target.closest('a, button'));
    },
    closeHistoryPanel() {
      const opener = this.historyPanelOpener?.isConnected
        ? this.historyPanelOpener
        : document.getElementById('wiki-more-dropdown');

      this.historyPanelOpener = null;
      this.isHistoryPanelOpen = false;
      opener?.focus();
    },
    onBreakpointChange() {
      this.isPanelMdUp = PanelBreakpointInstance.isBreakpointUp('md');
    },
    setEditingMode(value) {
      this.isEditing = value;
      if (!value) this.showPageChanged = false;
      if (value) {
        this.headings = [];
        this.isHistoryPanelOpen = false;
      }
    },
    checkEditingMode() {
      const url = new URL(window.location);

      if (url.searchParams.has('edit') || url.searchParams.get('view') === 'create' || this.error) {
        this.setEditingMode(true);
      }
    },
    clearSavedDrafts() {
      if (this.isEditing || !this.pageInfo?.persisted) return;

      // A new page's draft is stored under createPath, so check that too.
      [this.pageInfo.path, this.pageInfo.createPath]
        .filter((path) => draftMatchesPage(path, this.pageInfo))
        .forEach((path) => clearDraftsAt(path));
    },
    onPopState() {
      this.checkEditingMode();
      this.syncHistoryPanel();
    },
    syncHistoryPanel() {
      const url = new URL(window.location);

      const isRequested = url.searchParams.get(WIKI_HISTORY_PANEL_PARAM) === 'true';

      this.isHistoryPanelOpen =
        this.canOpenHistoryPanel &&
        !this.isEditing &&
        isRequested &&
        (this.isHistoryPanelOpen || isHistoryPanelDocked());

      if (isRequested && !this.isHistoryPanelOpen) {
        updateHistory({ url: removeParams([WIKI_HISTORY_PANEL_PARAM]), replace: true });
      }
    },
    checkOpenCloneModal() {
      const url = new URL(window.location);

      if (url.searchParams.has('open_clone_modal')) {
        url.searchParams.delete('open_clone_modal');
        window.history.replaceState({}, '', url);
        this.$root.$emit(BV_SHOW_MODAL, 'clone-wiki-modal');
      }
    },
  },
};
</script>

<template>
  <detail-layout
    :heading="pageHeading"
    :hide-page-heading="isEditing"
    :sidebar-label="__('On this page')"
    :sidebar-loading="!showTableOfContents"
    :show-sidebar="isTableOfContentsVisible"
    sidebar-toggle
    keep-sidebar-when-stacked
    :class="{
      'gl-px-5': !isEditing,
      'container-limited gl-mx-auto': !isFluidLayout,
      'layout-fluid': isFluidLayout,
      'wiki-page-has-toc': showTableOfContents && isTableOfContentsVisible,
    }"
    sidebar-first
    @toggle-sidebar="isTableOfContentsVisible = $event"
  >
    <template #heading>
      <span class="gl-wrap-anywhere">{{ pageHeading }}</span>
    </template>
    <template v-if="lastVersion && !isEditing" #description>
      <div class="wiki-last-version gl-leading-20" data-testid="wiki-page-last-version">
        <gl-sprintf :message="s__('Wiki|Last edited by %{author} %{timeago}')">
          <template #author>
            <gl-link
              :href="authorUrl"
              :data-user-id="authorId"
              data-placement="bottom"
              class="js-user-link gl-font-bold gl-text-default"
            >
              <gl-avatar
                :src="authorAvatarUrl"
                :entity-name="pageVersion.author_name"
                :size="16"
                :alt="''"
                class="gl-mr-2 gl-align-text-bottom"
              />{{ pageVersion.author_name }}</gl-link
            >
          </template>
          <template #timeago>
            <time-ago :time="pageVersion.authored_date" target="wiki-last-version" />
          </template>
        </gl-sprintf>
      </div>
    </template>
    <template v-if="showAlerts" #alerts>
      <gl-alert
        v-if="isPageHistorical"
        :dismissible="false"
        variant="warning"
        :primary-button-text="s__('WikiHistoricalPage|Go to most recent version')"
        :primary-button-link="mostRecentVersionUrl"
        :secondary-button-text="s__('WikiHistoricalPage|Browse history')"
        :secondary-button-link="historyUrl"
        @secondary-action="browseHistory"
      >
        {{ s__('WikiHistoricalPage|This is an old version of this page.') }}
      </gl-alert>
      <wiki-alert v-if="error" :error="error" />
    </template>
    <local-storage-sync
      v-model="isTableOfContentsVisible"
      storage-key="wiki_show_table_of_contents"
    />
    <wiki-history-panel v-if="isHistoryPanelOpen" ref="historyPanel" @close="closeHistoryPanel" />
    <wiki-form v-if="isEditing" :page-changed="showPageChanged" @is-editing="setEditingMode" />
    <template v-else>
      <wiki-header @is-editing="setEditingMode" />
      <wiki-content
        :is-editing="isEditing"
        @headings="headings = $event"
        @loading="isLoadingContent = $event"
      />
    </template>
    <template v-if="showSidebar" #sidebar>
      <table-of-contents v-if="showTableOfContents" :headings="headings" />
      <detail-layout-sidebar-skeleton v-else />
    </template>
    <template v-if="showWikiNotes" #activity>
      <wiki-notes-app :class="{ 'gl-px-5': isEditing }" />
    </template>
  </detail-layout>
</template>

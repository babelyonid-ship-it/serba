<script>
import { MountingPortal } from 'portal-vue';
import { mergeUrlParams } from '~/lib/utils/url_utility';
import DynamicPanel from '~/vue_shared/components/dynamic_panel.vue';
import { WIKI_HISTORY_PANEL_HEADING_ID, WIKI_HISTORY_PANEL_PARAM } from '../constants';
import WikiHistoryApp from './wiki_history_app.vue';

export default {
  name: 'WikiHistoryPanel',
  WIKI_HISTORY_PANEL_HEADING_ID,
  components: {
    DynamicPanel,
    MountingPortal,
    WikiHistoryApp,
  },
  inject: {
    historyUrl: {},
    wikiUrl: {},
    diffUrl: {},
    pageVersion: { default: null },
  },
  provide() {
    return {
      pagePath: mergeUrlParams({ [WIKI_HISTORY_PANEL_PARAM]: 'true' }, this.wikiUrl),
      diffPath: this.diffUrl,
      viewedVersionId: this.pageVersion?.id ?? null,
    };
  },
  emits: ['close'],
  mounted() {
    this.$nextTick(() => this.focusHeader());
  },
  methods: {
    focusHeader() {
      this.$refs.header?.focus();
    },
  },
};
</script>

<template>
  <mounting-portal mount-to="#contextual-panel-portal" append>
    <dynamic-panel
      class="contextual-panel-narrow"
      :maximize-url="historyUrl"
      data-testid="wiki-history-panel"
      @close="$emit('close')"
    >
      <template #header>
        <span ref="header" class="panel-header-inner-text" tabindex="-1">{{ __('History') }}</span>
      </template>
      <section :aria-labelledby="$options.WIKI_HISTORY_PANEL_HEADING_ID">
        <wiki-history-app in-panel />
      </section>
    </dynamic-panel>
  </mounting-portal>
</template>

<script>
import { GlBadge, GlButton, GlLink, GlSprintf, GlTooltipDirective } from '@gitlab/ui';
import { s__, sprintf } from '~/locale';
import { mergeUrlParams } from '~/lib/utils/url_utility';
import TimeAgoTooltip from '~/vue_shared/components/time_ago_tooltip.vue';

export default {
  name: 'WikiHistoryList',
  components: {
    GlBadge,
    GlButton,
    GlLink,
    GlSprintf,
    TimeAgoTooltip,
  },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  inject: {
    pagePath: {},
    diffPath: {},
    viewedVersionId: { default: null },
  },
  props: {
    versions: {
      type: Array,
      required: true,
    },
    totalCount: {
      type: Number,
      required: true,
    },
    offset: {
      type: Number,
      required: true,
    },
  },
  computed: {
    items() {
      return this.versions.map((version, index) => ({
        ...version,
        versionNumber: this.totalCount - (this.offset + index),
        isLatest: this.offset + index === 0,
        isViewed: Boolean(this.viewedVersionId) && version.sha === this.viewedVersionId,
      }));
    },
  },
  methods: {
    // eslint-disable-next-line vue/no-unused-properties -- called via $refs by WikiHistoryApp after a page change
    focus() {
      this.$refs.list.focus({ preventScroll: true });
    },
    versionLabel({ versionNumber }) {
      return sprintf(s__('Wiki|v%{version}'), { version: versionNumber });
    },
    versionUrl({ sha, versionNumber }) {
      return mergeUrlParams({ version_id: sha, version_number: versionNumber }, this.pagePath);
    },
    diffUrl({ sha }) {
      return mergeUrlParams({ version_id: sha }, this.diffPath);
    },
    diffLabel(item) {
      return sprintf(s__('Wiki|View changes in %{version}'), {
        version: this.versionLabel(item),
      });
    },
  },
};
</script>

<template>
  <ul
    ref="list"
    tabindex="-1"
    :aria-label="__('Versions')"
    class="gl-m-0 gl-list-none gl-p-0 focus-visible:gl-focus"
    data-testid="wiki-history-list"
  >
    <li
      v-for="item in items"
      :key="item.sha"
      class="gl-border-b gl-relative gl-flex gl-items-center gl-gap-3 gl-px-3 gl-py-3"
      :class="item.isViewed ? '!gl-bg-strong' : 'hover:gl-bg-subtle'"
      data-testid="wiki-history-list-item"
    >
      <a
        tabindex="-1"
        :href="versionUrl(item)"
        class="gl-absolute gl-left-0 gl-top-0 gl-z-1 gl-h-full gl-w-full"
        aria-hidden="true"
        data-testid="wiki-history-list-item-overlay"
      ></a>
      <div class="gl-min-w-0 gl-grow">
        <div class="gl-flex gl-items-center gl-gap-2">
          <gl-link
            :href="versionUrl(item)"
            :aria-current="item.isViewed ? 'page' : null"
            class="gl-relative gl-z-2 gl-min-w-0 gl-font-semibold gl-text-default gl-wrap-anywhere"
            data-testid="wiki-history-version-link"
          >
            {{ item.message }}
          </gl-link>
          <gl-badge
            v-if="item.isLatest"
            variant="info"
            class="gl-shrink-0"
            data-testid="wiki-history-current-badge"
          >
            {{ __('Current') }}
          </gl-badge>
        </div>
        <div class="gl-mt-1 gl-text-sm gl-text-subtle" data-testid="wiki-history-version-meta">
          <gl-sprintf :message="s__('Wiki|%{version} · %{author} authored %{timeAgo}')">
            <template #version>
              <span class="gl-font-semibold">{{ versionLabel(item) }}</span>
            </template>
            <template #author>{{ item.authorName }}</template>
            <template #timeAgo>
              <time-ago-tooltip
                v-if="item.authoredDate"
                :time="item.authoredDate"
                class="gl-relative gl-z-2"
              />
            </template>
          </gl-sprintf>
        </div>
      </div>
      <gl-button
        v-gl-tooltip
        :title="s__('Wiki|View changes')"
        icon="comparison"
        size="small"
        :href="diffUrl(item)"
        :aria-label="diffLabel(item)"
        class="gl-relative gl-z-2 gl-shrink-0"
        data-testid="wiki-history-diff-link"
      />
    </li>
  </ul>
</template>

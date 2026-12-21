<script>
import {
  GlAlert,
  GlButton,
  GlIntersectionObserver,
  GlSkeletonLoader,
  GlToastMixin,
} from '@gitlab/ui';
import { HTTP_STATUS_FORBIDDEN } from '@gitlab/frontend-utils';
import { __, s__, sprintf } from '~/locale';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import { renderMarkdown } from '~/notes/utils';
import SafeHtml from '~/vue_shared/directives/safe_html';
import glFeatureFlagsMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';
import { AUTO_RETRY_MAX_SECONDS, MODE_ANALYTICS, FULL_BLEED_DISPLAY_TYPES } from '../../constants';
import { copyQuerySource } from '../../utils/common';
import { copyGLQLContents } from '../../utils/copy_as_gfm';
import Counter from '../../utils/counter';
import {
  classifyGlqlError,
  GLQL_ERROR_QUERY_PAUSED,
  GLQL_ERROR_RATE_LIMITED,
  GLQL_ERROR_TIMEOUT,
  retryAfterSeconds,
} from '../../utils/error_classifier';
import GlqlResolver from './resolver.vue';
import GlqlActions from './actions.vue';
import GlqlFootnote from './footnote.vue';
import ViewSourceModal from './view_source_modal.vue';

const MAX_GLQL_BLOCKS = 20;

export default {
  name: 'GlqlFacade',
  components: {
    GlAlert,
    GlButton,
    GlIntersectionObserver,
    GlSkeletonLoader,
    CrudComponent,
    GlqlResolver,
    GlqlFootnote,
    GlqlActions,
    ViewSourceModal,
  },
  directives: {
    SafeHtml,
  },
  mixins: [glFeatureFlagsMixin(), GlToastMixin],
  props: {
    // eslint-disable-next-line vue/no-unused-properties -- queryKey is passed from index.js, keeping for potential future use
    queryKey: {
      required: true,
      type: String,
    },
    queryYaml: {
      required: true,
      type: String,
    },
  },
  data() {
    return {
      showSourceModal: false,

      error: {
        variant: 'warning',
        title: null,
        message: null,
        action: null,
      },
      pageErrorTitle: null,

      loading: false,
      retryCount: 0,
      autoRetried: false,
      waitingToRetry: false,
      showResolver: false,

      query: undefined,
      config: undefined,
      data: undefined,
      fields: undefined,
      mode: undefined,

      preClasses: 'code highlight code-syntax-highlight-theme',

      isCollapsed: false,
    };
  },
  computed: {
    title() {
      if (this.config?.title) return this.config.title;
      if (this.loading && !this.data) return '';

      return __('Embedded view');
    },
    description() {
      return this.config?.description;
    },
    isAnalyticsMode() {
      return this.mode === MODE_ANALYTICS;
    },
    itemsCount() {
      // Analytics mode aggregates results into dimensions and metrics, so a row
      // count is meaningless there. Only show the count for standard, per-item results.
      return this.isAnalyticsMode ? null : this.data?.count;
    },
    showZeroCount() {
      // A zero count is only meaningful for standard, per-item results.
      return !this.loading && !this.waitingToRetry && !this.isAnalyticsMode;
    },
    showEmptyState() {
      return this.data?.nodes?.length === 0;
    },
    isInsetDisplay() {
      // Full-bleed displays (list/table) render edge-to-edge; every other display
      // gets its inset from the card here, so presenters can render flush.
      return this.config?.display && !FULL_BLEED_DISPLAY_TYPES.has(this.config.display);
    },
    showCopyContentsAction() {
      return Boolean(this.data?.count) && !this.isCollapsed;
    },
    hasError() {
      return this.error.title || this.error.message;
    },
    loadOnClick() {
      return this.glFeatures.glqlLoadOnClick;
    },
    showLoadBtn() {
      return this.loadOnClick && !this.showResolver;
    },
  },
  watch: {
    config() {
      this.isCollapsed = this.config?.collapsed || false;
    },
    // A new query remounts the resolver: drop the old one's error and pending retry, and give it its own.
    queryYaml() {
      clearTimeout(this.autoRetryTimeout);
      this.waitingToRetry = false;
      this.autoRetried = false;
      this.error = {};
    },
  },
  beforeUnmount() {
    clearTimeout(this.autoRetryTimeout);
  },
  methods: {
    viewSource() {
      this.showSourceModal = true;
    },

    async copySource() {
      try {
        await copyQuerySource(this.queryYaml);
        this.$toast.show(__('Source copied to clipboard'));
      } catch {
        this.$toast.show(__('Failed to copy source to clipboard'));
      }
    },

    reload() {
      clearTimeout(this.autoRetryTimeout);
      this.waitingToRetry = false;
      this.data = undefined;
      this.showResolver = true;
      this.retryCount += 1;
      this.error = {};
    },

    async copyAsGFM() {
      await copyGLQLContents({
        config: this.config,
        data: this.data,
        fields: this.fields,
        el: this.$refs.resolver.$el,
      });
    },

    onAppear() {
      this.showResolver = this.showResolver || this.checkGlqlBlocksCount();
    },

    checkGlqlBlocksCount() {
      // When forcing load on click, don't bother checking the number of GLQL blocks loaded.
      if (this.loadOnClick) return false;

      try {
        this.$options.numGlqlBlocks.increment();
        return true;
      } catch (e) {
        this.error = {
          variant: 'warning',
          title: sprintf(
            __(
              'Only %{n} embedded views can be automatically displayed on a page. Click the button below to manually display this view.',
            ),
            { n: MAX_GLQL_BLOCKS },
          ),
          action: __('Display view'),
        };
        return false;
      }
    },
    renderMarkdown,
    onResolverChange({ loading, query, config, data, fields, mode, error, pageError }) {
      this.loading = loading;
      this.query = query;
      this.config = config;
      this.data = data;
      this.fields = fields;
      this.mode = mode;

      this.pageErrorTitle = null;

      if (error) {
        this.handleError(error);
      } else if (pageError) {
        // No automatic retry: a reload would go back to the first page.
        this.showPageError(pageError);
      } else if (!loading) {
        // Each automatic retry needs a success in between, so it cannot loop.
        this.autoRetried = false;
      }
    },
    handleError(error) {
      switch (classifyGlqlError(error)) {
        case GLQL_ERROR_RATE_LIMITED:
          this.handleRateLimit(error);
          return;
        case GLQL_ERROR_QUERY_PAUSED:
          this.error = {
            variant: 'warning',
            title: this.$options.i18n.queryPaused,
            action: __('Retry'),
          };
          return;
        case GLQL_ERROR_TIMEOUT:
          this.error = {
            variant: 'warning',
            title: this.$options.i18n.timedOut,
            action: __('Retry'),
          };
          return;
        default:
          break;
      }

      // Not the no access category: that also covers GraphQL authorization errors, shown below.
      if (error.networkError?.statusCode === HTTP_STATUS_FORBIDDEN) {
        this.error = {
          variant: 'danger',
          title: __('You do not have permission to view this embedded view.'),
        };
        return;
      }

      this.error = {
        variant: 'warning',
        title: __('An error occurred when trying to display this embedded view:'),
        message: error.message,
      };
    },
    handleRateLimit(error) {
      const seconds = retryAfterSeconds(error);

      if (!this.autoRetried && seconds !== null && seconds <= AUTO_RETRY_MAX_SECONDS) {
        this.autoRetried = true;
        this.waitingToRetry = true;
        this.autoRetryTimeout = setTimeout(this.reload, seconds * 1000);
        return;
      }

      this.error = {
        variant: 'warning',
        title: this.$options.i18n.rateLimited,
        action: __('Retry'),
      };
    },
    showPageError(error) {
      switch (classifyGlqlError(error)) {
        case GLQL_ERROR_RATE_LIMITED:
          this.pageErrorTitle = this.$options.i18n.rateLimited;
          break;
        case GLQL_ERROR_QUERY_PAUSED:
          this.pageErrorTitle = this.$options.i18n.queryPaused;
          break;
        case GLQL_ERROR_TIMEOUT:
          this.pageErrorTitle = this.$options.i18n.timedOut;
          break;
        default:
          // The first page already ran the query, so a later page has no expected way to fail.
          Sentry.captureException(error);
          this.pageErrorTitle = s__(
            "Glql|The next page of this embedded view couldn't be loaded. Try again.",
          );
      }
    },
  },
  safeHtmlConfig: { ALLOWED_TAGS: ['code'] },
  i18n: {
    loadGlqlView: __('Load embedded view'),
    rateLimited: __('Embedded view was rate limited. Try again later.'),
    queryPaused: __(
      'This embedded view timed out too often and is paused for up to 15 minutes. Add filters to narrow it, or try again later.',
    ),
    timedOut: __('Embedded view timed out. Add more filters to reduce the number of results.'),
  },
  numGlqlBlocks: new Counter(MAX_GLQL_BLOCKS),
};
</script>
<template>
  <div data-testid="glql-facade" class="glql-facade gl-min-w-0 gl-grow">
    <template v-if="hasError">
      <gl-alert
        :variant="error.variant"
        class="!gl-my-3"
        :dismissible="false"
        :primary-button-text="error.action"
        @primary-action="reload"
      >
        {{ error.title }}
        <ul v-if="error.message" class="!gl-mb-0">
          <li v-safe-html:[$options.safeHtmlConfig]="renderMarkdown(error.message)"></li>
        </ul>
      </gl-alert>
    </template>

    <div v-if="hasError || showLoadBtn" class="markdown-code-block gl-relative">
      <pre :class="preClasses"><gl-button
        v-if="showLoadBtn"
        class="gl-font-regular gl-absolute gl-z-1 gl-top-2/4 gl-left-2/4"
        style="transform: translate(-50%, -50%)"
        :aria-label="$options.i18n.loadGlqlView"
        @click="showResolver = true"
      >{{ $options.i18n.loadGlqlView }}</gl-button><code :class="{ 'gl-opacity-2': showLoadBtn }" :inert="showLoadBtn">{{ queryYaml }}</code></pre>
    </div>
    <gl-intersection-observer v-else @appear.once="onAppear">
      <crud-component
        :title="title"
        :description="description"
        :count="itemsCount"
        is-collapsible
        :collapsed="isCollapsed"
        :show-zero-count="showZeroCount"
        class="!gl-mt-5"
        :body-class="{
          '!gl-m-0 !gl-p-0': data && data.count,
          '!gl-overflow-hidden': true,
        }"
        @collapsed="isCollapsed = true"
        @expanded="isCollapsed = false"
      >
        <template v-if="!title" #title>
          <div data-testid="title-skeleton-loader">
            <gl-skeleton-loader :lines="1" />
          </div>
        </template>

        <template #actions>
          <glql-actions
            :show-copy-contents="showCopyContentsAction"
            @view-source="viewSource"
            @copy-source="copySource"
            @copy-as-gfm="copyAsGFM"
            @reload="reload"
          />
        </template>

        <div :class="{ 'gl-px-5 gl-py-5': isInsetDisplay }" data-testid="glql-content">
          <div v-if="waitingToRetry" data-testid="retry-skeleton-loader">
            <gl-skeleton-loader />
          </div>
          <glql-resolver
            v-else-if="showResolver"
            ref="resolver"
            :key="`${retryCount}|${queryYaml}`"
            :glql-query="queryYaml"
            tracking-event-name="render_glql_block"
            @change="onResolverChange"
          />
        </div>

        <gl-alert
          v-if="pageErrorTitle"
          variant="warning"
          class="gl-m-5"
          data-testid="page-error-alert"
          @dismiss="pageErrorTitle = null"
        >
          {{ pageErrorTitle }}
        </gl-alert>

        <template v-if="showEmptyState" #empty>
          {{ __('No data found for this query.') }}
        </template>
      </crud-component>
      <glql-footnote v-if="!isCollapsed" />
    </gl-intersection-observer>
    <view-source-modal v-model="showSourceModal" :query="queryYaml" :title="title" />
  </div>
</template>

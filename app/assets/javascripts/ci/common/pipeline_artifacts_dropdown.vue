<script>
import {
  GlAlert,
  GlDisclosureDropdown,
  GlSearchBoxByType,
  GlLoadingIcon,
  GlTooltipDirective,
} from '@gitlab/ui';
import fuzzaldrinPlus from 'fuzzaldrin-plus';
import axios from '~/lib/utils/axios_utils';
import { downloadableArtifactsProjectPipelinePath } from '~/lib/utils/path_helpers/pipelines';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import Tracking from '~/tracking';
import { TRACKING_CATEGORIES } from '~/ci/constants';

export default {
  name: 'PipelineArtifactsDropdown',
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  components: {
    GlAlert,
    GlDisclosureDropdown,
    GlSearchBoxByType,
    GlLoadingIcon,
  },
  mixins: [Tracking.mixin()],
  props: {
    fullPath: {
      type: String,
      required: true,
    },
    pipelineId: {
      type: Number,
      required: true,
    },
  },
  data() {
    return {
      artifacts: [],
      hasError: false,
      isLoading: false,
      searchQuery: '',
    };
  },
  computed: {
    hasArtifacts() {
      return this.artifacts.length > 0;
    },
    filteredArtifacts() {
      return this.searchQuery.length > 0
        ? fuzzaldrinPlus.filter(this.artifacts, this.searchQuery, { key: 'name' })
        : this.artifacts;
    },
    items() {
      return this.filteredArtifacts.map(({ name, path }) => ({
        text: name,
        href: path,
        extraAttrs: {
          download: '',
          rel: 'nofollow',
          'data-testid': 'artifact-item',
        },
      }));
    },
  },
  watch: {
    pipelineId() {
      // The list belongs to the old pipeline, and so does any request in flight.
      this.requestId += 1;
      this.artifacts = [];
      this.hasError = false;
      this.isLoading = false;
    },
  },
  created() {
    this.requestId = 0;
  },
  methods: {
    async fetchArtifacts() {
      this.requestId += 1;
      const { requestId } = this;
      const isLatestRequest = () => requestId === this.requestId;

      this.hasError = false;
      this.isLoading = true;

      try {
        const { data } = await axios.get(
          downloadableArtifactsProjectPipelinePath(this.fullPath, this.pipelineId, {
            format: 'json',
          }),
        );
        if (isLatestRequest()) {
          this.artifacts = data.artifacts;
        }
      } catch (error) {
        if (isLatestRequest()) {
          this.hasError = true;
        }
        Sentry.captureException(error);
      } finally {
        if (isLatestRequest()) {
          this.isLoading = false;
        }
      }
    },
    onShown() {
      this.track('click_artifacts_dropdown', { label: TRACKING_CATEGORIES.table });
      // Refetch on each open, so a running pipeline shows its new artifacts.
      this.fetchArtifacts();
    },
    onHidden() {
      this.searchQuery = '';
    },
  },
};
</script>
<template>
  <gl-disclosure-dropdown
    v-gl-tooltip
    class="gl-text-left"
    :title="__('Download artifacts')"
    :toggle-text="__('Download artifacts')"
    :items="items"
    icon="download"
    placement="bottom-end"
    text-sr-only
    data-testid="pipeline-artifacts-dropdown"
    @shown="onShown"
    @hidden="onHidden"
  >
    <template #header>
      <div
        class="gl-flex gl-min-h-8 gl-items-center gl-border-b-1 gl-border-b-dropdown !gl-p-4 gl-text-sm gl-font-bold gl-text-strong gl-border-b-solid"
      >
        {{ __('Download artifacts') }}
      </div>
      <div v-if="hasArtifacts" class="gl-border-b-1 gl-border-b-dropdown gl-border-b-solid">
        <gl-search-box-by-type
          v-model.trim="searchQuery"
          :placeholder="__('Search artifacts')"
          borderless
          autofocus
        />
      </div>
      <gl-alert
        v-if="hasError"
        variant="danger"
        :dismissible="false"
        data-testid="artifacts-fetch-error"
      >
        {{ s__('Pipelines|Could not load artifacts.') }}
      </gl-alert>
    </template>

    <template #default>
      <gl-loading-icon v-if="isLoading && !hasArtifacts" class="gl-m-3" size="sm" />
      <p
        v-else-if="filteredArtifacts.length === 0 && (hasArtifacts || !hasError)"
        class="gl-m-0 gl-px-4 gl-py-3 gl-text-subtle"
        data-testid="artifacts-empty-message"
      >
        {{ __('No artifacts found') }}
      </p>
    </template>
  </gl-disclosure-dropdown>
</template>

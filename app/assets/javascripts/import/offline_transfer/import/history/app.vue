<script>
import { GlButton, GlEmptyState, GlLoadingIcon, GlTableLite } from '@gitlab/ui';
import EMPTY_STATE_SVG_URL from '@gitlab/svgs/dist/illustrations/status/status-nothing-md.svg';
import ERROR_STATE_SVG_URL from '@gitlab/svgs/dist/illustrations/status/status-fail-md.svg';
import { normalizeHeaders } from '@gitlab/frontend-utils';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { parseIntPagination } from '~/lib/utils/common_utils';
import { s__, __ } from '~/locale';
import { getOfflineImports } from '~/rest_api';
import TimeAgo from '~/vue_shared/components/time_ago_tooltip.vue';
import PaginationBar from '~/vue_shared/components/pagination_bar/pagination_bar.vue';
import ImportStatusBadge from './components/import_status_badge.vue';

const DEFAULT_PER_PAGE = 20;

export default {
  name: 'OfflineTransferImportHistoryApp',
  components: {
    ImportStatusBadge,
    GlButton,
    GlEmptyState,
    GlLoadingIcon,
    GlTableLite,
    PaginationBar,
    TimeAgo,
  },
  data() {
    return {
      loading: true,
      hasFetchError: false,
      offlineImports: [],
      perPage: DEFAULT_PER_PAGE,
      pageInfo: {},
    };
  },
  computed: {
    hasImports() {
      return this.offlineImports.length > 0;
    },
  },
  mounted() {
    this.loadImportHistory();
  },
  methods: {
    async loadImportHistory(page = 1) {
      this.loading = true;
      this.hasFetchError = false;

      try {
        const { data, headers } = await getOfflineImports({ page, per_page: this.perPage });
        this.offlineImports = data;
        this.pageInfo = parseIntPagination(normalizeHeaders(headers));
      } catch (error) {
        this.hasFetchError = true;
        Sentry.captureException(error);
      } finally {
        this.loading = false;
      }
    },
    setPageSize(perPage) {
      this.perPage = perPage;
      this.loadImportHistory();
    },
  },
  fields: [
    {
      key: 'bucket',
      label: s__('OfflineTransferImport|Source bucket'),
      thClass: '@md/panel:gl-w-3/10',
      tdClass: 'gl-wrap-anywhere',
    },
    {
      key: 'export_prefix',
      label: s__('OfflineTransferImport|Export prefix'),
      thClass: '@md/panel:gl-w-3/10',
      tdClass: 'gl-wrap-anywhere',
    },
    {
      key: 'created_at',
      label: __('Start date'),
      thClass: '@md/panel:gl-w-1/5',
    },
    {
      key: 'status',
      label: __('Status'),
      thClass: '@md/panel:gl-w-1/5',
    },
  ],
  EMPTY_STATE_SVG_URL,
  ERROR_STATE_SVG_URL,
};
</script>

<template>
  <div>
    <header class="gl-my-5">
      <h1 class="gl-heading-display">
        {{ s__('OfflineTransferImport|Offline import history') }}
      </h1>
    </header>

    <gl-loading-icon v-if="loading" size="lg" class="gl-mt-5" />

    <gl-empty-state
      v-else-if="hasFetchError"
      :svg-path="$options.ERROR_STATE_SVG_URL"
      :title="s__('OfflineTransferImport|Something went wrong retrieving offline import history')"
      :description="s__('OfflineTransferImport|Try again, or refresh the page.')"
      data-testid="import-history-fetch-error"
    >
      <template #actions>
        <gl-button variant="confirm" data-testid="retry-button" @click="loadImportHistory()">
          {{ __('Retry') }}
        </gl-button>
      </template>
    </gl-empty-state>

    <div v-else-if="hasImports">
      <gl-table-lite
        :fields="$options.fields"
        :items="offlineImports"
        stacked="md"
        data-testid="import-history-table"
        class="gl-w-full"
      >
        <template #cell(created_at)="{ value }">
          <time-ago :time="value" />
        </template>

        <template #cell(status)="{ value, item }">
          <import-status-badge :status="value" :has-failures="item.has_failures" />
        </template>
      </gl-table-lite>

      <pagination-bar
        :page-info="pageInfo"
        class="gl-m-0 gl-mt-3"
        @set-page="loadImportHistory"
        @set-page-size="setPageSize"
      />
    </div>

    <gl-empty-state
      v-else
      :svg-path="$options.EMPTY_STATE_SVG_URL"
      :title="s__('OfflineTransferImport|No history is available yet')"
      :description="
        s__('OfflineTransferImport|Groups imported through offline transfer appear here.')
      "
    />
  </div>
</template>

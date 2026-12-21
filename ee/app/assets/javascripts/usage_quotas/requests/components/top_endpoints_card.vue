<script>
import { GlCard, GlIcon, GlTable } from '@gitlab/ui';
import { formatNumber, s__ } from '~/locale';
import { ENDPOINT_GROUPS, PERIOD_DAYS, TOP_ENDPOINTS_LIMIT, TRAFFIC_CLASSES } from '../utils';

const TRAFFIC_CLASS_LABELS = {
  [TRAFFIC_CLASSES.API]: s__('UsageQuota|API'),
  [TRAFFIC_CLASSES.GIT]: s__('UsageQuota|Git'),
  [TRAFFIC_CLASSES.WEB]: s__('UsageQuota|Web'),
};

const ENDPOINT_GROUP_LABELS = {
  [ENDPOINT_GROUPS.OTHER_ENDPOINTS]: s__('UsageQuota|Other endpoints'),
};

export default {
  name: 'TopEndpointsCard',
  components: { GlCard, GlIcon, GlTable },
  props: {
    loading: {
      type: Boolean,
      required: false,
      default: false,
    },
    error: {
      type: Boolean,
      required: false,
      default: false,
    },
    endpoints: {
      type: Array,
      required: false,
      default: () => [],
    },
    endpointGroups: {
      type: Array,
      required: false,
      default: () => [],
    },
  },
  computed: {
    rows() {
      return [
        ...this.endpoints,
        ...this.endpointGroups.map((group) => ({ id: group.group, ...group })),
      ];
    },
  },
  methods: {
    formatCount(value) {
      return formatNumber(value, { notation: 'compact', maximumFractionDigits: 1 });
    },
    groupLabel({ group }) {
      return ENDPOINT_GROUP_LABELS[group];
    },
    sourceLabel(item) {
      return item.group ? '' : TRAFFIC_CLASS_LABELS[item.trafficClass];
    },
  },
  fields: [
    { key: 'path', label: s__('UsageQuota|Endpoint'), thClass: 'gl-w-1/2' },
    { key: 'trafficClass', label: s__('UsageQuota|Source') },
    {
      key: 'requestCount',
      label: s__('UsageQuota|Requests'),
      thAlignRight: true,
      tdClass: 'gl-text-right',
    },
    {
      key: 'wouldBlockCount',
      label: s__('UsageQuota|Would be blocked'),
      thAlignRight: true,
      tdClass: 'gl-text-right',
    },
  ],
  // The top endpoints plus the other endpoints, so the table keeps its height once the data arrives.
  skeletonRows: Array.from(
    { length: TOP_ENDPOINTS_LIMIT + Object.keys(ENDPOINT_GROUPS).length },
    (_, index) => ({ id: index }),
  ),
  tableClass: 'gl-mb-0 md:[&_tbody_tr:last-child_td]:!gl-border-b-0 [&_thead_th]:!gl-border-t-0',
  periodDays: PERIOD_DAYS,
  topEndpointsLimit: TOP_ENDPOINTS_LIMIT,
};
</script>

<template>
  <gl-card class="gl-mt-5" :aria-busy="loading" data-testid="requests-top-endpoints-card">
    <template #header>
      <h3 class="gl-heading-4 !gl-mb-0">{{ s__('UsageQuota|Top endpoints') }}</h3>
      <p
        class="gl-mb-0 gl-mt-1 gl-text-sm gl-text-subtle"
        data-testid="requests-top-endpoints-subtitle"
      >
        {{
          n__(
            'UsageQuota|The endpoint with the most requests, with the other endpoints grouped below.',
            'UsageQuota|The %d endpoints with the most requests, with the other endpoints grouped below.',
            $options.topEndpointsLimit,
          )
        }}
      </p>
    </template>

    <gl-table
      v-if="loading"
      :items="$options.skeletonRows"
      :fields="$options.fields"
      primary-key="id"
      stacked="md"
      :class="$options.tableClass"
      data-testid="requests-top-endpoints-skeleton"
    >
      <template #cell()>
        <div class="gl-animate-skeleton-loader gl-h-5 gl-rounded-base" aria-hidden="true"></div>
      </template>
    </gl-table>

    <div v-else-if="error" class="gl-flex gl-gap-2" data-testid="requests-top-endpoints-error">
      <gl-icon name="error" variant="danger" class="gl-flex-none" />
      <span class="gl-text-subtle">
        {{ s__('UsageQuota|Top endpoints could not be loaded. Refresh the page to try again.') }}
      </span>
    </div>

    <p
      v-else-if="!rows.length"
      class="gl-mb-0 gl-text-subtle"
      data-testid="requests-top-endpoints-empty"
    >
      {{
        n__(
          'UsageQuota|No requests in the last day.',
          'UsageQuota|No requests in the last %d days.',
          $options.periodDays,
        )
      }}
    </p>

    <gl-table
      v-else
      :items="rows"
      :fields="$options.fields"
      primary-key="id"
      stacked="md"
      :class="$options.tableClass"
      data-testid="requests-top-endpoints-table"
    >
      <template #cell(path)="{ item }">
        <template v-if="item.group">{{ groupLabel(item) }}</template>
        <span v-else class="gl-font-monospace gl-text-sm">{{ item.path }}</span>
      </template>

      <template #cell(trafficClass)="{ item }">{{ sourceLabel(item) }}</template>

      <template #cell(requestCount)="{ item }">{{ formatCount(item.requestCount) }}</template>

      <template #cell(wouldBlockCount)="{ item }">
        <span
          v-if="item.wouldBlockCount > 0"
          class="gl-inline-flex gl-items-center gl-gap-2"
          data-testid="requests-top-endpoints-would-block"
        >
          {{ formatCount(item.wouldBlockCount) }}
          <gl-icon name="warning" variant="warning" />
        </span>
        <template v-else>{{ formatCount(item.wouldBlockCount) }}</template>
      </template>
    </gl-table>
  </gl-card>
</template>

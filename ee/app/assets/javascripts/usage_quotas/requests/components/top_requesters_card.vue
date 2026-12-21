<script>
import { GlCard, GlIcon, GlLink, GlTable } from '@gitlab/ui';
import { formatNumber, s__ } from '~/locale';
import {
  getRequesterGroups,
  PERIOD_DAYS,
  REQUESTER_GROUPS,
  REQUESTER_TYPES,
  TOP_REQUESTERS_LIMIT,
  USER_TYPES,
} from '../utils';

const REQUESTER_TYPE_LABELS = {
  [USER_TYPES.HUMAN]: s__('UsageQuota|User'),
  [USER_TYPES.SERVICE_ACCOUNT]: s__('UsageQuota|Service account'),
  [USER_TYPES.PROJECT_BOT]: s__('UsageQuota|Access token'),
  [REQUESTER_TYPES.DEPLOY_TOKEN]: s__('UsageQuota|Deploy token'),
};

const REQUESTER_GROUP_LABELS = {
  [REQUESTER_GROUPS.OTHER_MEMBERS]: s__('UsageQuota|Other members'),
  [REQUESTER_GROUPS.NON_MEMBERS]: s__('UsageQuota|Non-members'),
  [REQUESTER_GROUPS.ANONYMOUS]: s__('UsageQuota|Anonymous'),
};

export default {
  name: 'TopRequestersCard',
  components: { GlCard, GlIcon, GlLink, GlTable },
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
    requesters: {
      type: Array,
      required: false,
      default: () => [],
    },
    requesterGroups: {
      type: Array,
      required: false,
      default: () => [],
    },
  },
  computed: {
    rows() {
      return [
        ...this.requesters,
        ...getRequesterGroups(this.requesterGroups).map((group) => ({ id: group.group, ...group })),
      ];
    },
  },
  methods: {
    formatCount(value) {
      return formatNumber(value, { notation: 'compact', maximumFractionDigits: 1 });
    },
    displayName(item) {
      return item.group ? REQUESTER_GROUP_LABELS[item.group] : item.name;
    },
    typeLabel(item) {
      if (item.group) return '';

      const type = item.requesterType === REQUESTER_TYPES.USER ? item.userType : item.requesterType;

      return REQUESTER_TYPE_LABELS[type] ?? s__('UsageQuota|GitLab bot');
    },
  },
  fields: [
    { key: 'name', label: s__('UsageQuota|Name'), thClass: 'gl-w-1/3' },
    { key: 'type', label: s__('UsageQuota|Type') },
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
  // The named requesters plus every group, so the table keeps its height once the data arrives.
  skeletonRows: Array.from(
    { length: TOP_REQUESTERS_LIMIT + Object.keys(REQUESTER_GROUPS).length },
    (_, index) => ({ id: index }),
  ),
  tableClass: 'gl-mb-0 md:[&_tbody_tr:last-child_td]:!gl-border-b-0 [&_thead_th]:!gl-border-t-0',
  periodDays: PERIOD_DAYS,
  topRequestersLimit: TOP_REQUESTERS_LIMIT,
};
</script>

<template>
  <gl-card class="gl-mt-5" :aria-busy="loading" data-testid="requests-top-requesters-card">
    <template #header>
      <h3 class="gl-heading-4 !gl-mb-0">{{ s__('UsageQuota|Top users and tokens') }}</h3>
      <p
        class="gl-mb-0 gl-mt-1 gl-text-sm gl-text-subtle"
        data-testid="requests-top-requesters-subtitle"
      >
        {{
          n__(
            'UsageQuota|The user or token with the most requests, with the other requesters grouped below. Pipeline requests count under the user who started the pipeline.',
            'UsageQuota|The %d users and tokens with the most requests, with the other requesters grouped below. Pipeline requests count under the user who started the pipeline.',
            $options.topRequestersLimit,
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
      data-testid="requests-top-requesters-skeleton"
    >
      <template #cell()>
        <div class="gl-animate-skeleton-loader gl-h-5 gl-rounded-base" aria-hidden="true"></div>
      </template>
    </gl-table>

    <div v-else-if="error" class="gl-flex gl-gap-2" data-testid="requests-top-requesters-error">
      <gl-icon name="error" variant="danger" class="gl-flex-none" />
      <span class="gl-text-subtle">
        {{
          s__('UsageQuota|Top users and tokens could not be loaded. Refresh the page to try again.')
        }}
      </span>
    </div>

    <p
      v-else-if="!rows.length"
      class="gl-mb-0 gl-text-subtle"
      data-testid="requests-top-requesters-empty"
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
      data-testid="requests-top-requesters-table"
    >
      <template #cell(name)="{ item }">
        <gl-link v-if="item.webPath" :href="item.webPath">{{ displayName(item) }}</gl-link>
        <template v-else>{{ displayName(item) }}</template>
      </template>

      <template #cell(type)="{ item }">{{ typeLabel(item) }}</template>

      <template #cell(requestCount)="{ item }">{{ formatCount(item.requestCount) }}</template>

      <template #cell(wouldBlockCount)="{ item }">
        <span
          v-if="item.wouldBlockCount > 0"
          class="gl-inline-flex gl-items-center gl-gap-2"
          data-testid="requests-top-requesters-would-block"
        >
          {{ formatCount(item.wouldBlockCount) }}
          <gl-icon name="warning" variant="warning" />
        </span>
        <template v-else>{{ formatCount(item.wouldBlockCount) }}</template>
      </template>
    </gl-table>
  </gl-card>
</template>

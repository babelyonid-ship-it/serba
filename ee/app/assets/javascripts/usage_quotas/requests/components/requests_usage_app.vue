<script>
import getRequestsUsage from '../graphql/queries/get_requests_usage.query.graphql';
import {
  getBusiest,
  getPeriod,
  sumRequests,
  TOP_ENDPOINTS_LIMIT,
  TOP_REQUESTERS_LIMIT,
} from '../utils';
import PeriodBanner from './period_banner.vue';
import RequestsPerDayChart from './requests_per_day_chart.vue';
import StatusCard from './status_card.vue';
import TopEndpointsCard from './top_endpoints_card.vue';
import TopRequestersCard from './top_requesters_card.vue';

export default {
  name: 'RequestsUsageApp',
  components: {
    PeriodBanner,
    RequestsPerDayChart,
    StatusCard,
    TopEndpointsCard,
    TopRequestersCard,
  },
  inject: ['fullPath'],
  data() {
    return {
      usage: null,
      hasError: false,
    };
  },
  apollo: {
    usage: {
      query: getRequestsUsage,
      variables() {
        return {
          fullPath: this.fullPath,
          topRequestersLimit: TOP_REQUESTERS_LIMIT,
          topEndpointsLimit: TOP_ENDPOINTS_LIMIT,
        };
      },
      update: (data) => data.requestsUsage,
      error() {
        this.hasError = true;
      },
    },
  },
  computed: {
    isLoading() {
      return this.$apollo.queries.usage.loading;
    },
    // Only the days of the period, so the card's totals match the bars of the chart.
    requestsPerDay() {
      const { start, end } = getPeriod();
      return (this.usage?.requestsPerDay ?? []).filter(({ date }) => date >= start && date <= end);
    },
    totals() {
      return sumRequests(this.requestsPerDay);
    },
    topRequesters() {
      return this.usage?.topRequesters?.nodes ?? [];
    },
    requesterGroups() {
      return this.usage?.topRequesters?.groups ?? [];
    },
    topEndpoints() {
      return this.usage?.topEndpoints?.nodes ?? [];
    },
    endpointGroups() {
      return this.usage?.topEndpoints?.groups ?? [];
    },
    busiestMinute() {
      return getBusiest(this.usage?.busiestMinutes ?? []);
    },
    busiestHour() {
      return getBusiest(this.usage?.busiestHours ?? []);
    },
  },
};
</script>

<template>
  <section class="gl-py-5">
    <period-banner :loading="isLoading" :updated-at="usage?.updatedAt ?? ''" />

    <status-card
      :loading="isLoading"
      :error="hasError"
      :plan-name="usage?.planName ?? ''"
      :request-count="totals.requestCount"
      :would-block-count="totals.wouldBlockCount"
      :busiest-minute="busiestMinute"
      :busiest-hour="busiestHour"
    />

    <requests-per-day-chart :loading="isLoading" :error="hasError" :days="requestsPerDay" />

    <top-requesters-card
      :loading="isLoading"
      :error="hasError"
      :requesters="topRequesters"
      :requester-groups="requesterGroups"
    />

    <top-endpoints-card
      :loading="isLoading"
      :error="hasError"
      :endpoints="topEndpoints"
      :endpoint-groups="endpointGroups"
    />
  </section>
</template>

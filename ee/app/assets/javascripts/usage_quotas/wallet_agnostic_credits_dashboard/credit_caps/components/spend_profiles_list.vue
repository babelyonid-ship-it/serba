<script>
import { GlAlert, GlBadge, GlButton, GlTable } from '@gitlab/ui';
import { logError } from '~/lib/logger';
import { captureException } from '~/sentry/sentry_browser_wrapper';
import { __, s__, n__, sprintf, formatNumber } from '~/locale';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import getSpendProfilesQuery from '../graphql/get_spend_profiles.query.graphql';
import CreateSpendProfileModal from './create_spend_profile_modal.vue';

export default {
  name: 'CreditCapsSpendProfilesList',
  fields: [
    { key: 'name', label: s__('SpendProfiles|Name') },
    { key: 'sharedCap', label: s__('SpendProfiles|Monthly shared cap') },
    { key: 'sharedCreditsUsed', label: s__('SpendProfiles|Credits used') },
    { key: 'membersCount', label: s__('SpendProfiles|Members') },
  ],
  components: {
    CreateSpendProfileModal,
    CrudComponent,
    GlAlert,
    GlBadge,
    GlButton,
    GlTable,
  },
  inject: {
    namespacePath: {
      default: null,
    },
    organizationId: {
      default: null,
    },
  },
  data() {
    return {
      spendProfiles: null,
      hasError: false,
      isCreateModalVisible: false,
    };
  },
  apollo: {
    spendProfiles: {
      query: getSpendProfilesQuery,
      variables() {
        return { namespacePath: this.namespacePath, organizationId: this.organizationId };
      },
      update({ subscriptionUsage }) {
        return subscriptionUsage?.budgetCaps?.spendProfiles ?? null;
      },
      error(error) {
        this.hasError = true;
        logError(error);
        captureException(error);
      },
    },
  },
  computed: {
    isLoading() {
      return this.$apollo.queries.spendProfiles.loading;
    },
  },
  methods: {
    formatNumber,
    onSpendProfileCreated() {
      this.hasError = false;
      this.$apollo.queries.spendProfiles.refetch();
    },
    membersCountText(profile) {
      if (profile.isDefault) return __('—');
      if (profile.membersCount === null) return __('—');
      return n__('%d member', '%d members', profile.membersCount);
    },
    sharedCapText(profile) {
      if (!profile.sharedCapEnabled) return s__('SpendProfiles|Off');
      if (profile.sharedCap === null) return s__('SpendProfiles|No cap');
      return sprintf(
        n__('SpendProfiles|%{count} credit', 'SpendProfiles|%{count} credits', profile.sharedCap),
        { count: formatNumber(profile.sharedCap) },
      );
    },
  },
};
</script>

<template>
  <div>
    <crud-component
      :title="s__('SpendProfiles|Spend profiles')"
      :is-loading="isLoading"
      data-testid="spend-profiles-card"
    >
      <template #actions>
        <gl-button
          size="small"
          data-testid="new-spend-profile-button"
          @click="isCreateModalVisible = true"
        >
          {{ s__('SpendProfiles|New spend profile') }}
        </gl-button>
      </template>

      <gl-alert
        v-if="hasError"
        variant="danger"
        :dismissible="false"
        data-testid="spend-profiles-error-alert"
      >
        {{ s__('SpendProfiles|An error occurred while fetching spend profiles.') }}
      </gl-alert>

      <gl-table
        v-else-if="spendProfiles"
        :items="spendProfiles"
        :fields="$options.fields"
        :empty-text="s__('SpendProfiles|No spend profiles found.')"
        show-empty
        data-testid="spend-profiles-table"
      >
        <template #cell(name)="{ item }">
          <span>{{ item.name }}</span>
          <gl-badge v-if="item.isDefault" variant="neutral" size="sm" class="gl-ml-2">
            {{ s__('SpendProfiles|Default') }}
          </gl-badge>
        </template>

        <template #cell(sharedCap)="{ item }">
          {{ sharedCapText(item) }}
        </template>

        <template #cell(sharedCreditsUsed)="{ item }">
          {{ item.sharedCreditsUsed != null ? formatNumber(item.sharedCreditsUsed) : __('—') }}
        </template>

        <template #cell(membersCount)="{ item }">
          {{ membersCountText(item) }}
        </template>
      </gl-table>
    </crud-component>

    <create-spend-profile-modal
      :visible="isCreateModalVisible"
      @hidden="isCreateModalVisible = false"
      @saved="onSpendProfileCreated"
    />
  </div>
</template>

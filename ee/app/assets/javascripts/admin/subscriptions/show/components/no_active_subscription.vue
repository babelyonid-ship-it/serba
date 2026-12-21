<script>
import UpgradePlanHeader from 'ee/vue_shared/subscription/components/upgrade_plan_header.vue';
import CurrentPlanHeader from 'ee/vue_shared/subscription/components/current_plan_header.vue';
import { glListenersMixin } from '~/lib/utils/vue3compat/gl_listeners_mixin';
import CreditPurchaseCard from './credit_purchase_card.vue';
import FutureDatedLicenseAlert from './future_dated_license_alert.vue';
import SubscriptionActivationCard from './subscription_activation_card.vue';
import SubscriptionDetailsHistory from './subscription_details_history.vue';

export default {
  name: 'NoActiveSubscription',
  components: {
    CreditPurchaseCard,
    CurrentPlanHeader,
    UpgradePlanHeader,
    FutureDatedLicenseAlert,
    SubscriptionActivationCard,
    SubscriptionDetailsHistory,
  },
  mixins: [glListenersMixin],
  inject: ['freeTrialPath', 'groupsCount', 'projectsCount', 'usersCount'],
  props: {
    subscriptionList: {
      type: Array,
      required: true,
    },
  },
  computed: {
    hasItems() {
      return Boolean(this.subscriptionList.length);
    },
  },
};
</script>

<template>
  <div class="gl-flex gl-flex-col gl-gap-5">
    <div class="gl-flex gl-flex-col md:gl-flex-row">
      <current-plan-header
        :seats-in-use="usersCount"
        :total-projects="projectsCount"
        :total-groups="groupsCount"
        :trial-active="false"
        :is-saas="false"
      />

      <upgrade-plan-header
        :trial-active="false"
        :trial-expired="false"
        :start-trial-path="freeTrialPath"
        :can-access-duo-chat="false"
        :is-saas="false"
      />
    </div>

    <credit-purchase-card />

    <subscription-activation-card v-on="glListeners()" />

    <future-dated-license-alert :subscription-list="subscriptionList" class="gl-mt-5" />

    <div v-if="hasItems" class="gl-col-12">
      <subscription-details-history :subscription-list="subscriptionList" />
    </div>
  </div>
</template>

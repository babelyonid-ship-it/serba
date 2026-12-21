<script>
import { GlCard, GlProgressBar } from '@gitlab/ui';
import { n__, s__, sprintf } from '~/locale';
import { formatNumber } from '../../../usage_billing/utils';

export default {
  name: 'DailyCapCard',
  components: {
    GlCard,
    GlProgressBar,
  },
  props: {
    creditsUsed: {
      type: Number,
      required: true,
    },
    limit: {
      type: Number,
      required: true,
    },
  },
  computed: {
    formattedUsage() {
      return sprintf(
        n__(
          'UsageBilling|%{creditsUsed} / %{limit} credit',
          'UsageBilling|%{creditsUsed} / %{limit} credits',
          this.limit,
        ),
        { creditsUsed: formatNumber(this.creditsUsed), limit: formatNumber(this.limit) },
      );
    },
    isCapReached() {
      return this.creditsUsed >= this.limit;
    },
    // Usage can pass the cap: enforcement runs on usage data that is not real time.
    progressValue() {
      if (this.limit <= 0) return 100;

      return Math.min(100, (this.creditsUsed / this.limit) * 100);
    },
    progressVariant() {
      return this.isCapReached ? 'danger' : 'default';
    },
    // A cap of 0 blocks all usage, so the daily reset never unblocks the user.
    hint() {
      if (this.limit <= 0) {
        return s__('UsageBilling|Daily cap is 0, so you cannot use GitLab Credits in this group.');
      }

      return s__('UsageBilling|Daily cap. Resets at 00:00 UTC.');
    },
  },
};
</script>

<template>
  <gl-card data-testid="daily-cap-card" class="gl-max-w-1/2 gl-flex-1" body-class="gl-p-4">
    <div class="gl-heading-scale-600 gl-mb-3 gl-font-bold" data-testid="daily-cap-usage">
      {{ formattedUsage }}
    </div>
    <gl-progress-bar
      :value="progressValue"
      :variant="progressVariant"
      :aria-label="s__('UsageBilling|Daily cap used')"
      class="gl-mb-3"
    />
    <div class="gl-font-bold">
      <p class="gl-my-0">{{ s__('UsageBilling|Credits used today') }}</p>
      <p class="gl-my-0 gl-text-sm gl-text-subtle">
        {{ hint }}
      </p>
    </div>
  </gl-card>
</template>

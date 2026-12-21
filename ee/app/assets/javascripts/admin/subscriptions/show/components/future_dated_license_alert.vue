<script>
import { GlAlert, GlSprintf } from '@gitlab/ui';
import { minBy } from 'lodash-es';
import { isInFuture } from '~/lib/utils/datetime/date_calculation_utility';
import { instanceHasFutureLicenseBanner } from '../constants';

export default {
  name: 'FutureDatedLicenseAlert',
  components: {
    GlAlert,
    GlSprintf,
  },
  i18n: {
    instanceHasFutureLicenseBanner,
  },
  props: {
    subscriptionList: {
      type: Array,
      required: true,
    },
  },
  computed: {
    nextFutureDatedLicenseDate() {
      const futureItems = this.subscriptionList.filter((license) =>
        isInFuture(new Date(license.startsAt)),
      );
      const nextFutureDatedItem = minBy(futureItems, (license) => new Date(license.startsAt));
      return nextFutureDatedItem?.startsAt;
    },
  },
};
</script>

<template>
  <gl-alert
    v-if="nextFutureDatedLicenseDate"
    :title="$options.i18n.instanceHasFutureLicenseBanner.title"
    :dismissible="false"
    variant="info"
    data-testid="subscription-future-licenses-alert"
  >
    <gl-sprintf :message="$options.i18n.instanceHasFutureLicenseBanner.message">
      <template #date>
        <span class="gl-whitespace-nowrap">{{ nextFutureDatedLicenseDate }}</span>
      </template>
    </gl-sprintf>
  </gl-alert>
</template>

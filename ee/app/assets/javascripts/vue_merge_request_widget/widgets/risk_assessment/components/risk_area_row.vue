<script>
import {
  GlAnimatedChevronLgDownUpIcon,
  GlBadge,
  GlButton,
  GlIcon,
  GlTooltipDirective,
} from '@gitlab/ui';
import { uniqueId } from 'lodash-es';
import { s__, sprintf } from '~/locale';
import { SEVERITY_LABELS } from 'ee/vue_shared/components/severity_meter/constants';
import { LAYER_NOTES, LEVEL_BADGE_VARIANTS } from '../constants';
import { formatFilesCount } from '../utils';

export default {
  name: 'RiskAreaRow',
  components: { GlAnimatedChevronLgDownUpIcon, GlBadge, GlButton, GlIcon },
  directives: { GlTooltip: GlTooltipDirective },
  props: {
    area: {
      type: Object,
      required: true,
    },
  },
  data() {
    return {
      isOpen: false,
      detailsId: uniqueId('risk-area-details-'),
    };
  },
  computed: {
    isFailClosed() {
      return !this.area.assessedRiskLevel;
    },
    levelNote() {
      if (this.isFailClosed) {
        return s__(
          "RiskAssessment|GitLab Duo didn't return a risk level, so this area is set to the highest level.",
        );
      }
      if (this.area.assessedRiskLevel !== this.area.riskLevel) {
        return sprintf(
          s__(
            'RiskAssessment|GitLab Duo assessed it as %{assessed}. The minimum level of the area raises it to %{minimum}.',
          ),
          {
            assessed: SEVERITY_LABELS[this.area.assessedRiskLevel],
            minimum: SEVERITY_LABELS[this.area.riskLevel],
          },
          false,
        );
      }
      return '';
    },
    layerNote() {
      return LAYER_NOTES[this.area.layer];
    },
    filesText() {
      return formatFilesCount(this.area.filesCount);
    },
    toggleLabel() {
      return sprintf(
        this.isOpen
          ? s__('RiskAssessment|Hide details for %{area}')
          : s__('RiskAssessment|Show details for %{area}'),
        { area: this.area.name },
        false,
      );
    },
    badgeVariant() {
      return LEVEL_BADGE_VARIANTS[this.area.riskLevel];
    },
  },
  SEVERITY_LABELS,
};
</script>

<template>
  <li class="gl-border-b gl-py-3 first:gl-pt-0 last:gl-border-b-0 last:gl-pb-0">
    <div class="gl-flex gl-items-start gl-gap-3">
      <gl-badge :variant="badgeVariant" class="gl-w-10 gl-shrink-0 gl-justify-center">
        {{ $options.SEVERITY_LABELS[area.riskLevel] }}
      </gl-badge>
      <p class="gl-mb-0 gl-min-w-0 gl-grow" :class="{ 'gl-truncate': !isOpen }">
        <strong>{{ area.name }}</strong>
        <span v-if="area.reason" class="gl-text-subtle">&middot; {{ area.reason }}</span>
      </p>
      <gl-button
        v-gl-tooltip
        category="tertiary"
        size="small"
        :title="toggleLabel"
        :aria-label="toggleLabel"
        :aria-expanded="String(isOpen)"
        :aria-controls="detailsId"
        class="btn-icon gl-shrink-0"
        data-testid="risk-area-toggle"
        @click="isOpen = !isOpen"
      >
        <gl-animated-chevron-lg-down-up-icon :is-on="isOpen" variant="default" />
      </gl-button>
    </div>

    <div
      v-show="isOpen"
      :id="detailsId"
      class="gl-ml-11 gl-text-sm"
      data-testid="risk-area-details"
    >
      <p v-if="levelNote" class="gl-mb-1 gl-flex gl-items-center gl-gap-2">
        <gl-icon
          v-if="isFailClosed"
          name="warning"
          :size="12"
          class="gl-shrink-0 gl-text-warning"
        />
        {{ levelNote }}
      </p>
      <p class="gl-mb-1 gl-text-subtle">{{ layerNote }}</p>
      <p v-if="area.filesCount != null" class="gl-mb-0 gl-text-subtle">{{ filesText }}</p>
    </div>
  </li>
</template>

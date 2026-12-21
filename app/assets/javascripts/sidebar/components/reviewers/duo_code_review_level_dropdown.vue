<script>
import { GlBadge, GlDisclosureDropdown } from '@gitlab/ui';
import { defineAsyncComponent } from 'vue';
import { uniqueId } from 'lodash-es';
import { s__, sprintf } from '~/locale';
import { DUO_CODE_REVIEW_LEVELS } from '../../constants';

export default {
  name: 'DuoCodeReviewLevelDropdown',
  components: {
    GlBadge,
    GlDisclosureDropdown,
    DuoStandardReviewPopover: defineAsyncComponent(
      () => import('ee_component/sidebar/components/reviewers/duo_standard_review_popover.vue'),
    ),
  },
  props: {
    lastLevel: {
      type: String,
      required: false,
      default: null,
    },
    defaultLevel: {
      type: String,
      required: true,
    },
    disabled: {
      type: Boolean,
      required: false,
      default: false,
    },
    showStandardPromo: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  emits: ['select', 'shown'],
  data() {
    return {
      toggleId: uniqueId('duo-code-review-level-toggle-'),
      promoDescriptionId: uniqueId('duo-code-review-level-promo-'),
    };
  },
  computed: {
    levelText() {
      return DUO_CODE_REVIEW_LEVELS[this.lastLevel || this.defaultLevel].text;
    },
    toggleAriaLabel() {
      return sprintf(s__('DuoCodeReview|Review level: %{level}'), { level: this.levelText });
    },
    items() {
      return Object.entries(DUO_CODE_REVIEW_LEVELS).map(([level, { text, description }]) => ({
        text,
        description,
        badges: [
          level === 'STANDARD' && s__('DuoCodeReview|Beta'),
          level === this.lastLevel && s__('DuoCodeReview|Last run'),
          level === this.defaultLevel && s__('DuoCodeReview|Default'),
        ].filter(Boolean),
        action: () => this.$emit('select', level),
      }));
    },
  },
  watch: {
    showStandardPromo: 'syncPromoDescription',
  },
  mounted() {
    this.syncPromoDescription();
  },
  methods: {
    // The hotspot has no text, so the toggle carries the "new" message as its description.
    syncPromoDescription() {
      this.$nextTick(() => {
        const toggle = document.getElementById(this.toggleId);
        if (!toggle) return;
        if (this.showStandardPromo) {
          toggle.setAttribute('aria-describedby', this.promoDescriptionId);
        } else {
          toggle.removeAttribute('aria-describedby');
        }
      });
    },
    toggleTarget() {
      return document.getElementById(this.toggleId);
    },
  },
};
</script>

<template>
  <span class="gl-relative gl-inline-flex">
    <gl-disclosure-dropdown
      :items="items"
      :toggle-id="toggleId"
      :toggle-text="levelText"
      :toggle-aria-label="toggleAriaLabel"
      :disabled="disabled"
      category="tertiary"
      size="small"
      toggle-class="!gl-text-subtle"
      positioning-strategy="fixed"
      @shown="$emit('shown')"
    >
      <template #header>
        <div
          class="gl-border-b-1 gl-border-b-dropdown-divider gl-p-3 gl-text-sm gl-font-bold gl-text-strong gl-border-b-solid"
        >
          {{ s__('DuoCodeReview|Review level') }}
        </div>
      </template>
      <template #list-item="{ item }">
        <span class="gl-flex gl-items-center gl-gap-2 gl-font-bold">
          {{ item.text }}
          <gl-badge v-for="badge in item.badges" :key="badge" variant="neutral">{{
            badge
          }}</gl-badge>
        </span>
        <span class="gl-block gl-text-sm gl-text-subtle">{{ item.description }}</span>
      </template>
    </gl-disclosure-dropdown>
    <template v-if="showStandardPromo">
      <span
        class="gl-pointer-events-none gl-absolute gl-right-1 gl-top-1"
        aria-hidden="true"
        data-testid="duo-standard-review-hotspot"
      >
        <span class="hotspot-pulse gl-block"></span>
      </span>
      <span :id="promoDescriptionId" class="gl-sr-only">{{
        s__('DuoCodeReview|New: Standard reviews are available in beta.')
      }}</span>
      <duo-standard-review-popover :target="toggleTarget" />
    </template>
  </span>
</template>

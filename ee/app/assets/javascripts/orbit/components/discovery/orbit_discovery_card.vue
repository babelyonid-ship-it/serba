<script>
import { nextTick } from 'vue';
import { GlButton, GlCard, GlIntersectionObserver, GlTooltipDirective } from '@gitlab/ui';
import { TRACKING_CONTEXT_SCHEMA } from '~/experimentation/constants';
import Tracking from '~/tracking';
import { mergeUrlParams } from '~/lib/utils/url_utility';
import { DISCOVERY_SOURCE_PARAM } from './constants';

const FOCUSABLE_SELECTOR =
  'a[href]:not([tabindex="-1"]), button:not([disabled]):not([tabindex="-1"]), input:not([disabled]):not([tabindex="-1"]), select:not([disabled]):not([tabindex="-1"]), textarea:not([disabled]):not([tabindex="-1"]), [tabindex]:not([tabindex="-1"])';

export default {
  name: 'OrbitDiscoveryCard',
  components: { GlButton, GlCard, GlIntersectionObserver },
  directives: { GlTooltip: GlTooltipDirective },
  // The events carry the context of the experiment, which internal events do not take.
  mixins: [Tracking.mixin()],
  props: {
    text: {
      type: String,
      required: true,
    },
    setUpPath: {
      type: String,
      required: true,
    },
    page: {
      type: String,
      required: true,
    },
    // The server assigns the variant after the page has loaded, so it is not in `gl.experiments`.
    experimentContext: {
      type: Object,
      required: true,
    },
  },
  emits: ['dismiss'],
  computed: {
    setUpHref() {
      return mergeUrlParams({ [DISCOVERY_SOURCE_PARAM]: this.page }, this.setUpPath);
    },
  },
  methods: {
    trackCardEvent(action) {
      this.track(action, {
        label: this.page,
        context: { schema: TRACKING_CONTEXT_SCHEMA, data: this.experimentContext },
      });
    },
    trackView() {
      this.trackCardEvent('view_orbit_discovery_card');
    },
    trackSetUp() {
      this.trackCardEvent('click_set_up_on_orbit_discovery_card');
    },
    // Dismissing removes the card, so keyboard focus moves on instead of going back to the top of the page.
    async dismiss() {
      this.trackCardEvent('dismiss_orbit_discovery_card');
      const next = this.findNextFocusable();
      this.$emit('dismiss');

      await nextTick();
      next?.focus();
    },
    findNextFocusable() {
      const focusable = Array.from(document.querySelectorAll(FOCUSABLE_SELECTOR));
      const lastInCard = focusable.findLast((el) => this.$el.contains(el));

      return focusable
        .slice(focusable.indexOf(lastInCard) + 1)
        .find(
          (el) =>
            !el.matches(':disabled') &&
            el.getAttribute('aria-disabled') !== 'true' &&
            (el.checkVisibility?.({ visibilityProperty: true }) ?? true),
        );
    },
  },
};
</script>

<template>
  <!-- Hidden in print: print styles hide buttons, which would leave the text with no action. -->
  <gl-intersection-observer class="print:gl-hidden" @appear.once="trackView">
    <gl-card body-class="gl-bg-strong">
      <!-- The dismiss button comes last for the keyboard, and stays at the top right on screen. -->
      <div class="gl-flex gl-flex-wrap gl-items-start gl-justify-between gl-gap-x-3">
        <h3
          class="gl-order-1 gl-m-0 gl-min-w-0 gl-flex-1 gl-text-base gl-font-normal gl-leading-reset gl-text-default"
          data-testid="orbit-discovery-card-text"
        >
          {{ text }}
        </h3>
        <div class="gl-order-3 gl-mt-3 gl-basis-full">
          <gl-button
            class="gl-max-w-full"
            :href="setUpHref"
            data-testid="orbit-discovery-card-set-up"
            @click="trackSetUp"
          >
            {{ s__('Orbit|Set up GitLab Orbit') }}
          </gl-button>
        </div>
        <!-- The negative margin keeps the button centered on the first line of text. -->
        <gl-button
          v-gl-tooltip
          class="gl-order-2 -gl-my-2 gl-shrink-0"
          :title="__('Dismiss')"
          :aria-label="s__('Orbit|Dismiss GitLab Orbit offer')"
          icon="close"
          category="tertiary"
          data-testid="orbit-discovery-card-dismiss"
          @click="dismiss"
        />
      </div>
    </gl-card>
  </gl-intersection-observer>
</template>

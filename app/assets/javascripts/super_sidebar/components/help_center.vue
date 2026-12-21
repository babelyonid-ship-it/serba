<script>
import { defineAsyncComponent } from 'vue';
import { GlDisclosureDropdown, GlLoadingIcon, GlNavItem, GlTooltipDirective } from '@gitlab/ui';
import HelpCenterUpgradeSubscription from 'ee_component/super_sidebar/components/help_center_upgrade_subscription.vue';
import { __ } from '~/locale';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import Tracking from '~/tracking';

const HelpCenterContent = defineAsyncComponent({
  loader: () =>
    import(/* webpackChunkName: 'super_sidebar_help_center_content' */ './help_center_content.vue'),
  onError(error, _retry, fail) {
    Sentry.captureException(error, { tags: { feature_category: 'navigation' } });
    fail();
  },
});

export default {
  name: 'HelpCenter',
  components: {
    GlDisclosureDropdown,
    GlLoadingIcon,
    GlNavItem,
    HelpCenterContent,
    HelpCenterUpgradeSubscription,
  },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  mixins: [Tracking.mixin({ property: 'nav_help_menu' })],
  i18n: {
    help: __('Help'),
  },
  inject: ['isIconOnly'],
  props: {
    sidebarData: {
      type: Object,
      required: true,
    },
  },
  data() {
    return {
      menuLoaded: false,
      menuReady: false,
      menuLoadError: false,
    };
  },
  computed: {
    showUpgradeSubscription() {
      return Boolean(this.sidebarData.free_group_upgrade_link);
    },
  },
  errorCaptured(_error, vm) {
    if (vm?.$?.type !== HelpCenterContent) return true;
    this.menuLoaded = false;
    this.menuReady = false;
    this.menuLoadError = true;
    return false;
  },
  methods: {
    onShow() {
      this.menuLoadError = false;
      this.menuLoaded = true;
      this.trackDropdownToggle(true);
    },
    trackDropdownToggle(show) {
      this.track('click_toggle', {
        label: show ? 'show_help_dropdown' : 'hide_help_dropdown',
      });
    },
  },
};
</script>

<template>
  <div class="gl-flex gl-flex-col gl-gap-2">
    <help-center-upgrade-subscription
      v-if="showUpgradeSubscription"
      :upgrade-link="sidebarData.free_group_upgrade_link"
    />

    <gl-disclosure-dropdown
      class="super-sidebar-help-center-dropdown"
      block
      @shown="onShow"
      @hidden="trackDropdownToggle(false)"
    >
      <template #toggle="{ accessibilityAttributes }">
        <gl-nav-item
          v-gl-tooltip.right="isIconOnly ? $options.i18n.help : ''"
          icon="question-o"
          :is-icon-only="isIconOnly"
          :aria-label="$options.i18n.help"
          data-testid="sidebar-help-button"
          v-bind="accessibilityAttributes"
        >
          {{ $options.i18n.help }}
        </gl-nav-item>
      </template>

      <div
        v-if="menuLoaded && !menuReady"
        class="gl-flex gl-justify-center gl-py-4"
        data-testid="help-center-loading"
      >
        <gl-loading-icon size="sm" />
      </div>
      <div
        v-else-if="menuLoadError"
        role="alert"
        class="gl-px-4 gl-py-3 gl-text-sm gl-text-danger"
        data-testid="help-center-load-error"
      >
        {{ __('Something went wrong. Please try again.') }}
      </div>

      <help-center-content
        v-if="menuLoaded"
        :sidebar-data="sidebarData"
        @ready="menuReady = true"
      />
    </gl-disclosure-dropdown>
  </div>
</template>

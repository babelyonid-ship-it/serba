<script>
import { defineAsyncComponent } from 'vue';
import {
  GlAvatar,
  GlButton,
  GlDisclosureDropdown,
  GlLoadingIcon,
  GlTooltipDirective,
} from '@gitlab/ui';
import { __, sprintf } from '~/locale';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { adminImpersonationPath } from '~/lib/utils/path_helpers/instance_admin';
import { userPath } from '~/lib/utils/path_helpers/user';

const UserMenuContent = defineAsyncComponent({
  loader: () =>
    import(/* webpackChunkName: 'super_sidebar_user_menu_content' */ './user_menu_content.vue'),
  onError(error, _retry, fail) {
    Sentry.captureException(error, { tags: { feature_category: 'navigation' } });
    fail();
  },
});

export default {
  name: 'UserMenu',
  i18n: {
    stopImpersonating: __('Stop impersonating'),
  },
  components: {
    GlAvatar,
    GlButton,
    GlDisclosureDropdown,
    GlLoadingIcon,
    UserMenuContent,
    SetStatusModal: defineAsyncComponent(
      () =>
        import(
          /* webpackChunkName: 'statusModalBundle' */ '~/set_status_modal/set_status_modal_wrapper.vue'
        ),
    ),
  },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  inject: ['isImpersonating'],
  props: {
    data: {
      required: true,
      type: Object,
    },
  },
  data() {
    return {
      menuLoaded: false,
      menuReady: false,
      menuLoadError: false,
      setStatusModalReady: false,
      updatedAvatarUrl: null,
    };
  },
  computed: {
    avatarUrl() {
      return this.updatedAvatarUrl || this.data.avatar_url;
    },
    toggleText() {
      return sprintf(__('%{user} user’s menu'), { user: this.data.name });
    },
    statusModalData() {
      if (!this.data?.status?.can_update) {
        return null;
      }

      const { busy, customized } = this.data.status;

      if (!busy && !customized) {
        return {};
      }
      const { emoji, message, availability, clear_after: clearAfter } = this.data.status;

      return {
        'current-emoji': emoji || '',
        'current-message': message || '',
        'current-availability': availability || '',
        'current-clear-status-after': clearAfter || '',
      };
    },
    showNotificationDot() {
      return this.data.pipeline_minutes?.show_notification_dot;
    },
    hasEmoji() {
      return this.data?.status?.emoji;
    },
  },
  errorCaptured(_error, vm) {
    if (vm?.$?.type !== UserMenuContent) return true;
    this.menuLoaded = false;
    this.menuReady = false;
    this.menuLoadError = true;
    return false;
  },
  mounted() {
    document.addEventListener('userAvatar:update', this.updateAvatar);
  },
  unmounted() {
    document.removeEventListener('userAvatar:update', this.updateAvatar);
  },
  methods: {
    adminImpersonationPath,
    userPath(username) {
      return userPath(username);
    },
    updateAvatar(event) {
      this.updatedAvatarUrl = event.detail?.url;
    },
    onShow() {
      this.menuLoadError = false;
      if (!this.menuLoaded) {
        this.menuLoaded = true;
        return;
      }
      this.$refs.userMenuContent?.onShow?.();
    },
    openStatusModal() {
      this.setStatusModalReady = true;
      this.$refs.userDropdown.close();
    },
  },
};
</script>

<template>
  <div class="gl-flex gl-rounded-[1rem]">
    <gl-button
      v-if="isImpersonating"
      v-gl-tooltip.bottom
      :href="adminImpersonationPath()"
      :title="$options.i18n.stopImpersonating"
      :aria-label="$options.i18n.stopImpersonating"
      icon="incognito"
      class="-gl-mr-7 !gl-rounded-full !gl-bg-neutral-200 !gl-pl-3 !gl-pr-8 dark:!gl-bg-alpha-light-24"
      category="tertiary"
      data-method="delete"
      data-testid="stop-impersonation-btn"
    />

    <gl-disclosure-dropdown
      ref="userDropdown"
      class="super-sidebar-user-dropdown gl-relative"
      data-testid="user-dropdown"
      :auto-close="false"
      @shown="onShow"
    >
      <template #toggle>
        <gl-button
          category="tertiary"
          class="gl-relative !gl-rounded-full !gl-border-none !gl-px-0"
          :href="userPath(data.username)"
          data-testid="user-menu-toggle"
          data-track-action="click_dropdown"
          data-track-label="user_profile_menu"
          data-track-property="nav_core_menu"
          @click.exact.prevent
        >
          <span class="gl-sr-only">{{ toggleText }}</span>
          <gl-avatar
            :size="32"
            :entity-name="data.name"
            :src="avatarUrl"
            aria-hidden="true"
            data-testid="user-avatar-content"
          />
          <span
            v-if="showNotificationDot"
            class="notification-dot-warning"
            data-testid="buy-pipeline-minutes-notification-dot"
            v-bind="data.pipeline_minutes.notification_dot_attrs"
          >
          </span>
        </gl-button>

        <div
          v-if="hasEmoji"
          class="gl-absolute -gl-bottom-1 -gl-right-1 gl-flex gl-h-5 gl-w-5 gl-cursor-pointer gl-items-center gl-justify-center gl-rounded-full gl-bg-neutral-0 gl-text-sm gl-shadow-sm"
          :title="data.status.message"
        >
          <gl-emoji :data-name="data.status.emoji" class="gl-pointer-events-none gl-text-[9px]" />
        </div>
      </template>

      <div
        v-if="menuLoaded && !menuReady"
        class="gl-flex gl-justify-center gl-py-4"
        data-testid="user-menu-loading"
      >
        <gl-loading-icon size="sm" />
      </div>
      <div
        v-else-if="menuLoadError"
        role="alert"
        class="gl-px-4 gl-py-3 gl-text-sm gl-text-danger"
        data-testid="user-menu-load-error"
      >
        {{ __('Something went wrong. Please try again.') }}
      </div>

      <user-menu-content
        v-if="menuLoaded"
        ref="userMenuContent"
        :data="data"
        @ready="menuReady = true"
        @open-status-modal="openStatusModal"
        @close="$refs.userDropdown.close()"
      />
    </gl-disclosure-dropdown>
    <set-status-modal
      v-if="setStatusModalReady"
      default-emoji="speech_balloon"
      v-bind="statusModalData"
    />
  </div>
</template>

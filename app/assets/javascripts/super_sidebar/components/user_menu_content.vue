<script>
import {
  GlIcon,
  GlDisclosureDropdownGroup,
  GlDisclosureDropdownItem,
  GlToggle,
  GlModalDirective,
} from '@gitlab/ui';
import UserMenuUpgradeSubscription from 'ee_component/super_sidebar/components/user_menu_upgrade_subscription.vue';
import UserMenuExplorePremium from 'ee_component/super_sidebar/components/user_menu_explore_premium.vue';
import UserMenuMemoryItem from 'ee_component/ai/user_memory/components/user_menu_memory_item.vue';
import { s__, __ } from '~/locale';
import Tracking from '~/tracking';
import { SET_STATUS_MODAL_ID } from '~/set_status_modal/constants';
import axios from '~/lib/utils/axios_utils';
import { visitUrl, refreshCurrentPage } from '~/lib/utils/url_utility';
import { setGitlabNext } from '~/lib/utils/gitlab_next';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { logError } from '~/lib/logger';
import WhatsNewForYouMenuItem from '~/whats_new/components/whats_new_for_you_menu_item.vue';
import {
  adminRootPath,
  destroyAdminSessionPath,
  newAdminSessionPath,
} from '~/lib/utils/path_helpers/instance_admin';
import { profilePreferencesPath } from '~/lib/utils/path_helpers/profile';
import { destroyUserSessionPath } from '~/lib/utils/path_helpers/routes';
import { userSettingsProfilePath } from '~/lib/utils/path_helpers/user_settings';
import { USER_MENU_TRACKING_DEFAULTS } from '../constants';
import UserMenuProfileItem from './user_menu_profile_item.vue';
import UserCounts from './user_counts.vue';

export default {
  name: 'UserMenuContent',
  SET_STATUS_MODAL_ID,
  WHATS_NEW_TRACKING_PROPERTY: USER_MENU_TRACKING_DEFAULTS['data-track-property'],
  // "GitLab Next" is a proper noun, so it is intentionally not translated
  GITLAB_NEXT_LABEL: 'GitLab Next',
  components: {
    GlIcon,
    GlDisclosureDropdownGroup,
    GlDisclosureDropdownItem,
    GlToggle,
    UserCounts,
    UserMenuProfileItem,
    UserMenuUpgradeSubscription,
    UserMenuExplorePremium,
    UserMenuMemoryItem,
    WhatsNewForYouMenuItem,
  },
  directives: {
    GlModal: GlModalDirective,
  },
  mixins: [Tracking.mixin()],
  inject: ['isSaas'],
  props: {
    data: {
      required: true,
      type: Object,
    },
  },
  emits: ['close', 'open-status-modal', 'ready'],
  computed: {
    isAdmin() {
      return this.data?.admin_mode?.user_is_admin;
    },
    adminLinkItem() {
      return {
        text: s__('Navigation|Admin'),
        href: adminRootPath({ organizationPath: null }),
      };
    },
    canUpdateStatus() {
      return Boolean(this.data?.status?.can_update);
    },
    statusLabel() {
      const { busy, customized } = this.data.status;
      return busy || customized
        ? s__('SetStatusModal|Edit status')
        : s__('SetStatusModal|Set status');
    },
    statusItem() {
      return {
        text: this.statusLabel,
        extraAttrs: {
          ...USER_MENU_TRACKING_DEFAULTS,
          'data-track-label': 'user_edit_status',
        },
      };
    },
    editProfileItem() {
      return {
        text: s__('CurrentUser|Edit profile'),
        href: userSettingsProfilePath({ organizationPath: null }),
        extraAttrs: {
          'data-testid': 'edit-profile-link',
          ...USER_MENU_TRACKING_DEFAULTS,
          'data-track-label': 'user_edit_profile',
        },
      };
    },
    preferencesItem() {
      return {
        text: s__('CurrentUser|Preferences'),
        href: profilePreferencesPath({ organizationPath: null }),
        extraAttrs: {
          ...USER_MENU_TRACKING_DEFAULTS,
          'data-track-label': 'user_preferences',
        },
      };
    },
    addBuyPipelineMinutesMenuItem() {
      return this.data.pipeline_minutes?.show_buy_pipeline_minutes;
    },
    buyPipelineMinutesItem() {
      return {
        text: s__('CurrentUser|Buy compute minutes'),
        warningText: s__('CurrentUser|One of your groups is running out'),
        href: this.data.pipeline_minutes?.buy_pipeline_minutes_path,
        extraAttrs: {
          ...USER_MENU_TRACKING_DEFAULTS,
          'data-track-label': 'buy_pipeline_minutes',
        },
      };
    },
    isOnGitlabNext() {
      return Boolean(this.data.gitlab_com_and_canary);
    },
    showGitlabNextItem() {
      return this.isSaas;
    },
    gitlabNextTrackingAttrs() {
      return {
        ...USER_MENU_TRACKING_DEFAULTS,
        'data-track-action': 'toggle',
        'data-track-label': this.isOnGitlabNext ? 'leave_canary' : 'switch_to_canary',
      };
    },
    enterAdminModeItem() {
      return {
        text: s__('CurrentUser|Enter Admin Mode'),
        href: newAdminSessionPath(),
        extraAttrs: {
          ...USER_MENU_TRACKING_DEFAULTS,
          'data-track-label': 'enter_admin_mode',
        },
      };
    },
    leaveAdminModeItem() {
      return {
        text: s__('CurrentUser|Leave Admin Mode'),
        href: destroyAdminSessionPath(),
        extraAttrs: {
          ...USER_MENU_TRACKING_DEFAULTS,
          'data-track-label': 'leave_admin_mode',
          'data-method': 'post',
        },
      };
    },
    signOutItem() {
      return {
        text: __('Sign out'),
        href: destroyUserSessionPath({ organizationPath: null }),
        extraAttrs: {
          'data-method': 'post',
          'data-testid': 'sign-out-link',
          class: 'sign-out-link',
        },
      };
    },
    showAdminButton() {
      return (
        this.isAdmin &&
        (!this.data.admin_mode.admin_mode_feature_enabled || this.data.admin_mode.admin_mode_active)
      );
    },
    showEnterAdminModeItem() {
      return (
        this.data.admin_mode.user_is_admin &&
        this.data.admin_mode.admin_mode_feature_enabled &&
        !this.data.admin_mode.admin_mode_active
      );
    },
    showLeaveAdminModeItem() {
      return (
        this.data.admin_mode.user_is_admin &&
        this.data.admin_mode.admin_mode_feature_enabled &&
        this.data.admin_mode.admin_mode_active
      );
    },
    showNotificationDot() {
      return this.data.pipeline_minutes?.show_notification_dot;
    },
  },
  mounted() {
    this.$emit('ready');
    this.onShow();
  },
  beforeUnmount() {
    this.buyCIMinsEl?.removeEventListener('click', this.onBuyCIMinutesItemClick);
  },
  methods: {
    onShow() {
      this.initBuyCIMinsCallout();
      this.$refs.explorePremiumItem?.handleMenuShown?.();
    },
    initBuyCIMinsCallout() {
      const el = this.$refs?.buyPipelineMinutesNotificationCallout?.$el;
      if (!el || el === this.buyCIMinsEl) return;
      this.buyCIMinsEl?.removeEventListener('click', this.onBuyCIMinutesItemClick);
      this.buyCIMinsEl = el;
      el.addEventListener('click', this.onBuyCIMinutesItemClick);
    },
    async onBuyCIMinutesItemClick(event) {
      /* NOTE: We're not sure this event is tracked by anyone
       * whether it stays will depend on the outcome of this discussion:
       * https://gitlab.com/gitlab-org/gitlab/-/issues/402713#note_1343072135
       */
      const {
        'track-action': trackAction,
        'track-label': label,
        'track-property': property,
      } = this.data.pipeline_minutes.tracking_attrs;
      this.track(trackAction, { label, property });

      // Proceed to the URL if the notification dot is not shown
      if (!this.showNotificationDot) return;

      event.preventDefault();
      const href = this.data.pipeline_minutes?.buy_pipeline_minutes_path;
      const featureId = this.data.pipeline_minutes.callout_attrs.feature_id;
      const dismissEndpoint = this.data.pipeline_minutes.callout_attrs.dismiss_endpoint;

      try {
        // dismiss the notification dot Callout
        await axios.post(dismissEndpoint, { feature_name: featureId });
      } catch (error) {
        logError(error);
        // Override gon.feature_category as this code loads on all pages
        Sentry.captureException(error, { tags: { feature_category: 'navigation' } });
      } finally {
        // visit the URL whether the callout notification is dismissed or not
        visitUrl(href);
      }
    },
    toggleGitlabNext(enabled) {
      setGitlabNext(enabled);
      refreshCurrentPage();
    },
    trackSignOut() {
      this.track(USER_MENU_TRACKING_DEFAULTS['data-track-action'], {
        label: 'user_sign_out',
        property: USER_MENU_TRACKING_DEFAULTS['data-track-property'],
      });
    },
  },
};
</script>

<template>
  <ul class="gl-m-0 gl-list-none gl-p-0">
    <gl-disclosure-dropdown-group>
      <user-menu-profile-item :user="data" />
    </gl-disclosure-dropdown-group>

    <gl-disclosure-dropdown-item
      class="gl-border-t gl-flex gl-pt-2 md:gl-hidden"
      data-testid="user-counts-item"
    >
      <user-counts :sidebar-data="data" display-only class="gl-w-full" />
    </gl-disclosure-dropdown-item>

    <gl-disclosure-dropdown-group bordered>
      <gl-disclosure-dropdown-item
        v-if="canUpdateStatus"
        v-gl-modal="$options.SET_STATUS_MODAL_ID"
        :item="statusItem"
        icon="slight-smile"
        data-testid="status-item"
        @action="$emit('open-status-modal')"
      />

      <gl-disclosure-dropdown-item
        :item="editProfileItem"
        icon="profile"
        data-testid="edit-profile-item"
      />

      <gl-disclosure-dropdown-item
        :item="preferencesItem"
        icon="preferences"
        data-testid="preferences-item"
      />

      <user-menu-memory-item v-if="data.show_user_memory_item" />

      <gl-disclosure-dropdown-item
        v-if="showAdminButton"
        :item="adminLinkItem"
        icon="admin"
        class="xl:gl-hidden"
        data-testid="admin-link"
      />

      <gl-disclosure-dropdown-item
        v-if="showEnterAdminModeItem"
        :item="enterAdminModeItem"
        icon="lock"
        data-testid="enter-admin-mode-item"
      />
      <gl-disclosure-dropdown-item
        v-if="showLeaveAdminModeItem"
        :item="leaveAdminModeItem"
        icon="lock-open"
        data-testid="leave-admin-mode-item"
      />
    </gl-disclosure-dropdown-group>

    <user-menu-upgrade-subscription v-if="data.upgrade_link" :upgrade-link="data.upgrade_link" />

    <whats-new-for-you-menu-item
      :sidebar-data="data"
      placement="profile_menu"
      :tracking-property="$options.WHATS_NEW_TRACKING_PROPERTY"
      icon="compass"
      @action="$emit('close')"
    />

    <user-menu-explore-premium
      v-if="data.explore_premium"
      ref="explorePremiumItem"
      :group-id="data.explore_premium.group_id"
      :requested="data.explore_premium.requested"
      @action="$emit('close')"
    />

    <gl-disclosure-dropdown-group v-if="addBuyPipelineMinutesMenuItem" bordered>
      <gl-disclosure-dropdown-item
        v-if="addBuyPipelineMinutesMenuItem"
        ref="buyPipelineMinutesNotificationCallout"
        :item="buyPipelineMinutesItem"
        data-testid="buy-pipeline-minutes-item"
      >
        <template #list-item>
          <gl-icon name="credit-card" class="gl-mr-2" />
          <span>{{ buyPipelineMinutesItem.text }}</span>
          <span
            v-if="data.pipeline_minutes.show_with_subtext"
            class="gl-block gl-pt-2 gl-text-sm gl-text-warning"
            >{{ buyPipelineMinutesItem.warningText }}</span
          >
        </template>
      </gl-disclosure-dropdown-item>
    </gl-disclosure-dropdown-group>

    <gl-disclosure-dropdown-group v-if="showGitlabNextItem" bordered>
      <gl-disclosure-dropdown-item data-testid="gitlab-next-item">
        <template #list-item>
          <span class="gl-flex gl-items-center">
            <gl-icon name="trigger-source" class="gl-mr-3" />
            <span class="gl-grow">{{ $options.GITLAB_NEXT_LABEL }}</span>
            <gl-toggle
              :value="isOnGitlabNext"
              :label="$options.GITLAB_NEXT_LABEL"
              label-position="hidden"
              data-testid="gitlab-next-toggle"
              v-bind="gitlabNextTrackingAttrs"
              @change="toggleGitlabNext"
            />
          </span>
        </template>
      </gl-disclosure-dropdown-item>
    </gl-disclosure-dropdown-group>

    <gl-disclosure-dropdown-group bordered data-testid="sign-out-group" @action="trackSignOut">
      <gl-disclosure-dropdown-item :item="signOutItem" icon="power" />
    </gl-disclosure-dropdown-group>
  </ul>
</template>

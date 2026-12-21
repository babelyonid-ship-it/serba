<script>
import { GlAlert, GlLink, GlSprintf } from '@gitlab/ui';
import { s__ } from '~/locale';
import { localeDateFormat, newDate } from '~/lib/utils/datetime_utility';
import { ENFORCEMENT_STATE_MONITORING, MONITORING_REASON_TOGGLE_OFF } from '../constants';

export default {
  name: 'EnforcementStateBanner',
  components: {
    GlAlert,
    GlLink,
    GlSprintf,
  },
  props: {
    enforcementStatus: {
      type: Object,
      required: false,
      default: null,
    },
    enforcementSettingsPath: {
      type: String,
      required: false,
      default: null,
    },
    rootGroupName: {
      type: String,
      required: false,
      default: null,
    },
  },
  computed: {
    isTurnedOff() {
      const { state, reason } = this.enforcementStatus ?? {};
      // A null reason means the background sync hasn't recorded why monitoring started yet.
      // That counts as a toggle-off only while the toggle is the only way to reach monitoring;
      // the credit check in mode_for must narrow this: https://gitlab.com/gitlab-org/gitlab/-/work_items/643045
      return (
        state === ENFORCEMENT_STATE_MONITORING &&
        (reason === MONITORING_REASON_TOGGLE_OFF || !reason)
      );
    },
    changedBy() {
      return this.enforcementStatus?.changedBy;
    },
    formattedSince() {
      const since = this.enforcementStatus?.since;
      return since ? localeDateFormat.asDate.format(newDate(since)) : null;
    },
    message() {
      if (!this.formattedSince) {
        return s__('DependencyFirewall|Enforcement is turned off in group settings.');
      }
      return this.changedBy
        ? s__(
            'DependencyFirewall|%{linkStart}%{name}%{linkEnd} turned off enforcement in group settings on %{date}.',
          )
        : s__('DependencyFirewall|Enforcement was turned off in group settings on %{date}.');
    },
    primaryButtonText() {
      return this.enforcementSettingsPath ? s__('DependencyFirewall|Turn on enforcement') : null;
    },
    ownerMessage() {
      return this.rootGroupName
        ? s__('DependencyFirewall|Only an Owner can change this. Ask an Owner of %{group}.')
        : s__(
            'DependencyFirewall|Only an Owner can change this. Ask an Owner of the top-level group.',
          );
    },
  },
};
</script>

<template>
  <gl-alert
    v-if="isTurnedOff"
    variant="danger"
    :dismissible="false"
    :title="s__('DependencyFirewall|Dependency Firewall isn\'t enforcing your policies')"
    :primary-button-text="primaryButtonText"
    :primary-button-link="enforcementSettingsPath"
    class="gl-mb-5"
  >
    <gl-sprintf :message="message">
      <template #date>{{ formattedSince }}</template>
      <template #link>
        <gl-link :href="changedBy.webPath">{{ changedBy.name }}</gl-link>
      </template>
    </gl-sprintf>
    {{
      s__(
        "DependencyFirewall|Packages aren't blocked. Dependency Firewall still checks them and counts what it would have blocked.",
      )
    }}
    <gl-sprintf v-if="!enforcementSettingsPath" :message="ownerMessage">
      <template #group>{{ rootGroupName }}</template>
    </gl-sprintf>
  </gl-alert>
</template>

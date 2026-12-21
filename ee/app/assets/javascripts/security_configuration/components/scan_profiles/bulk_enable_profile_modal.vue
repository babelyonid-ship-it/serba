<script>
import { GlModal, GlCollapsibleListbox } from '@gitlab/ui';
import { s__, __, n__, sprintf } from '~/locale';
import { getDefaultProfile } from './utils';

export default {
  name: 'BulkEnableProfileModal',
  components: {
    GlModal,
    GlCollapsibleListbox,
  },
  props: {
    visible: {
      type: Boolean,
      required: true,
    },
    profiles: {
      type: Array,
      required: true,
    },
    itemCount: {
      type: Number,
      required: true,
    },
  },
  emits: ['confirm', 'hidden'],
  data() {
    return {
      selectedProfileId: null,
    };
  },
  computed: {
    listboxItems() {
      return this.profiles.map(({ id, name }) => ({ value: id, text: name }));
    },
    selectedProfile() {
      return this.profiles.find(({ id }) => id === this.selectedProfileId);
    },
    description() {
      return sprintf(
        n__(
          'SecurityConfiguration|Choose the profile to apply to %{count} selected item. It replaces the profile of this scanner type that the item already has.',
          'SecurityConfiguration|Choose the profile to apply to %{count} selected items. It replaces the profile of this scanner type that each item already has.',
          this.itemCount,
        ),
        { count: this.itemCount },
      );
    },
  },
  watch: {
    visible: {
      immediate: true,
      handler(isVisible) {
        if (isVisible) this.selectedProfileId = this.defaultProfileId();
      },
    },
  },
  methods: {
    defaultProfileId() {
      const [{ scanType } = {}] = this.profiles;
      return getDefaultProfile(scanType, this.profiles)?.id ?? null;
    },
    handleConfirm() {
      this.$emit('confirm', this.selectedProfileId);
    },
    handleHidden() {
      this.$emit('hidden');
    },
  },
  actionPrimary: {
    text: s__('SecurityConfiguration|Enable profile-based scanning'),
    attributes: { variant: 'confirm' },
  },
  actionCancel: { text: __('Cancel') },
};
</script>

<template>
  <gl-modal
    :visible="visible"
    :title="s__('SecurityConfiguration|Enable profile-based scanning')"
    :action-primary="$options.actionPrimary"
    :action-cancel="$options.actionCancel"
    modal-id="bulk-enable-profile-modal"
    size="sm"
    @primary="handleConfirm"
    @hidden="handleHidden"
  >
    <p>{{ description }}</p>
    <gl-collapsible-listbox
      v-model="selectedProfileId"
      block
      data-testid="bulk-enable-profile-picker"
      :items="listboxItems"
      :toggle-text="
        selectedProfile ? selectedProfile.name : s__('SecurityConfiguration|Select a profile')
      "
    />
  </gl-modal>
</template>

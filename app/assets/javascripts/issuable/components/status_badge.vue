<script>
import { GlBadge } from '@gitlab/ui';
import { __ } from '~/locale';
import glFeatureFlagsMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';
import {
  STATUS_CLOSED,
  STATUS_LOCKED,
  STATUS_MERGED,
  STATUS_OPEN,
  TYPE_MERGE_REQUEST,
} from '~/issues/constants';
import { STATE_CLOSED } from '~/work_items/constants';

const mergeRequestPropertiesMap = {
  [STATUS_OPEN]: {
    text: __('Open'),
    variant: 'success',
  },
  [STATUS_CLOSED]: {
    text: __('Closed'),
    variant: 'danger',
  },
  [STATUS_MERGED]: {
    text: __('Merged'),
    variant: 'info',
  },
  [STATUS_LOCKED]: {
    text: __('Open'),
    variant: 'success',
  },
};

export default {
  name: 'StatusBadge',
  components: {
    GlBadge,
  },
  mixins: [glFeatureFlagsMixin()],
  props: {
    issuableType: {
      type: String,
      required: false,
      default: '',
    },
    state: {
      type: String,
      required: false,
      default: null,
    },
    isDraft: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  computed: {
    badgeProperties() {
      if (this.issuableType === TYPE_MERGE_REQUEST) {
        if (
          this.state === STATUS_OPEN &&
          this.isDraft === true &&
          this.glFeatures.showMergeRequestStatusDraft
        ) {
          return {
            text: __('Draft'),
            variant: 'warning',
          };
        }
        return mergeRequestPropertiesMap[this.state];
      }

      if (this.state === STATUS_CLOSED || this.state === STATE_CLOSED) {
        return {
          text: __('Closed'),
          variant: 'info',
        };
      }

      return {
        text: __('Open'),
        variant: 'success',
      };
    },
  },
};
</script>

<template>
  <gl-badge
    :variant="badgeProperties.variant"
    :aria-label="badgeProperties.text"
    class="gl-shrink-0"
  >
    {{ badgeProperties.text }}
  </gl-badge>
</template>

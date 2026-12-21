<script>
import { GlButton, GlIcon } from '@gitlab/ui';
import { omit } from 'lodash-es';
import { sprintf, s__ } from '~/locale';

export default {
  name: 'DashboardFilterToggle',
  components: {
    GlButton,
    GlIcon,
  },
  props: {
    label: {
      type: String,
      required: true,
    },
    value: {
      type: String,
      required: true,
    },
    accessibilityAttributes: {
      type: Object,
      required: true,
    },
    loading: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  computed: {
    // The listbox's aria-labelledby would outrank an aria-label, so it is dropped.
    toggleAttributes() {
      return {
        ...omit(this.accessibilityAttributes, 'aria-labelledby'),
        'aria-label': sprintf(
          s__('AnalyticsDashboards|%{label}: %{value}'),
          {
            label: this.label,
            value: this.value,
          },
          false,
        ),
      };
    },
  },
};
</script>

<template>
  <gl-button
    v-bind="toggleAttributes"
    class="dashboard-filter-toggle gl-new-dropdown-toggle"
    :loading="loading"
  >
    <span class="gl-new-dropdown-button-text">
      <span class="gl-mr-2 gl-text-subtle" data-testid="dashboard-filter-toggle-label">{{
        label
      }}</span>
      <span class="gl-font-bold" data-testid="dashboard-filter-toggle-value">{{ value }}</span>
    </span>
    <gl-icon name="chevron-down" variant="subtle" class="gl-button-icon gl-new-dropdown-chevron" />
  </gl-button>
</template>

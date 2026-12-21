import { GlFormGroup } from '@gitlab/ui';
import { CHART_STYLER_INJECT } from './visualizations/chart_styles';

export default {
  inject: {
    styler: CHART_STYLER_INJECT,
  },
  computed: {
    softChrome() {
      return this.styler.softChrome;
    },
    // The modern theme puts the label inside the toggle, so it drops the form group.
    filterWrapper() {
      return this.softChrome ? 'div' : GlFormGroup;
    },
  },
};

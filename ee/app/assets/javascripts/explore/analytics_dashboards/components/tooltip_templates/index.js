import { defineAsyncComponent } from 'vue';
// Registers EE-only tooltip templates on top of the FOSS registry.
import { tooltipTemplates as ceTooltipTemplates } from '~/explore/analytics_dashboards/components/tooltip_templates';

export const tooltipTemplates = {
  ...ceTooltipTemplates,
  dap_credits_tooltip: defineAsyncComponent(() => import('./dap_credits_tooltip.vue')),
};

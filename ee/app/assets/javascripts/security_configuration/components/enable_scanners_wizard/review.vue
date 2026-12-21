<script>
import { GlSingleStat } from '@gitlab/ui/src/charts';
import {
  GlAccordion,
  GlAccordionItem,
  GlBadge,
  GlCard,
  GlIcon,
  GlButton,
  GlProgressBar,
  GlSkeletonLoader,
  GlTableLite,
  GlTooltipDirective,
  GlLink,
} from '@gitlab/ui';
import { sum } from 'lodash-es';
import { __, s__, formatNumber, sprintf } from '~/locale';
import { helpPagePath } from '~/helpers/help_page_helper';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import glFeatureFlagMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';
import NameCell from 'ee/security_inventory/components/name_cell.vue';
import { isSubGroup } from 'ee/security_inventory/utils';
import groupTriageAndRemediationCreditEstimateQuery from 'ee/security_configuration/graphql/scan_profiles/group_triage_and_remediation_credit_estimate.query.graphql';
import {
  buildTriageTriggers,
  severityScopesFor,
  triggerConfiguration,
} from 'ee/security_configuration/components/scan_profiles/utils';
import {
  SAST_FALSE_POSITIVE,
  SAST_VULNERABILITY_RESOLUTION,
  SBOM_INGESTED,
  SECRET_DETECTION_FALSE_POSITIVE,
  TRIAGE_PRESET_CAPABILITIES,
  TRIAGE_RUN_MODE_HIDDEN_TRIGGER_TYPES,
  TRIAGE_RUN_MODE_LABELS,
  TRIAGE_RUN_MODE_MANUAL,
  TRIAGE_VULNERABILITY_CONTEXT_GROUP,
  VULNERABILITY_ENRICHMENT,
} from 'ee/security_configuration/constants';
import { APPROACH_ADVANCED } from './constants';
import RolloutPlan from './rollout_plan.vue';
import ScannersCard from './scanners_card.vue';

const MIN_CREDITS_BAR_PERCENT = 4;
const CREDITS_BAR_STYLE = {
  '--gl-progress-bar-indicator-color-default': 'var(--data-viz-blue-500)',
};
const MEDIUM_IMPACT_MIN_CREDITS = 100;
const HIGH_IMPACT_MIN_CREDITS = 1000;

export default {
  name: 'EnableScannersReview',
  components: {
    GlSingleStat,
    GlAccordion,
    GlAccordionItem,
    GlBadge,
    GlCard,
    GlIcon,
    GlButton,
    GlProgressBar,
    GlSkeletonLoader,
    GlTableLite,
    GlLink,
    NameCell,
    RolloutPlan,
    ScannersCard,
  },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  mixins: [glFeatureFlagMixin()],
  inject: {
    groupFullPath: {},
    wizard: {},
    creditsUsagePath: { default: '' },
  },
  props: {
    profilesCard: {
      type: Object,
      required: false,
      default: () => ScannersCard,
    },
    showCreditEstimate: {
      type: Boolean,
      required: false,
      default: false,
    },
    showRolloutPlan: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  data() {
    return {
      creditEstimate: null,
    };
  },
  apollo: {
    creditEstimate: {
      query: groupTriageAndRemediationCreditEstimateQuery,
      variables() {
        const profile = this.wizard.selectedProfiles[0];
        return {
          fullPath: this.groupFullPath,
          projectIds: this.wizard.areAllItemsSelected
            ? null
            : this.wizard.selectedItems.map(({ id }) => id),
          triggers: buildTriageTriggers(this.estimatedTriggers, profile?.triggerSettings),
        };
      },
      skip() {
        return (
          !this.glFeatures.triageAndRemediationCreditEstimate ||
          !this.showCreditEstimate ||
          !this.isSelectionEstimable
        );
      },
      update(data) {
        return data?.group?.triageAndRemediationCreditEstimate ?? null;
      },
      error(error) {
        Sentry.captureException(error);
      },
    },
  },
  computed: {
    isLoadingCreditEstimate() {
      return this.$apollo.queries.creditEstimate.loading;
    },
    estimatedTriggers() {
      const triggers = this.wizard.selectedProfiles[0]?.triggers ?? [];
      return this.glFeatures.vulnerabilityContextProfileTrigger
        ? triggers
        : triggers.filter((triggerType) => triggerType !== VULNERABILITY_ENRICHMENT);
    },
    isSelectionEstimable() {
      return (
        this.wizard.areAllItemsSelected ||
        !this.wizard.selectedItems.some((item) => isSubGroup(item))
      );
    },
    creditEstimateTotal() {
      const ratedCredits = (this.creditEstimate?.triggers ?? [])
        .map(({ credits }) => credits)
        .filter((credits) => credits !== null);
      return ratedCredits.length ? sum(ratedCredits) : null;
    },
    creditEstimateRows() {
      const profile = this.wizard.selectedProfiles[0];

      return [
        ...TRIAGE_VULNERABILITY_CONTEXT_GROUP.capabilities,
        ...TRIAGE_PRESET_CAPABILITIES,
      ].flatMap(({ triggerType, icon, title }) => {
        const estimate = (this.creditEstimate?.triggers ?? []).find(
          (trigger) => trigger.triggerType === triggerType,
        );
        if (!estimate) return [];

        const { severityLevel, runMode } =
          triggerConfiguration(profile?.triggerSettings, triggerType) ?? {};
        if (
          TRIAGE_RUN_MODE_HIDDEN_TRIGGER_TYPES.includes(triggerType) &&
          runMode === TRIAGE_RUN_MODE_MANUAL
        ) {
          return [];
        }

        return {
          triggerType,
          icon,
          title,
          runsOn: this.$options.runsOn[triggerType],
          severity: severityScopesFor(triggerType)[severityLevel],
          credits: estimate.credits,
          formattedCredits: formatNumber(estimate.credits),
          isOnDemand: runMode === TRIAGE_RUN_MODE_MANUAL,
        };
      });
    },
    creditEstimateMaxCredits() {
      return Math.max(0, ...this.creditEstimateRows.map(({ credits }) => credits ?? 0));
    },
    isSastFalsePositiveAutomatic() {
      const profile = this.wizard.selectedProfiles[0];
      return (
        this.estimatedTriggers.includes(SAST_FALSE_POSITIVE) &&
        triggerConfiguration(profile?.triggerSettings, SAST_FALSE_POSITIVE)?.runMode !==
          TRIAGE_RUN_MODE_MANUAL
      );
    },
    hasAutomaticRatedCapability() {
      // The profile only starts resolution from automatic false positive detection.
      return this.creditEstimateRows.some(
        ({ triggerType, credits, isOnDemand }) =>
          credits !== null &&
          !isOnDemand &&
          !(triggerType === SAST_VULNERABILITY_RESOLUTION && !this.isSastFalsePositiveAutomatic),
      );
    },
    creditsSpentDescription() {
      if (this.wizard.hasModeStep) {
        return this.glFeatures.vulnerabilityContextProfileTrigger
          ? s__(
              "SecurityConfiguration|Applying the configuration doesn't spend credits. Spending starts with the next pipeline: a capability runs each time it acts on a new vulnerability. Vulnerability context instead runs at most once a day on a project, after a push to its default branch. Each capability uses a set number of credits per run. The estimate is based on new vulnerabilities and pushes across all projects in the group over the last 30 days.",
            )
          : s__(
              "SecurityConfiguration|Applying the configuration doesn't spend credits. Spending starts with the next pipeline: a capability runs each time it acts on a new vulnerability. Each capability uses a set number of credits per run. The estimate is based on new vulnerabilities across all projects in the group over the last 30 days.",
            );
      }
      return this.glFeatures.vulnerabilityContextProfileTrigger
        ? s__(
            "SecurityConfiguration|Applying the configuration doesn't spend credits. Spending starts with the next pipeline: a capability runs each time it acts on a new vulnerability. Vulnerability context instead runs at most once a day on a project, after a push to its default branch. Each capability uses a set number of credits per run. The estimate is based on new vulnerabilities and pushes in these projects over the last 30 days.",
          )
        : s__(
            "SecurityConfiguration|Applying the configuration doesn't spend credits. Spending starts with the next pipeline: a capability runs each time it acts on a new vulnerability. Each capability uses a set number of credits per run. The estimate is based on new vulnerabilities in these projects over the last 30 days.",
          );
    },
    creditImpactEmptyMessage() {
      if (this.hasAutomaticRatedCapability) {
        return s__(
          "SecurityConfiguration|There's not enough recent activity to estimate credits. Capabilities use credits only when they run, based on project activity and the vulnerabilities detected by security scans.",
        );
      }
      return this.wizard.hasModeStep
        ? s__(
            'SecurityConfiguration|No capability in this profile uses credits automatically on any project in the group.',
          )
        : s__(
            'SecurityConfiguration|No capability in this profile uses credits automatically on these projects.',
          );
    },
    creditEstimateTotalCredits() {
      return formatNumber(this.creditEstimateTotal);
    },
    creditImpactLevel() {
      const credits = this.creditEstimateTotal;
      if (credits === 0) {
        return this.hasAutomaticRatedCapability ? '-' : s__('SecurityConfiguration|None');
      }
      if (credits < MEDIUM_IMPACT_MIN_CREDITS) return s__('SecurityConfiguration|Low');
      if (credits < HIGH_IMPACT_MIN_CREDITS) return s__('SecurityConfiguration|Medium');
      return s__('SecurityConfiguration|High');
    },
    attachModeOption() {
      if (!this.wizard.hasModeStep) return null;
      return this.wizard.attachModeOptions.find(({ value }) => value === this.wizard.attachMode);
    },
    attachModeProjectCount() {
      const counts = this.wizard.attachModeProjectCounts?.[this.attachModeOption.value];
      if (!Array.isArray(counts)) return counts == null ? counts : formatNumber(counts);

      const known = counts.filter(({ count }) => count != null);
      if (!known.length) return null;

      const largest = formatNumber(Math.max(...known.map(({ count }) => count)));
      return known.some(({ isEstimate }) => isEstimate)
        ? sprintf(s__('SecurityConfiguration|Up to %{count}'), { count: largest })
        : largest;
    },
    itemsImpacted() {
      if (this.attachModeOption) {
        return this.attachModeProjectCount ?? this.attachModeOption.label;
      }
      return this.wizard.areAllItemsSelected ? __('All') : `${this.wizard.selectedItems.length}`;
    },
  },
  methods: {
    creditsBarValue(credits) {
      const percent = (credits / this.creditEstimateMaxCredits) * 100;
      return credits > 0 ? Math.max(MIN_CREDITS_BAR_PERCENT, percent) : 0;
    },
  },
  APPROACH_ADVANCED,
  CREDITS_BAR_STYLE,
  onDemandLabel: TRIAGE_RUN_MODE_LABELS[TRIAGE_RUN_MODE_MANUAL],
  runsOn: {
    [VULNERABILITY_ENRICHMENT]: s__('SecurityConfiguration|Projects with recent pushes'),
    [SAST_FALSE_POSITIVE]: s__('SecurityConfiguration|New SAST vulnerabilities'),
    [SAST_VULNERABILITY_RESOLUTION]: s__('SecurityConfiguration|New SAST vulnerabilities'),
    [SBOM_INGESTED]: s__('SecurityConfiguration|New dependency vulnerabilities'),
    [SECRET_DETECTION_FALSE_POSITIVE]: s__(
      'SecurityConfiguration|New secret detection vulnerabilities',
    ),
  },
  creditEstimateFields: [
    { key: 'capability', label: s__('SecurityConfiguration|Capability') },
    { key: 'runsOn', label: s__('SecurityConfiguration|Runs on') },
    {
      key: 'credits',
      label: s__('SecurityConfiguration|Estimated credits'),
      thClass: 'gl-w-1/3',
    },
  ],
  groupEstimateHelp: s__(
    'SecurityConfiguration|Estimated as if the profile applied to every project in the group, whichever mode you choose.',
  ),
  creditsCalculationPath: helpPagePath('subscriptions/gitlab_credits', {
    anchor: 'credit-multipliers',
  }),
  projectFields: [
    { key: 'name', label: __('Item'), thClass: 'gl-w-1/2' },
    { key: 'group', label: __('Group'), thClass: 'gl-w-1/2' },
  ],
};
</script>
<template>
  <div>
    <div
      class="gl-my-5 gl-grid gl-gap-5"
      :class="
        creditEstimateTotal === null && !isLoadingCreditEstimate
          ? 'gl-grid-cols-2'
          : 'gl-grid-cols-3'
      "
      data-testid="summary-stats"
    >
      <gl-card>
        <template #header>
          <strong>{{ s__('SecurityConfiguration|Items impacted') }}</strong>
        </template>
        <gl-single-stat title="" data-testid="items-impacted-stat" :value="itemsImpacted" />
      </gl-card>
      <gl-card>
        <template #header>
          <strong>{{ s__('SecurityConfiguration|Scanners configured') }}</strong>
        </template>
        <gl-single-stat
          title=""
          data-testid="scanners-configured-stat"
          :value="wizard.selectedProfiles.length"
        />
      </gl-card>
      <gl-card v-if="isLoadingCreditEstimate" data-testid="credit-estimate-loading">
        <gl-skeleton-loader :width="240" :height="60">
          <rect x="0" y="0" width="240" height="20" rx="4" />
          <rect x="0" y="40" width="160" height="20" rx="4" />
        </gl-skeleton-loader>
      </gl-card>
      <gl-card v-else-if="creditEstimateTotal !== null" data-testid="credit-estimate">
        <template #header>
          <span v-if="wizard.hasModeStep" class="gl-flex gl-items-center gl-gap-2">
            <strong>{{ s__('SecurityConfiguration|Estimated credit usage for the group') }}</strong>
            <gl-button
              v-gl-tooltip
              :aria-label="$options.groupEstimateHelp"
              :title="$options.groupEstimateHelp"
              icon="information-o"
              category="tertiary"
              size="small"
              data-testid="credit-estimate-group-info"
            />
          </span>
          <strong v-else>{{ s__('SecurityConfiguration|Estimated credit usage') }}</strong>
        </template>
        <div class="gl-flex gl-flex-col gl-gap-3">
          <gl-single-stat title="" :value="creditImpactLevel" />
          <span class="gl-text-subtle">
            {{
              s__(
                'SecurityConfiguration|Estimate based on current pricing and recent activity. Actual usage might differ.',
              )
            }}
          </span>
        </div>
      </gl-card>
    </div>

    <gl-card class="gl-my-5">
      <template #header>
        <div class="gl-flex gl-items-center gl-justify-between">
          <span class="gl-flex gl-items-center gl-gap-2">
            <gl-icon name="project" />
            <strong>{{ __('Items') }}</strong>
          </span>
          <gl-button
            v-if="wizard.approach === $options.APPROACH_ADVANCED"
            v-gl-tooltip
            :aria-label="s__('SecurityConfiguration|Edit project scope')"
            :title="s__('SecurityConfiguration|Edit project scope')"
            icon="pencil"
            category="tertiary"
            size="small"
            :to="{ name: wizard.routes.items }"
          />
        </div>
      </template>
      <p v-if="wizard.areAllItemsSelected" class="gl-m-3">
        {{
          attachModeOption
            ? attachModeOption.selectedMessage
            : s__('SecurityConfiguration|All uncovered projects are selected.')
        }}
      </p>
      <gl-table-lite
        v-else
        :fields="$options.projectFields"
        :items="wizard.selectedItems"
        table-class="!gl-bg-transparent"
        data-testid="items-table"
        borderless
      >
        <template #cell(name)="{ item }">
          <name-cell :item="item" :link-subgroups="false" />
        </template>
        <template #cell(group)="{ item }">
          <gl-link v-if="item.group" :href="item.group.webPath" target="_blank">
            {{ item.group.name }}
          </gl-link>
          <span v-else>
            {{ __('—') }}
          </span>
        </template>
      </gl-table-lite>
    </gl-card>

    <gl-card v-if="isLoadingCreditEstimate" class="gl-my-5" data-testid="credit-impact-loading">
      <gl-skeleton-loader :width="800" :height="100">
        <rect x="0" y="0" width="240" height="20" rx="4" />
        <rect x="0" y="40" width="800" height="60" rx="6" />
      </gl-skeleton-loader>
    </gl-card>
    <gl-card v-else-if="creditEstimate" class="gl-my-5" data-testid="credit-impact">
      <template #header>
        <span class="gl-flex gl-items-center gl-gap-2">
          <gl-icon name="gitlab-credits" />
          <template v-if="wizard.hasModeStep">
            <strong>{{
              s__('SecurityConfiguration|Estimated credits by capability for the group')
            }}</strong>
            <gl-button
              v-gl-tooltip
              :aria-label="$options.groupEstimateHelp"
              :title="$options.groupEstimateHelp"
              icon="information-o"
              category="tertiary"
              size="small"
              data-testid="credit-impact-group-info"
            />
          </template>
          <strong v-else>{{ s__('SecurityConfiguration|Estimated credits by capability') }}</strong>
        </span>
      </template>
      <gl-table-lite
        v-if="creditEstimateMaxCredits > 0"
        :fields="$options.creditEstimateFields"
        :items="creditEstimateRows"
        table-class="!gl-bg-transparent"
        data-testid="credit-impact-table"
      >
        <template #cell(capability)="{ item }">
          <span class="gl-flex gl-items-center gl-gap-2">
            <gl-icon :name="item.icon" class="gl-shrink-0" />
            {{ item.title }}
          </span>
        </template>
        <template #cell(runsOn)="{ item }">
          <span class="gl-flex gl-flex-wrap gl-items-center gl-justify-between gl-gap-2">
            {{ item.runsOn }}
            <gl-badge v-if="item.severity" variant="neutral">{{ item.severity }}</gl-badge>
          </span>
        </template>
        <template #cell(credits)="{ item }">
          <span
            v-if="item.credits === null"
            class="gl-italic"
            data-testid="credit-impact-no-rate"
            >{{ s__("SecurityConfiguration|Doesn't use credits") }}</span
          >
          <span v-else-if="item.isOnDemand" data-testid="credit-impact-on-demand">{{
            $options.onDemandLabel
          }}</span>
          <span v-else class="gl-flex gl-items-center gl-gap-3">
            <gl-progress-bar
              class="gl-grow"
              :value="creditsBarValue(item.credits)"
              height="12px"
              :style="$options.CREDITS_BAR_STYLE"
              aria-hidden="true"
            />
            <span data-testid="credit-impact-credits">{{ item.formattedCredits }}</span>
          </span>
        </template>
        <template #custom-foot>
          <tr>
            <th scope="row" colspan="2" class="gl-text-right">
              {{ s__('SecurityConfiguration|Total credits') }}
            </th>
            <td class="gl-text-right" data-testid="credit-impact-total">
              {{ creditEstimateTotalCredits }}
            </td>
          </tr>
        </template>
      </gl-table-lite>
      <p v-else class="gl-m-3" data-testid="credit-impact-empty">
        {{ creditImpactEmptyMessage }}
      </p>
      <gl-accordion :header-level="2">
        <gl-accordion-item :title="s__('SecurityConfiguration|How are credits spent?')">
          <p data-testid="credits-spent-description">{{ creditsSpentDescription }}</p>
          <p>
            {{
              s__(
                "SecurityConfiguration|Credits come from your monthly commitment pool first, which is shared with other GitLab Duo usage. After that, if on-demand credits are turned on, they're billed at a list price of $1 per credit. Runs pause when credits run out or a usage cap is reached.",
              )
            }}
          </p>
          <p class="gl-mb-0 gl-flex gl-flex-wrap gl-gap-2">
            <template v-if="creditsUsagePath">
              <gl-link :href="creditsUsagePath" data-testid="credits-usage-link">{{
                s__('SecurityConfiguration|View GitLab Credits usage')
              }}</gl-link>
              <span aria-hidden="true">·</span>
            </template>
            <gl-link :href="$options.creditsCalculationPath" target="_blank">{{
              s__('SecurityConfiguration|How credits are calculated')
            }}</gl-link>
          </p>
        </gl-accordion-item>
      </gl-accordion>
    </gl-card>

    <component :is="profilesCard" :editable="wizard.approach === $options.APPROACH_ADVANCED" />

    <rollout-plan v-if="showRolloutPlan" />
  </div>
</template>

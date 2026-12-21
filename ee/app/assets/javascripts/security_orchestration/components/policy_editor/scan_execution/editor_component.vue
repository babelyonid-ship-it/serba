<script>
import {
  GlButton,
  GlEmptyState,
  GlFormRadioGroup,
  GlIcon,
  GlLink,
  GlSprintf,
  GlTooltipDirective,
} from '@gitlab/ui';
import { setUrlFragment } from '@gitlab/frontend-utils';
import { debounce, isEmpty } from 'lodash-es';
import { DEFAULT_DEBOUNCE_AND_THROTTLE_MS } from '~/lib/utils/constants';
import { helpPagePath } from '~/helpers/help_page_helper';
import { s__, sprintf, n__ } from '~/locale';
import getGroupProjectsCount from 'ee/security_orchestration/graphql/queries/get_group_project_count.query.graphql';
import { securityPolicyLimitsMixin } from 'ee/security_orchestration/security_policy_limits';
import {
  checkForPerformanceRisk,
  hasScheduledRule,
  isGroup,
  extractPolicyContent,
} from 'ee/security_orchestration/components/utils';
import OverloadWarningModal from 'ee/security_orchestration/components/overload_warning_modal.vue';
import {
  policyBodyToYaml,
  policyToYaml,
} from 'ee/security_orchestration/components/policy_editor/utils';
import SkipCiSelector from 'ee/security_orchestration/components/policy_editor/skip_ci_selector.vue';
import {
  ACTION_SECTION_DISABLE_ERROR,
  ACTIONS_LABEL,
  ADD_ACTION_LABEL,
  CONDITION_SECTION_DISABLE_ERROR,
  EDITOR_MODE_RULE,
  EDITOR_MODE_YAML,
  SECURITY_POLICY_ACTIONS,
  UNSUPPORTED_BUSINESS_LOGIC_SCAN_DISABLE_ERROR,
  UNSUPPORTED_BUSINESS_LOGIC_SCAN_TITLE,
  UNSUPPORTED_CADENCE_DISABLE_ERROR,
  UNSUPPORTED_CADENCE_TITLE,
} from '../constants';
import EditorLayout from '../editor_layout.vue';
import DisabledSection from '../disabled_section.vue';
import SectionLayout from '../section_layout.vue';
import RuleStrategySelector from './rule/strategy_selector.vue';
import RuleSection from './rule/rule_section.vue';
import OptimizedScanSelector from './action/optimized_scan_selector.vue';
import ScanAction from './action/scan_action.vue';
import {
  addDefaultVariablesToPolicy,
  addDefaultVariablesToManifest,
  buildScannerAction,
  buildDefaultPipeLineRule,
  createPolicyObject,
  getConfiguration,
  getPolicyYaml,
  getPredefinedRuleStrategy,
  validatePolicy,
} from './lib';
import {
  ADD_CONDITION_LABEL,
  CONDITIONS_LABEL,
  DEFAULT_CONDITION_STRATEGY,
  DEFAULT_SCANNER,
  ERROR_MESSAGE_MAP,
  SELECTION_CONFIG_CUSTOM,
  SELECTION_CONFIG_DEFAULT,
} from './constants';

export default {
  name: 'ScanExecutionEditorComponent',
  ACTION: 'actions',
  RULE: 'rules',
  EDITOR_MODE_RULE,
  EDITOR_MODE_YAML,
  SECURITY_POLICY_ACTIONS,
  SELECTION_CONFIG_CUSTOM,
  SELECTION_CONFIG_DEFAULT,
  i18n: {
    ACTIONS_LABEL,
    ACTION_SECTION_DISABLE_ERROR,
    ADD_ACTION_LABEL,
    ADD_CONDITION_LABEL,
    CONDITIONS_LABEL,
    scanExecutionPolicyHelpPage: helpPagePath(
      'user/application_security/policies/scan_execution_policies',
      { anchor: 'scan-execution-policy-editor' },
    ),
  },
  apollo: {
    projectsCount: {
      query: getGroupProjectsCount,
      variables() {
        return {
          fullPath: this.namespacePath,
        };
      },
      update(data) {
        return data.group?.projects?.count || 0;
      },
      skip() {
        return !isGroup(this.namespaceType) || !hasScheduledRule(this.policy);
      },
      error() {
        this.projectsCount = 0;
      },
    },
  },
  components: {
    DisabledSection,
    EditorLayout,
    GlButton,
    GlEmptyState,
    GlFormRadioGroup,
    GlIcon,
    GlLink,
    GlSprintf,
    OptimizedScanSelector,
    OverloadWarningModal,
    RuleSection,
    RuleStrategySelector,
    ScanAction,
    SectionLayout,
    SkipCiSelector,
  },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  mixins: [securityPolicyLimitsMixin()],
  inject: [
    'policyEditorEmptyStateSvgPath',
    'namespacePath',
    'namespaceType',
    'scanPolicyDocumentationPath',
  ],
  props: {
    disableScanPolicyUpdate: {
      type: Boolean,
      required: false,
      default: false,
    },
    errorSources: {
      type: Array,
      required: true,
    },
    existingPolicy: {
      type: Object,
      required: false,
      default: null,
    },
    isCreating: {
      type: Boolean,
      required: true,
    },
    isDeleting: {
      type: Boolean,
      required: true,
    },
    isEditing: {
      type: Boolean,
      required: true,
    },
    selectedPolicyType: {
      type: String,
      required: true,
    },
  },
  emits: ['save'],
  data() {
    const yamlEditorValue = this.existingPolicy
      ? policyToYaml(this.existingPolicy, this.selectedPolicyType)
      : getPolicyYaml({ isGroup: isGroup(this.namespaceType) });

    const yamlEditorValueWithVariables = addDefaultVariablesToManifest({
      manifest: yamlEditorValue,
    });
    const { policy, parsingError } = createPolicyObject(yamlEditorValueWithVariables);

    const conditionStrategy =
      (this.existingPolicy && getPredefinedRuleStrategy(policy.rules)) ||
      DEFAULT_CONDITION_STRATEGY;

    return {
      configType: getConfiguration(policy),
      configTypeSwitchedByYaml: false,
      parsingError,
      projectsCount: 0,
      showPerformanceWarningModal: false,
      dismissPerformanceWarningModal: false,
      policy,
      policyModificationAction: null,
      yamlEditorValue: yamlEditorValueWithVariables,
      mode: EDITOR_MODE_RULE,
      documentationPath: setUrlFragment(
        this.scanPolicyDocumentationPath,
        'scan-execution-policy-editor',
      ),
      specificActionSectionError: '',
      conditionStrategy,
    };
  },
  computed: {
    // 0 means no limit, which also applies while the limits load and after they fail.
    maxScanExecutionPolicyActions() {
      return this.securityPolicyLimits?.scanExecution?.maxActions || 0;
    },
    isDefaultConfig() {
      return this.configType === SELECTION_CONFIG_DEFAULT;
    },
    actionSectionError() {
      if (this.specificActionSectionError) return this.specificActionSectionError;
      if (this.parsingError.businessLogicScans) {
        return UNSUPPORTED_BUSINESS_LOGIC_SCAN_DISABLE_ERROR;
      }

      return this.$options.i18n.ACTION_SECTION_DISABLE_ERROR;
    },
    actionSectionAlertTitle() {
      if (this.specificActionSectionError) return '';

      return this.parsingError.businessLogicScans ? UNSUPPORTED_BUSINESS_LOGIC_SCAN_TITLE : '';
    },
    conditionSectionError() {
      return this.parsingError.unsupportedCadence
        ? UNSUPPORTED_CADENCE_DISABLE_ERROR
        : CONDITION_SECTION_DISABLE_ERROR;
    },
    conditionSectionAlertTitle() {
      return this.parsingError.unsupportedCadence ? UNSUPPORTED_CADENCE_TITLE : '';
    },
    actions() {
      /**
       * Even though button to add new actions is disabled when limit is reached
       * User can add unlimited number of actions in yaml mode
       * 1000+ actions would hit browser performance and make page slow and unresponsive
       * slicing it to allowed limit would prevent it
       */
      const { actions = [] } = this.policy || {};
      if (this.scanExecutionActionsLimitEnabled) {
        return actions.slice(0, this.maxScanExecutionPolicyActions);
      }

      return actions;
    },
    scanExecutionActionsLimitEnabled() {
      return this.maxScanExecutionPolicyActions !== 0;
    },
    addActionButtonDisabled() {
      return (
        this.scanExecutionActionsLimitEnabled &&
        this.policy.actions?.length >= this.maxScanExecutionPolicyActions
      );
    },
    addActionButtonTitle() {
      const actions = n__('action', 'actions', this.actions?.length);
      return this.addActionButtonDisabled
        ? sprintf(
            s__(
              'SecurityOrchestration|Policy has reached the maximum of %{actionsCount} %{actions}',
            ),
            {
              actionsCount: this.maxScanExecutionPolicyActions,
              actions,
            },
          )
        : '';
    },
    isValidOptimizedPolicy() {
      return getConfiguration(this.policy) === SELECTION_CONFIG_DEFAULT;
    },
    configurationOptions() {
      return [
        {
          value: SELECTION_CONFIG_DEFAULT,
          disabled: !this.isValidOptimizedPolicy,
          text: s__('SecurityOrchestration|Template'),
        },
        {
          value: SELECTION_CONFIG_CUSTOM,
          disabled: !this.isValidOptimizedPolicy,
          text: s__('SecurityOrchestration|Custom'),
        },
      ];
    },
  },
  created() {
    // The YAML pane emits on every keystroke, and a half-typed value does not fit the
    // template view, so the switch waits for the typing to settle instead of flipping
    // the builder on each key.
    this.debouncedSyncConfiguration = debounce(
      () => this.syncConfigurationWithYaml(this.policy),
      DEFAULT_DEBOUNCE_AND_THROTTLE_MS,
    );
  },
  beforeUnmount() {
    this.debouncedSyncConfiguration?.cancel();
  },
  methods: {
    areManifestsEqual(manifest) {
      const policyManifest = policyToYaml(this.policy, this.selectedPolicyType);
      return policyManifest === manifest;
    },
    addAction({ scanner = DEFAULT_SCANNER, isOptimized = false } = { scanner: DEFAULT_SCANNER }) {
      if (!this.policy.actions?.length) {
        this.policy = {
          ...this.policy,
          actions: [],
        };
      }

      // A newly added action has no prior saved state to preserve, so it always gets secure
      // defaults, even when editing an already-existing policy.
      const action = buildScannerAction({
        scanner,
        isOptimized,
        withDefaultVariables: true,
        applySecureDefaults: true,
      });

      this.policy.actions.push(action);
      this.updateYamlEditorValue(this.policy);
      this.revalidateBusinessLogicScan();
    },
    addRule() {
      if (!this.policy.rules?.length) {
        this.policy.rules = [];
      }

      this.policy.rules.push(buildDefaultPipeLineRule());
      this.updateYamlEditorValue(this.policy);
      this.revalidateBusinessLogicScan();
    },
    cancelPolicySubmit() {
      this.policyModificationAction = null;
      this.showPerformanceWarningModal = false;
    },
    confirmPolicySubmit() {
      this.showPerformanceWarningModal = false;
      this.dismissPerformanceWarningModal = true;
      this.handleModifyPolicy(this.policyModificationAction);
    },
    removeActionOrRule(type, index) {
      this.policy[type].splice(index, 1);
      this.updateYamlEditorValue(this.policy);
      this.revalidateBusinessLogicScan();
    },
    updateActionOrRule(type, index, values) {
      this.policy[type].splice(index, 1, values);
      if (type === this.$options.ACTION) {
        this.policy = addDefaultVariablesToPolicy({ policy: this.policy });
      }
      this.updateYamlEditorValue(this.policy);
      this.revalidateBusinessLogicScan();
    },
    revalidateBusinessLogicScan() {
      const { businessLogicScans } = validatePolicy(this.policy);
      const nextParsingError = { ...this.parsingError };
      delete nextParsingError.businessLogicScans;

      this.parsingError = businessLogicScans
        ? { ...nextParsingError, businessLogicScans }
        : nextParsingError;
    },
    changeEditorMode(mode) {
      this.mode = mode;

      if (mode === EDITOR_MODE_RULE) {
        this.debouncedSyncConfiguration.cancel();
        this.policy = addDefaultVariablesToPolicy({ policy: this.policy });
        this.updateYamlEditorValue(this.policy);

        this.configType = getConfiguration(this.policy);
      }
    },
    handleActionBuilderParsingError(key) {
      this.parsingError = { ...this.parsingError, actions: true };
      this.specificActionSectionError = ERROR_MESSAGE_MAP[key] || '';
    },
    handleRemoveProperty(property) {
      const { [property]: removedProperty, ...updatedPolicy } = this.policy;
      this.policy = updatedPolicy;
      this.updateYamlEditorValue(this.policy);
    },
    handleUpdateProperty(property, value) {
      this.policy[property] = value;
      this.updateYamlEditorValue(this.policy);
    },
    hasPerformanceRisk() {
      return checkForPerformanceRisk({
        namespaceType: this.namespaceType,
        policy: this.policy,
        projectsCount: this.projectsCount,
      });
    },
    async handleModifyPolicy(action) {
      if (this.hasPerformanceRisk() && !this.dismissPerformanceWarningModal) {
        this.policyModificationAction = action;
        this.showPerformanceWarningModal = true;
        return;
      }

      /**
       * backend only accepts the old format
       * policy body is extracted
       * and policy type is added to a policy body
       */
      const policy = extractPolicyContent({
        manifest: this.yamlEditorValue,
        type: this.selectedPolicyType,
        withType: true,
      });

      this.$emit('save', { action, policy: policyBodyToYaml(policy) });
    },
    updateConfigType(value) {
      this.debouncedSyncConfiguration.cancel();
      this.configType = value;
      this.configTypeSwitchedByYaml = false;
    },
    updateOptimizedAction({ enabled, scanner }) {
      if (enabled) {
        this.addAction({ scanner, isOptimized: true });
      } else {
        this.policy.actions = this.policy.actions?.filter((action) => action.scan !== scanner);
        this.updateYamlEditorValue(this.policy);
        this.revalidateBusinessLogicScan();
      }
    },
    updateRuleStrategy({ strategy, rules }) {
      this.conditionStrategy = strategy;
      this.policy.rules = rules;
      this.updateYamlEditorValue(this.policy);
      this.revalidateBusinessLogicScan();
    },
    updateYaml(manifest) {
      if (this.areManifestsEqual(manifest)) {
        return;
      }

      const { policy, parsingError } = createPolicyObject(manifest);
      this.yamlEditorValue = manifest;
      this.policy = policy;
      this.parsingError = parsingError;
      this.specificActionSectionError = '';

      this.debouncedSyncConfiguration();
    },
    // The template view cannot show every policy, so a YAML edit has to be able to leave it.
    syncConfigurationWithYaml(policy) {
      if (isEmpty(policy)) {
        return;
      }

      const fitsTemplateView = getConfiguration(policy) === SELECTION_CONFIG_DEFAULT;
      const wasInTemplateView = this.configType === SELECTION_CONFIG_DEFAULT;

      if (!fitsTemplateView) {
        this.configType = SELECTION_CONFIG_CUSTOM;
      } else if (this.configTypeSwitchedByYaml) {
        this.configType = SELECTION_CONFIG_DEFAULT;
      }

      if (fitsTemplateView) {
        this.conditionStrategy = getPredefinedRuleStrategy(policy.rules);
      }

      this.configTypeSwitchedByYaml =
        !fitsTemplateView && (this.configTypeSwitchedByYaml || wasInTemplateView);
    },
    updateYamlEditorValue(policy) {
      this.yamlEditorValue = policyToYaml(policy, this.selectedPolicyType);
    },
  },
};
</script>

<template>
  <editor-layout
    v-if="!disableScanPolicyUpdate"
    :is-editing="isEditing"
    :is-removing-policy="isDeleting"
    :is-updating-policy="isCreating"
    :policy="policy"
    :yaml-editor-value="yamlEditorValue"
    @remove-policy="handleModifyPolicy($options.SECURITY_POLICY_ACTIONS.REMOVE)"
    @save-policy="handleModifyPolicy"
    @remove-property="handleRemoveProperty"
    @update-property="handleUpdateProperty"
    @update-yaml="updateYaml"
    @update-editor-mode="changeEditorMode"
  >
    <template #actions>
      <div class="gl-mt-5">
        <h4>{{ s__('SecurityOrchestration|Scan execution configuration') }}</h4>
        <div class="gl-mb-5">
          <gl-sprintf
            :message="
              s__(
                'SecurityOrchestration|Choose optimization preset %{linkStart}Help me choose%{linkEnd}',
              )
            "
          >
            <template #link="{ content }">
              <gl-link :href="$options.i18n.scanExecutionPolicyHelpPage" target="_blank">
                <gl-icon name="information-o" />
                {{ content }}
              </gl-link>
            </template>
          </gl-sprintf>
        </div>
        <div data-testid="configuration-selection">
          <h5>{{ s__('SecurityOrchestration|Configuration type') }}</h5>
          <gl-form-radio-group
            :checked="configType"
            :options="configurationOptions"
            data-testid="enforcement-selection"
            @input="updateConfigType"
          />
        </div>
        <section-layout class="gl-pt-0" :show-remove-button="false">
          <template #content>
            <div v-if="isDefaultConfig" data-testid="default-action-config">
              <rule-strategy-selector :strategy="conditionStrategy" @changed="updateRuleStrategy" />
              <optimized-scan-selector
                :actions="actions"
                :disabled="addActionButtonDisabled"
                @change="updateOptimizedAction"
              />
            </div>
            <div v-if="!isDefaultConfig" data-testid="custom-action-config">
              <disabled-section
                :disabled="parsingError.actions"
                :error="actionSectionError"
                :alert-title="actionSectionAlertTitle"
                data-testid="disabled-action"
              >
                <template #title>
                  <h4>{{ $options.i18n.ACTIONS_LABEL }}</h4>
                </template>

                <scan-action
                  v-for="(action, index) in actions"
                  :key="action.id"
                  :data-testid="`action-${index}`"
                  class="gl-mb-4"
                  :init-action="action"
                  :action-index="index"
                  :error-sources="errorSources"
                  :is-editing="isEditing"
                  @changed="updateActionOrRule($options.ACTION, index, $event)"
                  @remove="removeActionOrRule($options.ACTION, index)"
                  @parsing-error="handleActionBuilderParsingError"
                />

                <div class="gl-mb-5 gl-rounded-base gl-bg-subtle gl-p-5">
                  <span v-gl-tooltip :title="addActionButtonTitle" data-testid="add-action-wrapper">
                    <gl-button
                      :disabled="addActionButtonDisabled"
                      :loading="!securityPolicyLimitsSettled"
                      variant="link"
                      data-testid="add-action"
                      @click="addAction"
                    >
                      {{ $options.i18n.ADD_ACTION_LABEL }}
                    </gl-button>
                  </span>
                </div>
              </disabled-section>
              <disabled-section
                :disabled="parsingError.rules"
                :error="conditionSectionError"
                :alert-title="conditionSectionAlertTitle"
                data-testid="disabled-rule"
              >
                <template #title>
                  <h4>{{ $options.i18n.CONDITIONS_LABEL }}</h4>
                </template>

                <rule-section
                  v-for="(rule, index) in policy.rules"
                  :key="rule.id"
                  :data-testid="`rule-${index}`"
                  class="gl-mb-4"
                  :init-rule="rule"
                  :rule-index="index"
                  @changed="updateActionOrRule($options.RULE, index, $event)"
                  @remove="removeActionOrRule($options.RULE, index)"
                />

                <div class="gl-mb-5 gl-rounded-base gl-bg-subtle gl-p-5">
                  <gl-button variant="link" data-testid="add-rule" @click="addRule">
                    {{ $options.i18n.ADD_CONDITION_LABEL }}
                  </gl-button>
                </div>
              </disabled-section>
            </div>
          </template>
        </section-layout>
      </div>
    </template>

    <template #settings>
      <disabled-section :disabled="false">
        <template #title>
          <h4>{{ s__('SecurityOrchestration|Additional configuration') }}</h4>
        </template>

        <skip-ci-selector :skip-ci-configuration="policy.skip_ci" @changed="handleUpdateProperty" />
      </disabled-section>
    </template>

    <template #modal>
      <overload-warning-modal
        :visible="showPerformanceWarningModal"
        @cancel-submit="cancelPolicySubmit"
        @confirm-submit="confirmPolicySubmit"
      />
    </template>
  </editor-layout>

  <gl-empty-state
    v-else
    :description="
      s__('SecurityOrchestration|Scan execution policies can only be created by project owners.')
    "
    :primary-button-link="documentationPath"
    :primary-button-text="__('Learn more')"
    :svg-path="policyEditorEmptyStateSvgPath"
    :svg-height="null"
    title=""
  />
</template>

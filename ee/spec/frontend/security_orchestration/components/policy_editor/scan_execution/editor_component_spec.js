import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { GlEmptyState, GlFormRadioGroup, GlToggle } from '@gitlab/ui';
import { uniqueId } from 'lodash-es';
import { DEFAULT_DEBOUNCE_AND_THROTTLE_MS } from '~/lib/utils/constants';
import EditorComponent from 'ee/security_orchestration/components/policy_editor/scan_execution/editor_component.vue';
import RuleSection from 'ee/security_orchestration/components/policy_editor/scan_execution/rule/rule_section.vue';
import ActionBuilder from 'ee/security_orchestration/components/policy_editor/scan_execution/action/scan_action.vue';
import OverloadWarningModal from 'ee/security_orchestration/components/overload_warning_modal.vue';
import waitForPromises from 'helpers/wait_for_promises';
import createMockApollo from 'helpers/mock_apollo_helper';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import EditorLayout from 'ee/security_orchestration/components/policy_editor/editor_layout.vue';
import SkipCiSelector from 'ee/security_orchestration/components/policy_editor/skip_ci_selector.vue';
import getGroupProjectsCount from 'ee/security_orchestration/graphql/queries/get_group_project_count.query.graphql';
import securityPolicyLimitsQuery from 'ee/security_orchestration/graphql/queries/security_policy_limits.query.graphql';
import {
  SCAN_EXECUTION_DEFAULT_POLICY_WITH_SCOPE,
  SCAN_EXECUTION_DEFAULT_POLICY,
  ASSIGNED_POLICY_PROJECT,
  actionId,
  ruleId,
} from 'ee_jest/security_orchestration/mocks/mock_data';
import {
  buildScannerAction,
  buildDefaultPipeLineRule,
  buildDefaultScheduleRule,
  STRATEGIES_RULE_MAP,
} from 'ee/security_orchestration/components/policy_editor/scan_execution/lib';

import { NAMESPACE_TYPES } from 'ee/security_orchestration/constants';
import {
  mockDastScanExecutionManifest,
  mockDastScanExecutionObject,
  mockInvalidActionScanExecutionObject,
  mockInvalidRuleScanExecutionObject,
  mockUnsupportedCadenceScanExecutionObject,
  mockScheduledTemplateScanExecutionObject,
  mockScheduleScanExecutionObject,
  mockScanExecutionWithDefaultVariablesManifest,
  mockCustomScanExecutionWithDefaultVariablesManifest,
  mockCustomScanExecutionObject,
} from 'ee_jest/security_orchestration/mocks/mock_scan_execution_policy_data';

import {
  ACTION_SECTION_DISABLE_ERROR,
  CONDITION_SECTION_DISABLE_ERROR,
  EDITOR_MODE_RULE,
  SECURITY_POLICY_ACTIONS,
  UNSUPPORTED_BUSINESS_LOGIC_SCAN_DISABLE_ERROR,
  UNSUPPORTED_BUSINESS_LOGIC_SCAN_TITLE,
  UNSUPPORTED_CADENCE_DISABLE_ERROR,
  UNSUPPORTED_CADENCE_TITLE,
} from 'ee/security_orchestration/components/policy_editor/constants';
import {
  DEFAULT_CONDITION_STRATEGY,
  DEFAULT_SCANNER,
  SCAN_EXECUTION_PIPELINE_RULE,
  POLICY_ACTION_BUILDER_TAGS_ERROR_KEY,
  POLICY_ACTION_BUILDER_DAST_PROFILES_ERROR_KEY,
  RUNNER_TAGS_PARSING_ERROR,
  DAST_SCANNERS_PARSING_ERROR,
  SELECTION_CONFIG_CUSTOM,
} from 'ee/security_orchestration/components/policy_editor/scan_execution/constants';
import { RULE_KEY_MAP } from 'ee/security_orchestration/components/policy_editor/scan_execution/lib/rules';
import {
  DEFAULT_SKIP_SI_CONFIGURATION,
  SCAN_EXECUTION_POLICY_TYPE,
} from 'ee/security_orchestration/components/constants';
import { policyBodyToYaml } from 'ee/security_orchestration/components/policy_editor/utils';
import { fromYaml } from 'ee/security_orchestration/components/utils';
import OptimizedScanSelector from 'ee/security_orchestration/components/policy_editor/scan_execution/action/optimized_scan_selector.vue';
import RuleStrategySelector from 'ee/security_orchestration/components/policy_editor/scan_execution/rule/strategy_selector.vue';
import { goToYamlMode } from '../policy_editor_helper';

jest.mock('lodash-es', () => ({
  ...jest.requireActual('lodash-es'),
  debounce: (fn) => {
    const sharedMock = jest.requireActual('jest/__mocks__/lodash-es/debounce').default;
    return sharedMock(fn);
  },
  uniqueId: jest.fn(),
}));

describe('EditorComponent', () => {
  let wrapper;
  const defaultProjectPath = 'path/to/project';
  const policyEditorEmptyStateSvgPath = 'path/to/svg';
  const scanPolicyDocumentationPath = 'path/to/docs';

  const mockCountResponse = (count = 0) =>
    jest.fn().mockResolvedValue({
      data: {
        group: {
          id: '1',
          projects: {
            count,
          },
        },
      },
    });

  const mockLimitsResponse = (maxActions = 10) =>
    jest.fn().mockResolvedValue({
      data: {
        namespace: {
          __typename: 'Namespace',
          id: 'gid://gitlab/Namespaces::ProjectNamespace/1',
          securityPolicyLimits: {
            __typename: 'SecurityPolicyLimits',
            scanExecution: {
              __typename: 'ScanExecutionPolicyLimits',
              maxAllowed: 5,
              maxActiveReached: false,
              maxActions,
              maxSchedules: 5,
            },
            approval: {
              __typename: 'SecurityPolicyTypeLimits',
              maxAllowed: 5,
              maxActiveReached: false,
            },
            pipelineExecution: {
              __typename: 'SecurityPolicyTypeLimits',
              maxAllowed: 5,
              maxActiveReached: false,
            },
            vulnerabilityManagement: {
              __typename: 'SecurityPolicyTypeLimits',
              maxAllowed: 5,
              maxActiveReached: false,
            },
          },
        },
      },
    });

  let limitsHandler;

  const createMockApolloProvider = (handler, limitsQueryHandler) => {
    Vue.use(VueApollo);

    return createMockApollo([
      [getGroupProjectsCount, handler],
      [securityPolicyLimitsQuery, limitsQueryHandler],
    ]);
  };

  const factory = ({
    propsData = {},
    provide = {},
    handler = mockCountResponse(),
    limitsQueryHandler = mockLimitsResponse(),
  } = {}) => {
    limitsHandler = limitsQueryHandler;
    wrapper = shallowMountExtended(EditorComponent, {
      apolloProvider: createMockApolloProvider(handler, limitsHandler),
      propsData: {
        selectedPolicyType: SCAN_EXECUTION_POLICY_TYPE,
        errorSources: [],
        isCreating: false,
        isDeleting: false,
        isEditing: false,
        ...propsData,
      },
      provide: {
        policyEditorEmptyStateSvgPath,
        namespacePath: defaultProjectPath,
        namespaceType: NAMESPACE_TYPES.GROUP,
        scanPolicyDocumentationPath,
        ...provide,
      },
      stubs: {
        SkipCiSelector,
      },
    });
  };

  const factoryWithExistingPolicy = ({ policy = {}, provide = {} } = {}) => {
    return factory({
      propsData: {
        assignedPolicyProject: ASSIGNED_POLICY_PROJECT,
        existingPolicy: { ...mockDastScanExecutionObject, ...policy },
        isEditing: true,
      },
      provide,
    });
  };

  const findAddActionButton = () => wrapper.findComponentByTestId('add-action');
  const findAddActionButtonWrapper = () => wrapper.findByTestId('add-action-wrapper');
  const findAddRuleButton = () => wrapper.findComponentByTestId('add-rule');
  const findEmptyState = () => wrapper.findComponent(GlEmptyState);
  const findPolicyEditorLayout = () => wrapper.findComponent(EditorLayout);
  const findActionBuilder = () => wrapper.findComponent(ActionBuilder);
  const findAllActionBuilders = () => wrapper.findAllComponents(ActionBuilder);
  const findRuleSection = () => wrapper.findComponent(RuleSection);
  const findAllRuleSections = () => wrapper.findAllComponents(RuleSection);
  const findOverloadWarningModal = () => wrapper.findComponent(OverloadWarningModal);
  const findDisabledAction = () => wrapper.findComponentByTestId('disabled-action');
  const findDisabledRule = () => wrapper.findComponentByTestId('disabled-rule');
  const findSkipCiSelector = () => wrapper.findComponent(SkipCiSelector);
  const findOptimizedScanSelector = () => wrapper.findComponent(OptimizedScanSelector);
  const findRuleStrategySelector = () => wrapper.findComponent(RuleStrategySelector);
  const findConfigurationSelection = () => wrapper.findByTestId('configuration-selection');
  const findRadioFormGroup = () => wrapper.findComponent(GlFormRadioGroup);
  const findActionBuilderCustomConfig = () => wrapper.findByTestId('custom-action-config');
  const findActionBuilderDefaultConfig = () => wrapper.findByTestId('default-action-config');
  const findActionBuilderDefaultConfigRadioButton = () => findRadioFormGroup().props('options')[0];

  const selectScheduleRule = async () => {
    await findRuleSection().vm.$emit('changed', buildDefaultScheduleRule());
  };

  const navigateToCustomMode = async () => {
    await findRadioFormGroup().vm.$emit('input', SELECTION_CONFIG_CUSTOM);
  };

  beforeEach(() => {
    uniqueId
      .mockImplementationOnce(jest.fn((prefix) => `${prefix}0`))
      .mockImplementationOnce(jest.fn((prefix) => `${prefix}1`))
      .mockImplementationOnce(jest.fn((prefix) => `${prefix}2`));
  });

  describe('default', () => {
    describe('scope', () => {
      it.each`
        namespaceType              | expected
        ${NAMESPACE_TYPES.GROUP}   | ${SCAN_EXECUTION_DEFAULT_POLICY_WITH_SCOPE}
        ${NAMESPACE_TYPES.PROJECT} | ${SCAN_EXECUTION_DEFAULT_POLICY}
      `('renders default policy for a $namespaceType', ({ namespaceType, expected }) => {
        factory({ provide: { namespaceType } });

        expect(findPolicyEditorLayout().props('policy')).toEqual(expected);
        expect(findSkipCiSelector().exists()).toBe(true);
      });
    });

    describe('policy', () => {
      it('renders default and custom selections', () => {
        factory();
        expect(findConfigurationSelection().exists()).toBe(true);
      });

      it('renders optimized scanner by default', () => {
        factory();
        expect(findRadioFormGroup().attributes('checked')).toBe('default');
        expect(findActionBuilderDefaultConfigRadioButton().disabled).toBe(false);
      });

      it('does not show custom configuration section', () => {
        factory();
        expect(findActionBuilderDefaultConfig().exists()).toBe(true);
        expect(findActionBuilderCustomConfig().exists()).toBe(false);
      });

      describe('when the policy is incompatible', () => {
        beforeEach(async () => {
          factory();
          await navigateToCustomMode();

          // Add a DAST scan action, but there are many reasons the policy may be invalid for
          // optimized scans. See the getConfiguration method in
          // ee/app/assets/javascripts/security_orchestration/components/policy_editor/scan_execution/lib/index.js
          // for more info
          const dastAction = { scan: 'dast' };
          await findActionBuilder().vm.$emit('changed', dastAction);
        });

        it('disables default configuration', () => {
          expect(findRadioFormGroup().props('options')[0].disabled).toBe(true);
        });
      });
    });
  });

  describe('modifying a policy', () => {
    describe.each`
      status                           | action                            | event              | factoryFn                    | yamlEditorValue
      ${'creating a new policy'}       | ${undefined}                      | ${'save-policy'}   | ${factory}                   | ${policyBodyToYaml(fromYaml({ manifest: mockScanExecutionWithDefaultVariablesManifest, type: SCAN_EXECUTION_POLICY_TYPE }))}
      ${'updating an existing policy'} | ${undefined}                      | ${'save-policy'}   | ${factoryWithExistingPolicy} | ${mockDastScanExecutionManifest}
      ${'deleting an existing policy'} | ${SECURITY_POLICY_ACTIONS.REMOVE} | ${'remove-policy'} | ${factoryWithExistingPolicy} | ${mockDastScanExecutionManifest}
    `('when $status', ({ action, event, factoryFn, yamlEditorValue }) => {
      beforeEach(async () => {
        factoryFn();
        findPolicyEditorLayout().vm.$emit(event);
        await waitForPromises();
      });

      it('emits "save"', () => {
        expect(wrapper.emitted('save')).toEqual([[{ action, policy: yamlEditorValue }]]);
      });
    });
  });

  describe('when a user is not an owner of the project', () => {
    beforeEach(() => {
      factory({ propsData: { disableScanPolicyUpdate: true } });
    });

    it('displays the empty state with the appropriate properties', () => {
      const emptyState = findEmptyState();

      expect(emptyState.props('primaryButtonLink')).toMatch(scanPolicyDocumentationPath);
      expect(emptyState.props('primaryButtonLink')).toMatch('scan-execution-policy-editor');
      expect(emptyState.props('svgPath')).toBe(policyEditorEmptyStateSvgPath);
    });
  });

  describe('yaml mode', () => {
    beforeEach(factory);

    it('renders yaml mode properties correctly', () => {
      expect(findPolicyEditorLayout().props()).toMatchObject({
        parsingError: '',
        yamlEditorValue: mockScanExecutionWithDefaultVariablesManifest,
      });
    });

    describe('when "update-yaml" is emitted', () => {
      const newManifest = `name: test
enabled: true`;

      beforeEach(async () => {
        await findPolicyEditorLayout().vm.$emit('update-yaml', newManifest);
      });

      it('updates the yaml and policy object', () => {
        expect(findPolicyEditorLayout().props()).toMatchObject({
          parsingError: '',
          policy: expect.objectContaining({ enabled: true }),
          yamlEditorValue: newManifest,
        });
      });
    });

    const flushRender = async () => {
      await Vue.nextTick();
      await waitForPromises();
    };

    const flushDebouncedSwitch = async () => {
      await flushRender();
      jest.advanceTimersByTime(DEFAULT_DEBOUNCE_AND_THROTTLE_MS);
      await Vue.nextTick();
      await waitForPromises();
    };

    describe('when "update-yaml" stops the policy fitting the template view', () => {
      beforeEach(() => {
        global.JEST_DEBOUNCE_THROTTLE_TIMEOUT = DEFAULT_DEBOUNCE_AND_THROTTLE_MS;
      });

      afterEach(() => {
        global.JEST_DEBOUNCE_THROTTLE_TIMEOUT = undefined;
      });

      const templateShaped = (actions) =>
        policyBodyToYaml(
          fromYaml({
            manifest: policyBodyToYaml({
              ...mockScheduleScanExecutionObject,
              actions,
              rules: STRATEGIES_RULE_MAP.scheduled,
            }),
            type: SCAN_EXECUTION_POLICY_TYPE,
          }),
        );

      it.each`
        action                                            | label
        ${{ scan: 'business_logic', template: 'latest' }} | ${'a business logic action'}
        ${{ scan: 'dast' }}                               | ${'a DAST action'}
      `('leaves the template view for $label', async ({ action }) => {
        factory();
        await findPolicyEditorLayout().vm.$emit('update-yaml', templateShaped([action]));
        await flushDebouncedSwitch();

        expect(findRuleStrategySelector().exists()).toBe(false);
        expect(findDisabledAction().exists()).toBe(true);
      });

      describe('when the YAML changes the rules but still fits', () => {
        beforeEach(async () => {
          factory();
          await findPolicyEditorLayout().vm.$emit(
            'update-yaml',
            templateShaped([{ scan: 'sast', template: 'latest' }]),
          );
          await flushDebouncedSwitch();
        });

        it('shows the strategy the policy now has', () => {
          expect(findRuleStrategySelector().props('strategy')).toBe('scheduled');
        });
      });

      describe('while the YAML is being typed', () => {
        let templatePane;

        beforeEach(() => {
          factory();
          templatePane = findOptimizedScanSelector().vm;
        });

        describe('with a half-typed template value', () => {
          beforeEach(async () => {
            await findPolicyEditorLayout().vm.$emit(
              'update-yaml',
              templateShaped([{ scan: 'business_logic', template: 'lates' }]),
            );
            await flushRender();
            jest.advanceTimersByTime(DEFAULT_DEBOUNCE_AND_THROTTLE_MS - 1);
            await Vue.nextTick();
          });

          it('keeps the template view until the typing stops', () => {
            expect(findRuleStrategySelector().exists()).toBe(true);
          });
        });

        describe('after the value is finished', () => {
          beforeEach(async () => {
            await findPolicyEditorLayout().vm.$emit(
              'update-yaml',
              templateShaped([{ scan: 'business_logic', template: 'lates' }]),
            );
            await findPolicyEditorLayout().vm.$emit(
              'update-yaml',
              templateShaped([{ scan: 'sast', template: 'latest' }]),
            );
            await flushDebouncedSwitch();
          });

          it('keeps the same template view mounted', () => {
            expect(findOptimizedScanSelector().vm).toBe(templatePane);
          });
        });

        describe('with YAML that never fits the template view', () => {
          beforeEach(async () => {
            await findPolicyEditorLayout().vm.$emit(
              'update-yaml',
              templateShaped([{ scan: 'business_logic', template: 'lates' }]),
            );
            await findPolicyEditorLayout().vm.$emit(
              'update-yaml',
              templateShaped([{ scan: 'business_logic', template: 'latest' }]),
            );
            await flushRender();
            jest.advanceTimersByTime(DEFAULT_DEBOUNCE_AND_THROTTLE_MS - 1);
            await Vue.nextTick();
          });

          it('waits for the delay before leaving it', () => {
            expect(findRuleStrategySelector().exists()).toBe(true);
          });

          describe('and once the delay passes', () => {
            beforeEach(async () => {
              jest.advanceTimersByTime(1);
              await Vue.nextTick();
              await waitForPromises();
            });

            it('leaves it', () => {
              expect(findRuleStrategySelector().exists()).toBe(false);
            });
          });
        });
      });

      describe('when the YAML does not parse', () => {
        beforeEach(async () => {
          factory();
          await findPolicyEditorLayout().vm.$emit(
            'update-yaml',
            'scan_execution_policy:\n  - actions: []\n   bad: indent',
          );
          await flushDebouncedSwitch();
        });

        it('stays in the template view', () => {
          expect(findRuleStrategySelector().exists()).toBe(true);
        });
      });

      describe('after a business logic action', () => {
        beforeEach(async () => {
          factory();
          await findPolicyEditorLayout().vm.$emit(
            'update-yaml',
            templateShaped([{ scan: 'business_logic', template: 'latest' }]),
          );
          await flushDebouncedSwitch();
        });

        describe('and then YAML that does not parse', () => {
          beforeEach(async () => {
            await findPolicyEditorLayout().vm.$emit(
              'update-yaml',
              'scan_execution_policy:\n  - actions: []\n   bad: indent',
            );
            await flushDebouncedSwitch();
          });

          it('stays away from the template view', () => {
            expect(findRuleStrategySelector().exists()).toBe(false);
          });

          describe('and then YAML that fits the template view again', () => {
            beforeEach(async () => {
              await findPolicyEditorLayout().vm.$emit(
                'update-yaml',
                templateShaped([{ scan: 'sast', template: 'latest' }]),
              );
              await flushDebouncedSwitch();
            });

            it('returns to the template view', () => {
              expect(findRuleStrategySelector().exists()).toBe(true);
            });
          });
        });

        describe('and then YAML that fits the template view again', () => {
          beforeEach(async () => {
            await findPolicyEditorLayout().vm.$emit(
              'update-yaml',
              templateShaped([{ scan: 'sast', template: 'latest' }]),
            );
            await flushDebouncedSwitch();
          });

          it('returns to the template view', () => {
            expect(findRuleStrategySelector().exists()).toBe(true);
          });

          it('shows the strategy the policy now has', () => {
            expect(findRuleStrategySelector().props('strategy')).toBe('scheduled');
          });
        });
      });

      describe('after the user picked the custom view', () => {
        beforeEach(async () => {
          factory();
          await navigateToCustomMode();
          await findPolicyEditorLayout().vm.$emit(
            'update-yaml',
            templateShaped([{ scan: 'business_logic', template: 'latest' }]),
          );
          await flushDebouncedSwitch();
          await findPolicyEditorLayout().vm.$emit(
            'update-yaml',
            templateShaped([{ scan: 'sast', template: 'latest' }]),
          );
          await flushDebouncedSwitch();
        });

        it('stays in the custom view', () => {
          expect(findRuleStrategySelector().exists()).toBe(false);
        });
      });
    });

    describe('properties', () => {
      it.each`
        component        | oldValue | newValue
        ${'name'}        | ${''}    | ${'new policy name'}
        ${'description'} | ${''}    | ${'new description'}
        ${'enabled'}     | ${true}  | ${false}
      `('updates the $component property', async ({ component, newValue, oldValue }) => {
        expect(findPolicyEditorLayout().props('policy')[component]).toBe(oldValue);
        expect(findPolicyEditorLayout().props('yamlEditorValue')).toMatch(
          `${component}: ${oldValue}`,
        );

        await findPolicyEditorLayout().vm.$emit('update-property', component, newValue);

        expect(findPolicyEditorLayout().props('policy')[component]).toBe(newValue);
        expect(findPolicyEditorLayout().props('yamlEditorValue')).toMatch(
          `${component}: ${newValue}`,
        );
      });

      it('removes the policy scope property', async () => {
        const oldValue = {
          policy_scope: { compliance_frameworks: [{ id: 'id1' }, { id: 'id2' }] },
        };

        factoryWithExistingPolicy({ policy: oldValue });
        expect(findPolicyEditorLayout().props('policy').policy_scope).toEqual(
          oldValue.policy_scope,
        );
        await findPolicyEditorLayout().vm.$emit('remove-property', 'policy_scope');
        expect(findPolicyEditorLayout().props('policy').policy_scope).toBe(undefined);

        expect(findSkipCiSelector().findComponent(GlToggle).props('value')).toBe(
          !DEFAULT_SKIP_SI_CONFIGURATION.allowed,
        );
      });
    });
  });

  describe('rule builder', () => {
    beforeEach(() => {
      uniqueId.mockRestore();
    });

    describe('default configuration', () => {
      describe('rule strategy selector', () => {
        describe('when a change is emitted', () => {
          const rules = [{ branch_type: 'all' }];

          beforeEach(() => {
            factory();
          });

          it('updates the rules', async () => {
            expect(findRuleStrategySelector().props('strategy')).toBe(DEFAULT_CONDITION_STRATEGY);
            await findRuleStrategySelector().vm.$emit('changed', {
              strategy: 'any',
              rules,
            });
            expect(findRuleStrategySelector().props('strategy')).toBe('any');
            expect(findPolicyEditorLayout().props('policy').rules).toStrictEqual(rules);
          });
        });

        it('selects the pre-defined strategy for an existing policy', () => {
          factoryWithExistingPolicy({ policy: mockScheduledTemplateScanExecutionObject });
          expect(findRuleStrategySelector().props('strategy')).toBe('scheduled');
        });
      });
    });

    describe('custom configuration', () => {
      it('should add new rule', async () => {
        factory();
        await navigateToCustomMode();
        await findAddRuleButton().vm.$emit('click');

        expect(findPolicyEditorLayout().props('policy').rules).toStrictEqual([
          { branch_type: 'default', id: undefined, type: 'pipeline' },
          {
            branch_type: 'target_default',
            id: undefined,
            pipeline_sources: { including: ['merge_request_event'] },
            type: 'pipeline',
          },
          { branches: ['*'], id: undefined, type: 'pipeline' },
        ]);
        expect(findAllRuleSections()).toHaveLength(3);
      });

      it('should add a new rule if there are zero rules', async () => {
        await factory({
          propsData: { existingPolicy: { name: 'test', rules: [] }, isEditing: true },
        });
        expect(findAllRuleSections()).toHaveLength(0);
        await findAddRuleButton().vm.$emit('click');
        expect(findAllRuleSections()).toHaveLength(1);
      });

      it('should update rule', async () => {
        factory();
        await navigateToCustomMode();
        await findRuleSection().vm.$emit('changed', {
          ...RULE_KEY_MAP[SCAN_EXECUTION_PIPELINE_RULE](),
          branches: ['main'],
        });
        expect(findPolicyEditorLayout().props('policy').rules).toStrictEqual([
          { branches: ['main'], id: undefined, type: 'pipeline' },
          {
            branch_type: 'target_default',
            id: undefined,
            pipeline_sources: { including: ['merge_request_event'] },
            type: 'pipeline',
          },
        ]);
      });

      it('should remove rule', async () => {
        factory();
        await navigateToCustomMode();
        await findAddRuleButton().vm.$emit('click');

        expect(findAllRuleSections()).toHaveLength(3);
        expect(findPolicyEditorLayout().props('policy').rules).toHaveLength(3);
        expect(
          fromYaml({
            manifest: findPolicyEditorLayout().props('yamlEditorValue'),
            type: SCAN_EXECUTION_POLICY_TYPE,
          }).rules,
        ).toHaveLength(3);

        await findRuleSection().vm.$emit('remove', 1);

        expect(findAllRuleSections()).toHaveLength(2);
        expect(findPolicyEditorLayout().props('policy').rules).toHaveLength(2);
        expect(
          fromYaml({
            manifest: findPolicyEditorLayout().props('yamlEditorValue'),
            type: SCAN_EXECUTION_POLICY_TYPE,
          }).rules,
        ).toHaveLength(2);
      });
    });
  });

  describe('action builder', () => {
    beforeEach(() => {
      uniqueId.mockRestore();
    });

    describe('default configuration', () => {
      describe('optimized scan selector', () => {
        it('renders optimized scan selector', () => {
          factory();
          expect(findOptimizedScanSelector().exists()).toBe(true);
          expect(findOptimizedScanSelector().props()).toEqual({
            disabled: false,
            actions: [expect.objectContaining({ scan: 'secret_detection', template: 'latest' })],
          });
        });

        describe('when selected', () => {
          beforeEach(async () => {
            factory();
            await findOptimizedScanSelector().vm.$emit('change', {
              scanner: 'sast',
              enabled: true,
            });
          });

          it('adds new action', () => {
            const finalValue = [
              buildScannerAction({
                scanner: DEFAULT_SCANNER,
                isOptimized: true,
                withDefaultVariables: true,
                applySecureDefaults: true,
              }),
              buildScannerAction({
                scanner: 'sast',
                isOptimized: true,
                withDefaultVariables: true,
                applySecureDefaults: true,
              }),
            ];
            expect(findPolicyEditorLayout().props('policy').actions).toStrictEqual(finalValue);
            expect(
              fromYaml({
                manifest: findPolicyEditorLayout().props('yamlEditorValue'),
                type: SCAN_EXECUTION_POLICY_TYPE,
              }).actions,
            ).toStrictEqual(finalValue);
          });
        });

        describe('when deselected', () => {
          beforeEach(async () => {
            factory();
            await findOptimizedScanSelector().vm.$emit('change', {
              scanner: 'secret_detection',
              enabled: false,
            });
          });

          it('removes action', () => {
            expect(findPolicyEditorLayout().props('policy').actions).toStrictEqual([]);
            expect(
              fromYaml({
                manifest: findPolicyEditorLayout().props('yamlEditorValue'),
                type: SCAN_EXECUTION_POLICY_TYPE,
              }).actions,
            ).toStrictEqual([]);
          });
        });
      });
    });

    describe('custom configuration', () => {
      const newActions = [
        {
          scan: 'secret_detection',
          template: 'latest',
          scan_settings: { ignore_default_before_after_script: true },
          variables: {
            SECURE_ENABLE_LOCAL_CONFIGURATION: 'false',
          },
        },
      ];
      it('does not show default configuration section', async () => {
        factory();
        await navigateToCustomMode();
        expect(findActionBuilderDefaultConfig().exists()).toBe(false);
        expect(findActionBuilderCustomConfig().exists()).toBe(true);
      });

      it('adds new action', async () => {
        factory();
        await navigateToCustomMode();

        expect(findPolicyEditorLayout().props('policy').actions).toEqual(
          expect.objectContaining(newActions),
        );
        expect(
          fromYaml({
            manifest: findPolicyEditorLayout().props('yamlEditorValue'),
            type: SCAN_EXECUTION_POLICY_TYPE,
          }).actions,
        ).toEqual(expect.objectContaining(newActions));

        await findAddActionButton().vm.$emit('click');

        const finalValue = [
          buildScannerAction({
            scanner: DEFAULT_SCANNER,
            isOptimized: true,
            withDefaultVariables: true,
            applySecureDefaults: true,
          }),
          buildScannerAction({
            scanner: DEFAULT_SCANNER,
            withDefaultVariables: true,
            applySecureDefaults: true,
          }),
        ];

        expect(findPolicyEditorLayout().props('policy').actions).toEqual(finalValue);
        expect(
          fromYaml({
            manifest: findPolicyEditorLayout().props('yamlEditorValue'),
            type: SCAN_EXECUTION_POLICY_TYPE,
          }).actions,
        ).toEqual(finalValue);
      });

      it('adds a new action if the action property does not exist', async () => {
        factory({
          propsData: { existingPolicy: { name: 'test' }, isEditing: true },
        });
        await navigateToCustomMode();

        expect(findAllActionBuilders()).toHaveLength(0);

        await findAddActionButton().vm.$emit('click');

        expect(findAddActionButtonWrapper().attributes('title')).toBe('');
        expect(findAllActionBuilders()).toHaveLength(1);
      });

      describe('when adding a new action to an existing policy', () => {
        beforeEach(async () => {
          factory({
            propsData: { existingPolicy: { name: 'test' }, isEditing: true },
          });
          await navigateToCustomMode();

          await findAddActionButton().vm.$emit('click');
        });

        it('applies secure defaults', () => {
          expect(findPolicyEditorLayout().props('policy').actions).toEqual([
            buildScannerAction({
              scanner: DEFAULT_SCANNER,
              withDefaultVariables: true,
              applySecureDefaults: true,
            }),
          ]);
        });
      });

      describe('when editing an existing policy', () => {
        it('passes isEditing true to a newly-added action', async () => {
          factory({
            propsData: { existingPolicy: { name: 'test' }, isEditing: true },
          });
          await navigateToCustomMode();

          await findAddActionButton().vm.$emit('click');

          expect(findActionBuilder().props('isEditing')).toBe(true);
        });

        it('passes isEditing true to a pre-existing action', async () => {
          factory({
            propsData: {
              existingPolicy: {
                name: 'test',
                actions: [{ scan: 'secret_detection', id: 'action_0' }],
              },
              isEditing: true,
            },
          });
          await navigateToCustomMode();

          expect(findActionBuilder().props('isEditing')).toBe(true);
        });
      });

      it('updates action', async () => {
        factory();
        await navigateToCustomMode();

        const initialValue = [
          buildScannerAction({
            scanner: DEFAULT_SCANNER,
            withDefaultVariables: true,
            isOptimized: true,
            applySecureDefaults: true,
          }),
        ];

        expect(findPolicyEditorLayout().props('policy').actions).toStrictEqual(initialValue);
        expect(findPolicyEditorLayout().props('policy').actions).toEqual(
          expect.objectContaining(newActions),
        );
        expect(
          fromYaml({
            manifest: findPolicyEditorLayout().props('yamlEditorValue'),
            type: SCAN_EXECUTION_POLICY_TYPE,
          }).actions,
        ).toEqual(expect.objectContaining(newActions));

        const finalValue = [buildScannerAction({ scanner: 'sast', withDefaultVariables: true })];
        await findActionBuilder().vm.$emit('changed', finalValue[0]);

        expect(findPolicyEditorLayout().props('policy').actions).toStrictEqual(finalValue);
        expect(
          fromYaml({
            manifest: findPolicyEditorLayout().props('yamlEditorValue'),
            type: SCAN_EXECUTION_POLICY_TYPE,
          }).actions,
        ).toStrictEqual(finalValue);
      });

      it('removes action', async () => {
        factory();
        await navigateToCustomMode();
        await findAddActionButton().vm.$emit('click');

        expect(findAllActionBuilders()).toHaveLength(2);
        expect(findPolicyEditorLayout().props('policy').actions).toHaveLength(2);
        expect(
          fromYaml({
            manifest: findPolicyEditorLayout().props('yamlEditorValue'),
            type: SCAN_EXECUTION_POLICY_TYPE,
          }).actions,
        ).toHaveLength(2);

        await findActionBuilder().vm.$emit('remove', 1);

        expect(findAllActionBuilders()).toHaveLength(1);
        expect(findPolicyEditorLayout().props('policy').actions).toHaveLength(1);
        expect(
          fromYaml({
            manifest: findPolicyEditorLayout().props('yamlEditorValue'),
            type: SCAN_EXECUTION_POLICY_TYPE,
          }).actions,
        ).toHaveLength(1);
      });

      it('limits number of actions', async () => {
        const MAX_ACTIONS = 3;
        factory({ limitsQueryHandler: mockLimitsResponse(MAX_ACTIONS) });
        await waitForPromises();
        await navigateToCustomMode();

        expect(limitsHandler).toHaveBeenCalledWith({ fullPath: defaultProjectPath });

        expect(findAddActionButton().attributes().disabled).toBeUndefined();
        expect(findAllActionBuilders()).toHaveLength(1);

        await findAddActionButton().vm.$emit('click');
        await findAddActionButton().vm.$emit('click');

        expect(findAllActionBuilders()).toHaveLength(MAX_ACTIONS);
        expect(findAddActionButton().attributes().disabled).toBe('true');
        expect(findAddActionButtonWrapper().attributes('title')).toBe(
          'Policy has reached the maximum of 3 actions',
        );
        expect(findAllActionBuilders()).toHaveLength(3);
      });

      it('renders only as many actions as the queried limit allows', async () => {
        factory({
          propsData: {
            assignedPolicyProject: ASSIGNED_POLICY_PROJECT,
            existingPolicy: {
              ...mockDastScanExecutionObject,
              actions: [{ scan: 'sast' }, { scan: 'secret_detection' }],
            },
            isEditing: true,
          },
          limitsQueryHandler: mockLimitsResponse(1),
        });
        await waitForPromises();
        await navigateToCustomMode();

        expect(findAllActionBuilders()).toHaveLength(1);
      });

      describe.each`
        description                       | limitsQueryHandler
        ${'securityPolicyLimits is null'} | ${() => jest.fn().mockResolvedValue({ data: { namespace: { __typename: 'Namespace', id: 'gid://gitlab/Namespaces::ProjectNamespace/1', securityPolicyLimits: null } } })}
        ${'namespace is null'}            | ${() => jest.fn().mockResolvedValue({ data: { namespace: null } })}
        ${'the query returns an error'}   | ${() => jest.fn().mockResolvedValue({ errors: [{ message: 'Something failed' }] })}
        ${'maxActions is 0'}              | ${() => mockLimitsResponse(0)}
      `('when $description', ({ limitsQueryHandler }) => {
        const ELEVEN_ACTIONS = Array.from({ length: 11 }, () => ({ scan: 'sast' }));

        beforeEach(async () => {
          factory({
            propsData: {
              assignedPolicyProject: ASSIGNED_POLICY_PROJECT,
              existingPolicy: { ...mockDastScanExecutionObject, actions: ELEVEN_ACTIONS },
              isEditing: true,
            },
            limitsQueryHandler: limitsQueryHandler(),
          });
          await waitForPromises();
          await navigateToCustomMode();
        });

        it('applies no action limit', () => {
          expect(limitsHandler).toHaveBeenCalledWith({ fullPath: defaultProjectPath });
          expect(findAllActionBuilders()).toHaveLength(11);
          expect(findAddActionButton().attributes().disabled).toBeUndefined();
          expect(findAddActionButtonWrapper().attributes('title')).toBe('');
        });
      });

      describe('loading state of the add action button', () => {
        const serverError = () =>
          Object.assign(new Error('Internal Server Error'), { statusCode: 500 });

        const mountInCustomMode = async (limitsQueryHandler) => {
          factory({ limitsQueryHandler });
          await navigateToCustomMode();
        };

        it('is loading until the limits load', async () => {
          await mountInCustomMode(mockLimitsResponse());

          expect(findAddActionButton().props('loading')).toBe(true);

          await waitForPromises();

          expect(findAddActionButton().props('loading')).toBe(false);
        });

        it('stays loading while a failed request is retried', async () => {
          await mountInCustomMode(jest.fn().mockRejectedValue(serverError()));
          await waitForPromises();

          expect(findAddActionButton().props('loading')).toBe(true);

          jest.advanceTimersByTime(1000);
          await waitForPromises();
          jest.advanceTimersByTime(3000);
          await waitForPromises();

          expect(limitsHandler).toHaveBeenCalledTimes(3);
          expect(findAddActionButton().props('loading')).toBe(false);
          expect(findAddActionButton().attributes().disabled).toBeUndefined();
        });

        it('applies the limit once a retry succeeds', async () => {
          await mountInCustomMode(
            jest
              .fn()
              .mockRejectedValueOnce(serverError())
              .mockImplementation(mockLimitsResponse(1)),
          );
          await waitForPromises();
          jest.advanceTimersByTime(1000);
          await waitForPromises();

          expect(limitsHandler).toHaveBeenCalledTimes(2);
          expect(findAddActionButton().props('loading')).toBe(false);
          expect(findAddActionButton().attributes().disabled).toBe('true');
        });

        it('stops loading without a retry after a GraphQL error', async () => {
          await mountInCustomMode(
            jest.fn().mockResolvedValue({ errors: [{ message: 'Something failed' }] }),
          );
          await waitForPromises();

          expect(limitsHandler).toHaveBeenCalledTimes(1);
          expect(findAddActionButton().props('loading')).toBe(false);
          expect(findAddActionButton().attributes().disabled).toBeUndefined();
        });
      });
    });
  });

  describe('parsing errors', () => {
    describe.each`
      name               | errorKey                                         | error
      ${'tags'}          | ${POLICY_ACTION_BUILDER_TAGS_ERROR_KEY}          | ${RUNNER_TAGS_PARSING_ERROR}
      ${'DAST profiles'} | ${POLICY_ACTION_BUILDER_DAST_PROFILES_ERROR_KEY} | ${DAST_SCANNERS_PARSING_ERROR}
    `('when parsing of $name fails', ({ errorKey, error }) => {
      beforeEach(async () => {
        factory();
        await navigateToCustomMode();
        await findActionBuilder().vm.$emit('parsing-error', errorKey);
      });

      it('disables action section', () => {
        expect(findDisabledAction().props()).toEqual({ disabled: true, error, alertTitle: '' });
        expect(findDisabledRule().props()).toEqual({
          disabled: false,
          error: CONDITION_SECTION_DISABLE_ERROR,
          alertTitle: '',
        });
      });
    });

    it('disables action section for invalid action', () => {
      factory({
        propsData: { existingPolicy: mockInvalidActionScanExecutionObject, isEditing: true },
      });
      expect(findDisabledAction().props()).toEqual({
        disabled: true,
        error: ACTION_SECTION_DISABLE_ERROR,
        alertTitle: '',
      });
      expect(findDisabledRule().props()).toEqual({
        disabled: false,
        error: CONDITION_SECTION_DISABLE_ERROR,
        alertTitle: '',
      });
    });

    it('explains that rule mode cannot display the schedule for an unsupported cadence', () => {
      factory({
        propsData: { existingPolicy: mockUnsupportedCadenceScanExecutionObject, isEditing: true },
      });
      expect(findDisabledRule().props()).toEqual({
        disabled: true,
        error: UNSUPPORTED_CADENCE_DISABLE_ERROR,
        alertTitle: UNSUPPORTED_CADENCE_TITLE,
      });
    });

    describe('business logic scanning', () => {
      const scheduleRule = {
        id: ruleId,
        type: 'schedule',
        cadence: '0 9 * * *',
        branch_type: 'protected',
      };
      const businessLogicPolicy = {
        ...mockDastScanExecutionObject,
        actions: [{ id: actionId, scan: 'business_logic' }],
        rules: [scheduleRule],
      };

      const createComponent = (policy = {}) => {
        factory({
          propsData: { existingPolicy: { ...businessLogicPolicy, ...policy }, isEditing: true },
        });
      };

      describe('with only business logic actions and schedule rules', () => {
        beforeEach(() => {
          createComponent();
        });

        it('explains the policy is edited in YAML mode instead of calling it invalid', () => {
          expect(findDisabledAction().props()).toEqual({
            disabled: true,
            error: UNSUPPORTED_BUSINESS_LOGIC_SCAN_DISABLE_ERROR,
            alertTitle: UNSUPPORTED_BUSINESS_LOGIC_SCAN_TITLE,
          });
        });

        it('keeps the conditions editable', () => {
          expect(findDisabledRule().props('disabled')).toBe(false);
        });

        describe('when a condition is added', () => {
          beforeEach(async () => {
            await findAddRuleButton().vm.$emit('click');
          });

          it('switches to the generic message', () => {
            expect(findDisabledAction().props('error')).toBe(ACTION_SECTION_DISABLE_ERROR);
            expect(findDisabledAction().props('alertTitle')).toBe('');
          });
        });

        describe('when a condition becomes a pipeline rule', () => {
          beforeEach(async () => {
            await findRuleSection().vm.$emit('changed', buildDefaultPipeLineRule());
          });

          it('switches to the generic message', () => {
            expect(findDisabledAction().props('error')).toBe(ACTION_SECTION_DISABLE_ERROR);
            expect(findDisabledAction().props('alertTitle')).toBe('');
          });
        });

        describe('when the policy round trips through YAML mode', () => {
          let expectedManifest;

          beforeEach(async () => {
            expectedManifest = policyBodyToYaml(
              fromYaml({
                manifest: policyBodyToYaml(businessLogicPolicy),
                type: SCAN_EXECUTION_POLICY_TYPE,
              }),
            );

            goToYamlMode(findPolicyEditorLayout);
            findPolicyEditorLayout().vm.$emit('update-editor-mode', EDITOR_MODE_RULE);
            findPolicyEditorLayout().vm.$emit('save-policy');
            await waitForPromises();
          });

          it('saves the policy without loss', () => {
            expect(wrapper.emitted('save')[0][0].policy).toBe(expectedManifest);
          });
        });
      });

      describe('with a rule that has conflicting branches and branch_type', () => {
        beforeEach(() => {
          createComponent({
            actions: [{ id: actionId, scan: 'business_logic', template: 'latest' }],
            rules: [{ ...scheduleRule, branches: ['main'] }],
          });
        });

        it('shows the generic message', () => {
          expect(findDisabledAction().props('error')).toBe(ACTION_SECTION_DISABLE_ERROR);
          expect(findDisabledAction().props('alertTitle')).toBe('');
        });
      });

      describe('with a CI scan next to it', () => {
        beforeEach(() => {
          createComponent({
            actions: [
              { id: actionId, scan: 'business_logic' },
              { id: `${actionId}2`, scan: 'sast', template: 'latest' },
            ],
          });
        });

        it('shows the generic message', () => {
          expect(findDisabledAction().props('error')).toBe(ACTION_SECTION_DISABLE_ERROR);
          expect(findDisabledAction().props('alertTitle')).toBe('');
        });

        describe('when the CI scan is removed', () => {
          beforeEach(async () => {
            await findAllActionBuilders().at(1).vm.$emit('remove');
          });

          it('restores the business logic message', () => {
            expect(findDisabledAction().props('alertTitle')).toBe(
              UNSUPPORTED_BUSINESS_LOGIC_SCAN_TITLE,
            );
          });
        });
      });

      describe('with an extra pipeline rule', () => {
        beforeEach(() => {
          createComponent({
            rules: [scheduleRule, { id: `${ruleId}2`, type: 'pipeline', branches: ['*'] }],
          });
        });

        it('shows the generic message', () => {
          expect(findDisabledAction().props('alertTitle')).toBe('');
        });

        describe('when the pipeline rule is removed', () => {
          beforeEach(async () => {
            await findAllRuleSections().at(1).vm.$emit('remove');
          });

          it('restores the business logic message', () => {
            expect(findDisabledAction().props('alertTitle')).toBe(
              UNSUPPORTED_BUSINESS_LOGIC_SCAN_TITLE,
            );
          });
        });
      });

      describe('with a runner tags parsing error', () => {
        beforeEach(async () => {
          createComponent({ actions: [{ id: actionId, scan: 'sast', template: 'latest' }] });
          await findActionBuilder().vm.$emit('parsing-error', POLICY_ACTION_BUILDER_TAGS_ERROR_KEY);
        });

        describe('when a rule is edited', () => {
          beforeEach(async () => {
            await selectScheduleRule();
          });

          it('keeps the runner tags parsing error', () => {
            expect(findDisabledAction().props('disabled')).toBe(true);
            expect(findDisabledAction().props('error')).toBe(RUNNER_TAGS_PARSING_ERROR);
          });
        });
      });

      describe('when a business logic policy would have opened in the template view', () => {
        beforeEach(() => {
          createComponent({
            actions: [{ id: actionId, scan: 'business_logic', template: 'latest' }],
            rules: STRATEGIES_RULE_MAP.scheduled,
          });
        });

        it('opens in custom mode instead', () => {
          expect(findRuleStrategySelector().exists()).toBe(false);
          expect(findDisabledAction().props('error')).toBe(
            UNSUPPORTED_BUSINESS_LOGIC_SCAN_DISABLE_ERROR,
          );
        });
      });
    });

    it('does not affect rule section errors', async () => {
      factory({
        propsData: { existingPolicy: mockInvalidRuleScanExecutionObject, isEditing: true },
      });
      expect(findDisabledRule().props()).toEqual({
        disabled: true,
        error: CONDITION_SECTION_DISABLE_ERROR,
        alertTitle: '',
      });
      await findActionBuilder().vm.$emit('parsing-error', POLICY_ACTION_BUILDER_TAGS_ERROR_KEY);
      expect(findDisabledRule().props()).toEqual({
        disabled: true,
        error: CONDITION_SECTION_DISABLE_ERROR,
        alertTitle: '',
      });
    });
  });

  describe('performance warning modal', () => {
    describe('group', () => {
      describe('performance threshold not reached', () => {
        beforeEach(async () => {
          factory();
          await navigateToCustomMode();
        });

        describe('when performance threshold is not reached', () => {
          beforeEach(async () => {
            findPolicyEditorLayout().vm.$emit('save-policy');
            await waitForPromises();
          });

          it('saves policy', () => {
            expect(findOverloadWarningModal().props('visible')).toBe(false);
            expect(wrapper.emitted('save')[0]).toHaveLength(1);
          });
        });

        describe('when performance threshold is not reached and schedule rule is selected', () => {
          beforeEach(async () => {
            await selectScheduleRule();

            findPolicyEditorLayout().vm.$emit('save-policy');
            await waitForPromises();
          });

          it('saves policy', () => {
            expect(findOverloadWarningModal().props('visible')).toBe(false);
            expect(wrapper.emitted('save')[0]).toHaveLength(1);
          });
        });
      });

      describe('when performance threshold is reached but no schedule rules were selected', () => {
        beforeEach(async () => {
          factory({
            handler: mockCountResponse(1001),
          });
          await waitForPromises();

          findPolicyEditorLayout().vm.$emit('save-policy');
          await waitForPromises();
        });

        it('does not show the warning', () => {
          expect(findOverloadWarningModal().props('visible')).toBe(false);
          expect(wrapper.emitted('save')[0]).toHaveLength(1);
        });
      });

      describe('performance threshold reached', () => {
        beforeEach(async () => {
          factory({
            handler: mockCountResponse(1001),
          });

          await waitForPromises();
          await navigateToCustomMode();
        });

        describe('when performance threshold is reached but schedule rules were selected', () => {
          beforeEach(async () => {
            await selectScheduleRule();
            await waitForPromises();

            findPolicyEditorLayout().vm.$emit('save-policy');
            await waitForPromises();
          });

          it('shows the warning', () => {
            expect(findOverloadWarningModal().props('visible')).toBe(true);
            expect(wrapper.emitted('save')).toBeUndefined();
          });
        });

        it('dismisses the warning without saving the policy', async () => {
          await selectScheduleRule();
          await waitForPromises();

          findPolicyEditorLayout().vm.$emit('save-policy');
          await waitForPromises();

          expect(findOverloadWarningModal().props('visible')).toBe(true);
          expect(wrapper.emitted('save')).toBeUndefined();

          await findOverloadWarningModal().vm.$emit('cancel-submit');

          expect(findOverloadWarningModal().props('visible')).toBe(false);
          expect(wrapper.emitted('save')).toBeUndefined();
        });

        it('dismisses the warning and saves the policy', async () => {
          await selectScheduleRule();
          await waitForPromises();

          findPolicyEditorLayout().vm.$emit('save-policy');
          await waitForPromises();

          expect(findOverloadWarningModal().props('visible')).toBe(true);
          expect(wrapper.emitted('save')).toBeUndefined();

          await findOverloadWarningModal().vm.$emit('confirm-submit');
          await waitForPromises();

          expect(findOverloadWarningModal().props('visible')).toBe(false);
          expect(wrapper.emitted('save')[0]).toHaveLength(1);
          expect(wrapper.emitted('save')[0][0]).toMatchObject({ action: undefined });
        });

        it('dismisses the warning and deletes the policy', async () => {
          await selectScheduleRule();
          await waitForPromises();

          findPolicyEditorLayout().vm.$emit('remove-policy');
          await waitForPromises();

          expect(findOverloadWarningModal().props('visible')).toBe(true);
          expect(wrapper.emitted('save')).toBeUndefined();

          await findOverloadWarningModal().vm.$emit('confirm-submit');
          await waitForPromises();

          expect(findOverloadWarningModal().props('visible')).toBe(false);
          expect(wrapper.emitted('save')[0]).toHaveLength(1);
          expect(wrapper.emitted('save')[0][0]).toMatchObject({
            action: SECURITY_POLICY_ACTIONS.REMOVE,
          });
        });

        it('dismisses the warning without deleting the policy and then edits it', async () => {
          await selectScheduleRule();
          await waitForPromises();
          findPolicyEditorLayout().vm.$emit('remove-policy');
          await waitForPromises();
          await findOverloadWarningModal().vm.$emit('cancel-submit');
          findPolicyEditorLayout().vm.$emit('save-policy');
          await waitForPromises();
          await findOverloadWarningModal().vm.$emit('confirm-submit');
          await waitForPromises();

          expect(wrapper.emitted('save')[0]).toHaveLength(1);
          expect(wrapper.emitted('save')[0][0]).toMatchObject({ action: undefined });
        });

        it('also shows warning modal in yaml mode', async () => {
          await selectScheduleRule();
          await waitForPromises();

          goToYamlMode(findPolicyEditorLayout);
          findPolicyEditorLayout().vm.$emit('save-policy');
          await waitForPromises();

          expect(findOverloadWarningModal().props('visible')).toBe(true);
          expect(wrapper.emitted('save')).toBeUndefined();
        });
      });
    });

    describe('project', () => {
      beforeEach(async () => {
        factory({
          provide: {
            namespaceType: NAMESPACE_TYPES.PROJECT,
          },
          handler: mockCountResponse(1001),
        });

        await waitForPromises();
        await navigateToCustomMode();
      });

      describe('when performance threshold is reached but schedule rules were selected for a project', () => {
        beforeEach(async () => {
          await selectScheduleRule();
          await waitForPromises();

          findPolicyEditorLayout().vm.$emit('save-policy');
          await waitForPromises();
        });

        it('does not show the warning', () => {
          expect(findOverloadWarningModal().props('visible')).toBe(false);
          expect(wrapper.emitted('save')[0]).toHaveLength(1);
        });
      });
    });
  });

  describe('skip ci configuration', () => {
    const skipCi = {
      allowed: false,
      allowlist: {
        users: [{ id: 1 }, { id: 2 }],
      },
    };

    it('renders skip ci configuration', () => {
      factory();

      expect(findSkipCiSelector().exists()).toBe(true);
      expect(findSkipCiSelector().props('skipCiConfiguration')).toEqual(
        DEFAULT_SKIP_SI_CONFIGURATION,
      );
    });

    it('renders existing skip ci configuration', () => {
      factoryWithExistingPolicy({
        policy: {
          skip_ci: skipCi,
        },
      });

      expect(findSkipCiSelector().props('skipCiConfiguration')).toEqual(skipCi);
    });

    describe('when it is removed from yaml', () => {
      beforeEach(() => {
        factoryWithExistingPolicy({ policy: { skip_ci: skipCi } });
      });

      it('renders existing default skip ci configuration', async () => {
        expect(findSkipCiSelector().props('skipCiConfiguration')).toEqual(skipCi);
        await findPolicyEditorLayout().vm.$emit('update-yaml', mockDastScanExecutionManifest);
        expect(findSkipCiSelector().props('skipCiConfiguration')).toBe(undefined);
      });
    });
  });

  describe('new yaml format with type as a wrapper', () => {
    it('renders default yaml in new format', () => {
      factoryWithExistingPolicy({ policy: mockCustomScanExecutionObject });
      expect(findPolicyEditorLayout().props('yamlEditorValue')).toBe(
        mockCustomScanExecutionWithDefaultVariablesManifest,
      );
    });

    describe('when saved', () => {
      beforeEach(async () => {
        factory();
        findPolicyEditorLayout().vm.$emit('save-policy');
        await waitForPromises();
      });

      it('converts new policy format to old policy format', () => {
        expect(wrapper.emitted('save')).toEqual([
          [
            {
              action: undefined,
              policy: `name: ''
description: ''
enabled: true
policy_scope:
  projects:
    excluding: []
rules:
  - type: pipeline
    branch_type: default
  - type: pipeline
    branch_type: target_default
    pipeline_sources:
      including:
        - merge_request_event
actions:
  - scan: secret_detection
    template: latest
    scan_settings:
      ignore_default_before_after_script: true
    variables:
      SECURE_ENABLE_LOCAL_CONFIGURATION: 'false'
skip_ci:
  allowed: true
type: scan_execution_policy
`,
            },
          ],
        ]);
      });
    });
  });
});

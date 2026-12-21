import { GlSprintf, GlCollapsibleListbox } from '@gitlab/ui';
import SectionLayout from 'ee/security_orchestration/components/policy_editor/section_layout.vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import PolicyActionBuilder from 'ee/security_orchestration/components/policy_editor/scan_execution/action/scan_action.vue';
import ProjectDastProfileSelector from 'ee/security_orchestration/components/policy_editor/scan_execution/action/scan_filters/project_dast_profile_selector.vue';
import projectRunnerTags from 'ee/vue_shared/components/runner_tags_dropdown/graphql/get_project_runner_tags.query.graphql';
import groupRunnerTags from 'ee/vue_shared/components/runner_tags_dropdown/graphql/get_group_runner_tags.query.graphql';
import GroupDastProfileSelector from 'ee/security_orchestration/components/policy_editor/scan_execution/action/scan_filters/group_dast_profile_selector.vue';
import RunnerTagsFilter from 'ee/security_orchestration/components/policy_editor/scan_execution/action/scan_filters/runner_tags_filter.vue';
import CiVariablesSelectors from 'ee/security_orchestration/components/policy_editor/scan_execution/action/scan_filters/ci_variables_selectors.vue';
import TemplateSelector from 'ee/security_orchestration/components/policy_editor/scan_execution/action/scan_filters/template_selector.vue';
import ScanSettingsToggle from 'ee/security_orchestration/components/policy_editor/scan_execution/action/scan_filters/scan_settings_toggle.vue';
import { buildScannerAction } from 'ee/security_orchestration/components/policy_editor/scan_execution/lib';
import { NAMESPACE_TYPES } from 'ee/security_orchestration/constants';
import {
  REPORT_TYPE_DAST,
  REPORT_TYPE_DEPENDENCY_SCANNING,
  REPORT_TYPE_CONTAINER_SCANNING,
  REPORT_TYPE_API_FUZZING,
  REPORT_TYPE_COVERAGE_FUZZING,
} from '~/vue_shared/security_reports/constants';
import {
  DEFAULT_SCANNER,
  SCAN_EXECUTION_SCANNERS,
  SCANNER_HUMANIZED_TEMPLATE,
  SCANNER_HUMANIZED_TEMPLATE_ALT,
} from 'ee/security_orchestration/components/policy_editor/scan_execution/constants';
import { createMockApolloProvider } from 'ee_jest/security_configuration/dast_profiles/graphql/create_mock_apollo_provider';
import { RUNNER_TAG_LIST_MOCK } from 'ee_jest/vue_shared/components/runner_tags_dropdown/mocks/mocks';
import {
  DEFAULT_TEMPLATE,
  LATEST_TEMPLATE,
} from 'ee/security_orchestration/components/policy_editor/scan_execution/action/scan_filters/constants';

describe('PolicyActionBuilder', () => {
  let wrapper;
  let requestHandlers;
  const namespacePath = 'gid://gitlab/Project/20';
  const namespaceType = NAMESPACE_TYPES.PROJECT;
  const NEW_SCANNER = 'sast';
  const DEFAULT_ACTION = buildScannerAction({ scanner: DEFAULT_SCANNER });

  const defaultHandlerValue = (type = 'project') =>
    jest.fn().mockResolvedValue({
      data: {
        [type]: {
          id: namespacePath,
          runners: {
            nodes: RUNNER_TAG_LIST_MOCK,
          },
        },
      },
    });

  const createApolloProvider = (handlers) => {
    requestHandlers = handlers;
    return createMockApolloProvider([
      [projectRunnerTags, requestHandlers],
      [groupRunnerTags, requestHandlers],
    ]);
  };

  const factory = ({
    propsData = {},
    stubs = {},
    handlers = defaultHandlerValue(),
    provide = {},
  } = {}) => {
    wrapper = shallowMountExtended(PolicyActionBuilder, {
      apolloProvider: createApolloProvider(handlers),
      propsData: {
        initAction: DEFAULT_ACTION,
        actionIndex: 0,
        ...propsData,
      },
      provide: {
        namespacePath,
        namespaceType,
        ...provide,
      },
      stubs: {
        SectionLayout,
        GlSprintf,
        ...stubs,
      },
    });
  };

  const findActionSeperator = () => wrapper.findByTestId('action-and-label');
  const findCiVariablesSelectors = () => wrapper.findComponent(CiVariablesSelectors);
  const findTemplateFilter = () => wrapper.findComponent(TemplateSelector);
  const findDropdown = () => wrapper.findComponent(GlCollapsibleListbox);
  const findSprintf = () => wrapper.findComponent(GlSprintf);
  const findTagsFilter = () => wrapper.findComponent(RunnerTagsFilter);
  const findProjectDastSelector = () => wrapper.findComponent(ProjectDastProfileSelector);
  const findGroupDastSelector = () => wrapper.findComponent(GroupDastProfileSelector);
  const findAddVariableButton = () => wrapper.findComponentByTestId('add-variable-button');
  const findRemoveButton = () => wrapper.findComponentByTestId('remove-action');
  const findScanSettingsToggle = () => wrapper.findComponent(ScanSettingsToggle);

  it('renders default scanner', () => {
    factory();

    expect(findActionSeperator().exists()).toBe(false);
    expect(findDropdown().props()).toMatchObject({
      selected: DEFAULT_SCANNER,
      headerText: 'Select a scanner',
    });
  });

  it('only offers scanners a scan execution policy can run, excluding fuzzing', () => {
    factory();

    const offeredScanners = findDropdown()
      .props('items')
      .map(({ value }) => value);

    expect(offeredScanners).toEqual(Object.keys(SCAN_EXECUTION_SCANNERS));
    expect(offeredScanners).not.toContain(REPORT_TYPE_API_FUZZING);
    expect(offeredScanners).not.toContain(REPORT_TYPE_COVERAGE_FUZZING);
  });

  it.each`
    scanner                            | message
    ${REPORT_TYPE_DEPENDENCY_SCANNING} | ${SCANNER_HUMANIZED_TEMPLATE_ALT}
    ${REPORT_TYPE_CONTAINER_SCANNING}  | ${SCANNER_HUMANIZED_TEMPLATE_ALT}
    ${DEFAULT_SCANNER}                 | ${SCANNER_HUMANIZED_TEMPLATE}
  `('renders the action message correctly for $scanner', ({ scanner, message }) => {
    factory({
      propsData: { initAction: buildScannerAction({ scanner }) },
      stubs: { GlSprintf: true },
    });

    expect(findSprintf().attributes('message')).toBe(message);
  });

  it('renders the scanner action with the newly selected scanner', async () => {
    factory();
    await findDropdown().vm.$emit('select', NEW_SCANNER);

    expect(findActionSeperator().exists()).toBe(false);
    expect(findDropdown().props('selected')).toBe(NEW_SCANNER);
  });

  it('renders an additional action with the action seperator', () => {
    factory({ propsData: { actionIndex: 1 } });
    expect(findActionSeperator().exists()).toBe(true);
  });

  describe('when an action with tags changes scan type', () => {
    beforeEach(() => {
      factory({ propsData: { initAction: { ...DEFAULT_ACTION, tags: ['production'] } } });
    });

    it('emits the "changed" event with existing tags', async () => {
      expect(wrapper.emitted('changed')).toBe(undefined);

      await findDropdown().vm.$emit('select', NEW_SCANNER);
      expect(wrapper.emitted('changed')).toStrictEqual([
        [
          {
            ...buildScannerAction({ scanner: NEW_SCANNER, applySecureDefaults: true }),
            tags: ['production'],
          },
        ],
      ]);
    });
  });

  describe('when an action with variables changes scan type', () => {
    beforeEach(async () => {
      factory({ propsData: { initAction: { ...DEFAULT_ACTION, variables: { key: 'value' } } } });
      await findDropdown().vm.$emit('select', NEW_SCANNER);
    });

    it('removes the variables', () => {
      expect(wrapper.emitted('changed')).toStrictEqual([
        [buildScannerAction({ scanner: NEW_SCANNER, applySecureDefaults: true })],
      ]);
    });
  });

  describe('secure defaults', () => {
    describe('when the scan type is changed while creating a new policy', () => {
      beforeEach(async () => {
        factory({ propsData: { isEditing: false } });
        await findDropdown().vm.$emit('select', NEW_SCANNER);
      });

      it('applies secure defaults', () => {
        expect(wrapper.emitted('changed')).toStrictEqual([
          [buildScannerAction({ scanner: NEW_SCANNER, applySecureDefaults: true })],
        ]);
      });
    });

    describe('when the scan type is changed while editing an existing policy', () => {
      beforeEach(async () => {
        factory({ propsData: { isEditing: true } });
        await findDropdown().vm.$emit('select', NEW_SCANNER);
      });

      it('does not apply secure defaults', () => {
        expect(wrapper.emitted('changed')).toStrictEqual([
          [buildScannerAction({ scanner: NEW_SCANNER })],
        ]);
      });
    });

    describe('when the action already has scan settings', () => {
      const scanSettings = { ignore_default_before_after_script: false };

      describe.each([true, false])(
        'when the scan type is changed and isEditing is %s',
        (isEditing) => {
          beforeEach(async () => {
            factory({
              propsData: {
                isEditing,
                initAction: { ...DEFAULT_ACTION, scan_settings: scanSettings },
              },
            });
            await findDropdown().vm.$emit('select', NEW_SCANNER);
          });

          it('keeps them', () => {
            expect(wrapper.emitted('changed')).toStrictEqual([
              [{ ...buildScannerAction({ scanner: NEW_SCANNER }), scan_settings: scanSettings }],
            ]);
          });
        },
      );
    });

    describe('when a DAST profile is selected', () => {
      const dastAction = buildScannerAction({ scanner: REPORT_TYPE_DAST });
      const profiles = { scannerProfile: 'scanner', siteProfile: 'site' };
      const expectedAction = buildScannerAction({
        scanner: REPORT_TYPE_DAST,
        id: dastAction.id,
        ...profiles,
      });

      describe.each`
        namespaceTypeValue         | findSelector               | eventName
        ${NAMESPACE_TYPES.PROJECT} | ${findProjectDastSelector} | ${'profiles-selected'}
        ${NAMESPACE_TYPES.GROUP}   | ${findGroupDastSelector}   | ${'set-profile'}
      `('in a $namespaceTypeValue', ({ namespaceTypeValue, findSelector, eventName }) => {
        describe.each([true, false])('when isEditing is %s', (isEditing) => {
          const scanSettings = { ignore_default_before_after_script: true };

          beforeEach(async () => {
            factory({
              propsData: { isEditing, initAction: { ...dastAction, scan_settings: scanSettings } },
              provide: { namespaceType: namespaceTypeValue },
            });
            await findSelector().vm.$emit(eventName, profiles);
          });

          it('keeps the existing scan settings', () => {
            expect(wrapper.emitted('changed')).toStrictEqual([
              [{ ...expectedAction, scan_settings: scanSettings }],
            ]);
          });
        });

        it('does not add scan settings the action does not have', async () => {
          factory({
            propsData: { isEditing: false, initAction: dastAction },
            provide: { namespaceType: namespaceTypeValue },
          });
          await findSelector().vm.$emit(eventName, profiles);

          expect(wrapper.emitted('changed')).toStrictEqual([[expectedAction]]);
        });
      });
    });
  });

  describe('when the remove button is clicked', () => {
    beforeEach(() => {
      factory();
    });

    it('emits the "removed" event', async () => {
      expect(wrapper.emitted('remove')).toBe(undefined);

      await findRemoveButton().vm.$emit('click');
      expect(wrapper.emitted('remove')).toStrictEqual([[]]);
    });
  });

  describe('scan filters', () => {
    describe('runner tags filter', () => {
      it('shows runner tags filter', () => {
        factory();

        expect(findTagsFilter().exists()).toBe(true);
      });

      describe('when action tags are changed', () => {
        const NEW_TAGS = ['main', 'release'];

        beforeEach(() => {
          factory({ propsData: { initAction: { ...DEFAULT_ACTION, tags: ['staging'] } } });
        });

        it('emits the "changed" event', async () => {
          expect(wrapper.emitted('changed')).toBe(undefined);

          await findTagsFilter().vm.$emit('input', { tags: NEW_TAGS });
          expect(wrapper.emitted('changed')).toStrictEqual([
            [{ ...DEFAULT_ACTION, tags: NEW_TAGS }],
          ]);
        });
      });

      describe('when filter encounters a parsing error', () => {
        beforeEach(async () => {
          factory({ propsData: { initAction: { ...DEFAULT_ACTION, tags: ['staging'] } } });
          await findTagsFilter().vm.$emit('error');
        });

        it('emits an error', () => {
          expect(wrapper.emitted('parsing-error')).toHaveLength(1);
        });
      });

      describe('when the filter emits the "remove" event', () => {
        beforeEach(async () => {
          factory({ propsData: { initAction: { ...DEFAULT_ACTION, tags: ['staging'] } } });
          await findTagsFilter().vm.$emit('remove');
        });

        it('removes the "tags" property', () => {
          expect(wrapper.emitted('changed')).toStrictEqual([[DEFAULT_ACTION]]);
        });
      });
    });

    describe('template filter', () => {
      it('renders', () => {
        factory();
        expect(findTemplateFilter().exists()).toBe(true);
      });

      describe('when updated', () => {
        beforeEach(() => {
          factory({
            propsData: {
              initAction: {
                ...DEFAULT_ACTION,
                template: LATEST_TEMPLATE,
              },
            },
          });
          findTemplateFilter().vm.$emit('input', { template: DEFAULT_TEMPLATE });
        });

        it('emits "changed" with the updated value', () => {
          expect(wrapper.emitted('changed')).toEqual([
            [{ ...DEFAULT_ACTION, template: DEFAULT_TEMPLATE }],
          ]);
        });
      });

      describe('when removed', () => {
        beforeEach(() => {
          factory({
            propsData: {
              initAction: {
                ...DEFAULT_ACTION,
                template: LATEST_TEMPLATE,
              },
            },
          });
          findTemplateFilter().vm.$emit('remove');
        });

        it('emits "changed" with the updated value', () => {
          expect(wrapper.emitted('changed')).toEqual([[{ ...DEFAULT_ACTION }]]);
        });
      });
    });

    describe('ci variable filter', () => {
      it('initially hides ci variable filter', () => {
        factory();
        expect(findCiVariablesSelectors().exists()).toBe(false);
      });

      describe('when a variable is updated', () => {
        const VARIABLES = { key: 'new key', value: 'new value' };
        const NEW_VARIABLES = { '': '' };

        beforeEach(() => {
          factory({
            propsData: {
              initAction: {
                ...DEFAULT_ACTION,
                variables: { [VARIABLES.key]: VARIABLES.value },
              },
              variables: { test: 'test_value' },
            },
          });
          findCiVariablesSelectors().vm.$emit('input', { variables: NEW_VARIABLES });
        });

        it('emits "changed" with the updated variable', () => {
          expect(wrapper.emitted('changed')).toEqual([
            [{ ...DEFAULT_ACTION, variables: NEW_VARIABLES }],
          ]);
        });
      });
    });

    describe('scan filter selector', () => {
      beforeEach(() => {
        factory();
      });

      it('displays the add variable button', () => {
        expect(findAddVariableButton().exists()).toBe(true);
        expect(findAddVariableButton().attributes().disabled === undefined).toBe(true);
      });

      describe('when the scan filter selector selects it', () => {
        beforeEach(async () => {
          await findAddVariableButton().vm.$emit('click');
        });

        it('displays the ci variable filter', () => {
          expect(findAddVariableButton().exists()).toBe(false);
          expect(findCiVariablesSelectors().exists()).toBe(true);
        });
      });

      it('hides the ci variable filter if action has variables', () => {
        factory({ propsData: { initAction: { ...DEFAULT_ACTION, variables: { key: 'value' } } } });
        expect(findAddVariableButton().exists()).toBe(false);
      });
    });

    describe('scan settings toggle', () => {
      it('renders the scan settings toggle', () => {
        factory();
        expect(findScanSettingsToggle().exists()).toBe(true);
      });

      describe('when scan_settings is not defined', () => {
        beforeEach(() => {
          factory();
        });

        it('passes selected=false', () => {
          expect(findScanSettingsToggle().props('selected')).toBe(false);
        });
      });

      describe('when scan_settings.ignore_default_before_after_script is true', () => {
        beforeEach(() => {
          factory({
            propsData: {
              initAction: {
                ...DEFAULT_ACTION,
                scan_settings: { ignore_default_before_after_script: true },
              },
            },
          });
        });

        it('passes selected=true', () => {
          expect(findScanSettingsToggle().props('selected')).toBe(true);
        });
      });

      describe('when toggle is enabled', () => {
        beforeEach(() => {
          factory();
          findScanSettingsToggle().vm.$emit('input', {
            scan_settings: { ignore_default_before_after_script: true },
          });
        });

        it('emits "changed" with scan_settings', () => {
          expect(wrapper.emitted('changed')).toEqual([
            [{ ...DEFAULT_ACTION, scan_settings: { ignore_default_before_after_script: true } }],
          ]);
        });
      });

      describe('when toggle is disabled', () => {
        beforeEach(() => {
          factory({
            propsData: {
              initAction: {
                ...DEFAULT_ACTION,
                scan_settings: { ignore_default_before_after_script: true },
              },
            },
          });
          findScanSettingsToggle().vm.$emit('remove');
        });

        it('emits "changed" without scan_settings', () => {
          expect(wrapper.emitted('changed')).toEqual([[DEFAULT_ACTION]]);
        });
      });
    });
  });

  describe('switching between group and project namespace', () => {
    it.each`
      namespaceTypeValue         | projectSelectorExist | groupSelectorExist
      ${NAMESPACE_TYPES.PROJECT} | ${true}              | ${false}
      ${NAMESPACE_TYPES.GROUP}   | ${false}             | ${true}
    `(
      'should display correct selector based on namespace type for DAST scan',
      ({ namespaceTypeValue, projectSelectorExist, groupSelectorExist }) => {
        factory({
          propsData: { initAction: { ...DEFAULT_ACTION, scan: REPORT_TYPE_DAST } },
          provide: { namespaceType: namespaceTypeValue },
        });

        expect(findProjectDastSelector().exists()).toBe(projectSelectorExist);
        expect(findGroupDastSelector().exists()).toBe(groupSelectorExist);
      },
    );
  });
});

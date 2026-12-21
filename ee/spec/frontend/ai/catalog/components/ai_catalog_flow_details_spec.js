import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import AiCatalogFlowDetails from 'ee/ai/catalog/components/ai_catalog_flow_details.vue';
import AiCatalogItemField from 'ee/ai/catalog/components/ai_catalog_item_field.vue';
import FormFlowDefinition from 'ee/ai/catalog/components/form_flow_definition.vue';
import FormSection from 'ee/ai/catalog/components/form_section.vue';
import TriggerField from 'ee/ai/catalog/components/trigger_field.vue';
import FlowVariablesField from 'ee/ai/catalog/components/flow_variables_field.vue';
import { VERSION_LATEST, VERSION_PINNED } from 'ee/ai/catalog/constants';
import {
  mockFlow,
  mockFlowConfigurationForGroup,
  mockFlowConfigurationForProject,
  mockServiceAccount,
  mockItemConfigurationForGroup,
} from '../mock_data';

describe('AiCatalogFlowDetails', () => {
  let wrapper;

  const mockFoundationalFlow = {
    ...mockFlow,
    foundational: true,
    verificationLevel: 'GITLAB_MAINTAINED',
    configurationForGroup: mockItemConfigurationForGroup,
  };

  const defaultProps = {
    item: mockFlow,
    versionKey: VERSION_LATEST,
  };

  const createComponent = ({ props = {}, provide } = {}) => {
    wrapper = shallowMountExtended(AiCatalogFlowDetails, {
      propsData: {
        ...defaultProps,
        ...props,
      },
      provide,
    });
  };

  const findAllSections = () => wrapper.findAllComponents(FormSection);
  const findSection = (index) => findAllSections().at(index);
  const findAllFieldsForSection = (index) =>
    findSection(index).findAllComponents(AiCatalogItemField);
  const findTriggerField = () => wrapper.findComponent(TriggerField);
  const findServiceAccountField = () => wrapper.findComponentByTestId('service-account-field');
  const findConfigurationField = () => wrapper.findComponentByTestId('configuration-field');
  const findConfigurationSection = () => wrapper.findComponentByTestId('configuration-section');

  describe('template', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders the Configuration section', () => {
      expect(findAllSections()).toHaveLength(1);
      expect(findSection(0).attributes('data-testid')).toBe('configuration-section');
    });
  });

  describe('renders "Configuration" details', () => {
    describe('default', () => {
      beforeEach(() => {
        createComponent();
      });

      it('renders latestVersion flow definition', () => {
        expect(findConfigurationField().props('title')).toBe('YAML configuration');
        expect(findConfigurationField().findComponent(FormFlowDefinition).props('value')).toBe(
          mockFlow.latestVersion.definition,
        );
      });

      it('does not render triggers field', () => {
        const configurationFields = findAllFieldsForSection(0);
        expect(configurationFields).toHaveLength(1);
      });
    });

    describe('when configurationForProject exists', () => {
      beforeEach(() => {
        createComponent({
          props: {
            item: {
              ...mockFlow,
              configurationForProject: {
                ...mockFlowConfigurationForProject,
              },
            },
            versionKey: VERSION_PINNED,
          },
        });
      });

      it('renders the trigger field', () => {
        expect(findTriggerField().exists()).toBe(true);
      });

      it('renders pinnedItemVersion flow definition', () => {
        expect(findConfigurationField().findComponent(FormFlowDefinition).props('value')).toBe(
          mockFlowConfigurationForProject.pinnedItemVersion.definition,
        );
      });
    });

    describe('when a project page may inherit the configuration', () => {
      const inheritProvide = {
        projectPath: 'group-1/project-1',
        glFeatures: { aiCatalogGroupInheritedConsumers: true },
      };

      it.each`
        case                     | item                                   | provide                                      | rendered
        ${'a project page'}      | ${mockFlow}                            | ${inheritProvide}                            | ${true}
        ${'the flag disabled'}   | ${mockFlow}                            | ${{ ...inheritProvide, glFeatures: {} }}     | ${false}
        ${'a foundational flow'} | ${{ ...mockFlow, foundational: true }} | ${inheritProvide}                            | ${false}
        ${'no project'}          | ${mockFlow}                            | ${{ glFeatures: inheritProvide.glFeatures }} | ${false}
      `('renders the trigger field for $case: $rendered', ({ item, provide, rendered }) => {
        createComponent({ props: { item }, provide });

        expect(findTriggerField().exists()).toBe(rendered);
      });
    });

    describe('when configurationForGroup.serviceAccount exists', () => {
      beforeEach(() => {
        createComponent({
          props: {
            item: {
              ...mockFlow,
              configurationForGroup: {
                serviceAccount: mockServiceAccount,
              },
            },
          },
        });
      });

      it('renders 2 sections', () => {
        expect(findAllSections()).toHaveLength(2);
        expect(findSection(0).attributes('data-testid')).toBe('configuration-section');
        expect(findSection(1).find('[data-testid="service-account-field"]').exists()).toBe(true);
      });

      it('renders service account field', () => {
        expect(findServiceAccountField().props()).toMatchObject({
          serviceAccount: mockServiceAccount,
          itemType: 'FLOW',
        });
      });

      it('forwards foundationalFlowReference to the service account field', () => {
        createComponent({
          props: {
            item: {
              ...mockFlow,
              foundationalFlowReference: 'code_review/v1',
              configurationForGroup: {
                serviceAccount: mockServiceAccount,
              },
            },
          },
        });

        expect(findServiceAccountField().props('foundationalFlowReference')).toBe('code_review/v1');
      });
    });
  });

  describe('when the item is foundational', () => {
    describe('and has configurationForGroup', () => {
      beforeEach(() => {
        createComponent({
          props: {
            item: mockFoundationalFlow,
          },
        });
      });

      it('does not render the YAML configuration field', () => {
        expect(findConfigurationField().exists()).toBe(false);
      });

      it('does not render the Configuration section on a project page', () => {
        expect(findConfigurationSection().exists()).toBe(false);
        expect(findTriggerField().exists()).toBe(false);
      });

      describe('on a group page', () => {
        beforeEach(() => {
          createComponent({
            props: { item: mockFoundationalFlow },
            provide: { isGroupNamespace: true },
          });
        });

        it('renders the Configuration section with triggers but no YAML configuration', () => {
          expect(findConfigurationSection().exists()).toBe(true);
          expect(findTriggerField().exists()).toBe(true);
          expect(findConfigurationField().exists()).toBe(false);
        });
      });
    });

    describe('and has no content in Configuration section', () => {
      beforeEach(() => {
        createComponent({
          props: {
            item: {
              ...mockFoundationalFlow,
              configurationForGroup: null,
              configurationForProject: null,
            },
          },
        });
      });

      it('does not render the Configuration section', () => {
        expect(findConfigurationSection().exists()).toBe(false);
      });

      it('does not render an empty "Flow configuration" heading', () => {
        expect(wrapper.find('h2').exists()).toBe(false);
      });
    });

    describe('and is the Code Review foundational flow', () => {
      beforeEach(() => {
        createComponent({
          props: {
            item: {
              ...mockFoundationalFlow,
              foundationalFlowReference: 'code_review/v1',
              configurationForProject: mockFlowConfigurationForProject,
            },
          },
        });
      });

      it('does not render the Configuration section even with a project configuration', () => {
        expect(findConfigurationSection().exists()).toBe(false);
      });
    });
  });

  describe('Variables section', () => {
    const configurationForProject = {
      ...mockFlowConfigurationForProject,
      userPermissions: {
        ...mockFlowConfigurationForProject.userPermissions,
        readAiCatalogItemConsumerVariable: true,
      },
      variables: [],
    };
    const unreadableConfiguration = {
      ...configurationForProject,
      userPermissions: {
        ...configurationForProject.userPermissions,
        readAiCatalogItemConsumerVariable: false,
      },
    };
    const itemWithVariables = { ...mockFlow, configurationForProject };
    const findVariablesField = () => wrapper.findComponent(FlowVariablesField);

    describe('when the flag is on, on a project page', () => {
      beforeEach(() => {
        createComponent({
          props: { item: itemWithVariables },
          provide: { glFeatures: { aiCatalogFlowVariables: true } },
        });
      });

      it('renders the variables', () => {
        expect(findVariablesField().props()).toEqual({
          configuration: configurationForProject,
          flowName: mockFlow.name,
        });
      });
    });

    describe.each`
      description                       | reference           | showsTrigger
      ${'a foundational flow'}          | ${'developer/v1'}   | ${true}
      ${'the Code Review foundational'} | ${'code_review/v1'} | ${false}
    `('for $description', ({ reference, showsTrigger }) => {
      beforeEach(() => {
        createComponent({
          props: {
            item: {
              ...mockFoundationalFlow,
              foundationalFlowReference: reference,
              configurationForProject,
            },
          },
          provide: { glFeatures: { aiCatalogFlowVariables: true } },
        });
      });

      it('renders the variables in the configuration section', () => {
        expect(findVariablesField().exists()).toBe(true);
        expect(findConfigurationSection().exists()).toBe(true);
      });

      it(`${showsTrigger ? 'renders' : 'does not render'} the trigger field`, () => {
        expect(findTriggerField().exists()).toBe(showsTrigger);
      });
    });

    describe.each`
      description                     | props                                                                                  | provide
      ${'the flag is off'}            | ${{ item: itemWithVariables }}                                                         | ${{ glFeatures: { aiCatalogFlowVariables: false } }}
      ${'it is a group page'}         | ${{ item: itemWithVariables }}                                                         | ${{ isGroupNamespace: true, glFeatures: { aiCatalogFlowVariables: true } }}
      ${'variables were not fetched'} | ${{ item: { ...mockFlow, configurationForProject: mockFlowConfigurationForProject } }} | ${{ glFeatures: { aiCatalogFlowVariables: true } }}
      ${'the user cannot read them'}  | ${{ item: { ...mockFlow, configurationForProject: unreadableConfiguration } }}         | ${{ glFeatures: { aiCatalogFlowVariables: true } }}
    `('when $description', ({ props, provide }) => {
      beforeEach(() => {
        createComponent({ props, provide });
      });

      it('does not render the variables', () => {
        expect(findVariablesField().exists()).toBe(false);
      });
    });

    describe('group page note', () => {
      const findGroupVariablesNote = () => wrapper.findComponentByTestId('group-variables-note');

      const groupProvide = { isGroupNamespace: true, glFeatures: { aiCatalogFlowVariables: true } };
      const inheritedFlow = {
        ...mockFlow,
        configurationForGroup: { ...mockFlowConfigurationForGroup, consumerKind: 'INHERITANCE' },
      };

      describe.each`
        description                            | item
        ${'a custom flow'}                     | ${mockFlow}
        ${'the Code Review foundational flow'} | ${{ ...mockFoundationalFlow, foundationalFlowReference: 'code_review/v1' }}
      `('when the flag is on, on a group page, for $description', ({ item }) => {
        beforeEach(() => {
          createComponent({ props: { item }, provide: groupProvide });
        });

        it('renders the note in the configuration section', () => {
          expect(
            findConfigurationSection().findComponentByTestId('group-variables-note').props(),
          ).toEqual({
            title: 'Variables',
            value: 'Variables are set per project. Open this flow in each project to add them.',
          });
        });
      });

      describe.each`
        description                                           | item                                                        | provide
        ${'the flag is off'}                                  | ${itemWithVariables}                                        | ${{ ...groupProvide, glFeatures: { aiCatalogFlowVariables: false } }}
        ${'on a project page'}                                | ${itemWithVariables}                                        | ${{ glFeatures: { aiCatalogFlowVariables: true } }}
        ${'a foundational flow is not enabled for the group'} | ${{ ...mockFoundationalFlow, configurationForGroup: null }} | ${groupProvide}
        ${'the group enables the flow with inheritance'}      | ${inheritedFlow}                                            | ${groupProvide}
      `('when $description', ({ item, provide }) => {
        beforeEach(() => {
          createComponent({ props: { item }, provide });
        });

        it('does not render the note', () => {
          expect(findGroupVariablesNote().exists()).toBe(false);
        });
      });
    });
  });
});

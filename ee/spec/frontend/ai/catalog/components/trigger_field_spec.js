import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlAlert, GlDisclosureDropdown, GlToggle } from '@gitlab/ui';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import { createAlert } from '~/alert';
import ConfirmActionModal from '~/vue_shared/components/confirm_action_modal.vue';
import AiCatalogItemField from 'ee/ai/catalog/components/ai_catalog_item_field.vue';
import AutomationModal from 'ee/ai/duo_agents_platform/pages/flow_triggers/components/automation_modal.vue';
import TriggerField from 'ee/ai/catalog/components/trigger_field.vue';
import FlowTriggerEventTokens from 'ee/ai/duo_agents_platform/components/common/flow_trigger_event_tokens.vue';
import aiCatalogFlowQuery from 'ee/ai/catalog/graphql/queries/ai_catalog_flow.query.graphql';
import aiCatalogProjectConsumerQuery from 'ee/ai/catalog/graphql/queries/ai_catalog_project_consumer.query.graphql';
import updateAiFlowTrigger from 'ee/ai/duo_agents_platform/graphql/mutations/update_ai_flow_trigger.mutation.graphql';
import deleteAiFlowTrigger from 'ee/ai/duo_agents_platform/graphql/mutations/delete_ai_flow_trigger.mutation.graphql';
import {
  mockAiCatalogFlowResponse,
  mockFlow,
  mockFlowConfigurationForProject,
  mockFlowTrigger,
  mockFlowTriggerSecond,
  mockItemConfigurationForGroup,
} from '../mock_data';

jest.mock('~/alert');

Vue.use(VueApollo);

const mockUpdateSuccess = {
  data: {
    aiFlowTriggerUpdate: {
      aiFlowTrigger: {
        id: mockFlowTrigger.id,
        active: false,
        eventTypes: [0],
        filter: {},
        goals: {},
        statusOnFinish: null,
        readyMergeRequestsOnFinish: false,
        __typename: 'AiFlowTrigger',
      },
      errors: [],
      errorReason: null,
    },
  },
};

const mockUpdateWithErrors = {
  data: {
    aiFlowTriggerUpdate: {
      aiFlowTrigger: null,
      errors: ['Trigger could not be updated'],
      errorReason: null,
    },
  },
};

const mockDeleteSuccess = {
  data: {
    aiFlowTriggerDelete: {
      errors: [],
    },
  },
};

const mockDeleteWithErrors = {
  data: {
    aiFlowTriggerDelete: {
      errors: ['Trigger could not be deleted'],
    },
  },
};

const inheritedConsumerResponse = (consumer) => ({
  data: {
    project: {
      id: 'gid://gitlab/Project/1',
      aiCatalogItemConsumerForItem: consumer,
      __typename: 'Project',
    },
  },
});

const mockInheritedConsumer = ({ canManageGroup = true, flowTriggers = [] } = {}) => ({
  id: 'gid://gitlab/Ai::Catalog::ItemConsumer/20',
  consumerKind: 'INHERITANCE',
  webPath: '/groups/group-1/-/automate/flows/1',
  group: {
    id: 'gid://gitlab/Group/1',
    fullName: 'Group 1',
    webPath: '/groups/group-1',
    __typename: 'Group',
  },
  flowTriggers,
  userPermissions: {
    adminAiCatalogItemConsumer: canManageGroup,
    __typename: 'AiCatalogItemConsumerPermissions',
  },
  __typename: 'AiCatalogItemConsumer',
});

const mockInheritedTrigger = {
  id: 'gid://gitlab/Ai::FlowTrigger/90',
  active: true,
  eventTypes: [0],
  filter: {},
  __typename: 'AiFlowTrigger',
};

describe('TriggerFieldSpec', () => {
  let wrapper;
  let updateHandler;
  let deleteHandler;
  let flowQueryHandler;
  let inheritedConsumerHandler;
  const toastShow = jest.fn();

  const createComponent = ({ props = {}, provide = {}, handlers = {} } = {}) => {
    updateHandler = handlers.update || jest.fn().mockResolvedValue(mockUpdateSuccess);
    deleteHandler = handlers.delete || jest.fn().mockResolvedValue(mockDeleteSuccess);
    flowQueryHandler = jest.fn().mockResolvedValue(mockAiCatalogFlowResponse);
    inheritedConsumerHandler =
      handlers.inheritedConsumer || jest.fn().mockResolvedValue(inheritedConsumerResponse(null));

    const mockApollo = createMockApollo([
      [updateAiFlowTrigger, updateHandler],
      [deleteAiFlowTrigger, deleteHandler],
      [aiCatalogFlowQuery, flowQueryHandler],
      [aiCatalogProjectConsumerQuery, inheritedConsumerHandler],
    ]);
    // The delete mutation awaits a refetch of the flow query. refetchQueries only
    // refetches active queries, so subscribe to make it observable (mirrors VueApollo).
    mockApollo.defaultClient
      .watchQuery({
        query: aiCatalogFlowQuery,
        variables: {
          id: mockFlow.id,
          projectId: 'gid://gitlab/Project/1',
          groupId: 'gid://gitlab/Group/1',
        },
      })
      .subscribe();

    wrapper = shallowMountExtended(TriggerField, {
      apolloProvider: mockApollo,
      propsData: {
        item: mockFlow,
        ...props,
      },
      provide,
      directives: { GlTooltip: createMockDirective('gl-tooltip') },
      mocks: {
        $toast: { show: toastShow },
      },
    });
  };

  const withTriggers = () => ({
    props: {
      item: { ...mockFlow, configurationForProject: mockFlowConfigurationForProject },
    },
    provide: {
      glAbilities: {
        createAiFlowTrigger: true,
        updateAiFlowTrigger: true,
        deleteAiFlowTrigger: true,
      },
    },
  });

  afterEach(() => {
    jest.clearAllMocks();
  });

  const findEventTokens = () => wrapper.findComponent(FlowTriggerEventTokens);
  const findAllEventTokens = () => wrapper.findAllComponents(FlowTriggerEventTokens);
  const findAllToggles = () => wrapper.findAllComponents(GlToggle);
  const findAllDropdowns = () => wrapper.findAllComponents(GlDisclosureDropdown);
  const findModal = () => wrapper.findComponent(ConfirmActionModal);

  describe('field title', () => {
    it('renders the "Automations" title', () => {
      createComponent(withTriggers());

      expect(wrapper.findComponent(AiCatalogItemField).props('title')).toBe('Automations');
    });
  });

  describe('when flowTriggers is empty', () => {
    const manageAbilities = {
      createAiFlowTrigger: true,
      updateAiFlowTrigger: true,
      deleteAiFlowTrigger: true,
    };
    const projectItem = {
      ...mockFlow,
      configurationForProject: { ...mockFlowConfigurationForProject, flowTriggers: [] },
    };
    const groupItem = {
      ...mockFlow,
      configurationForProject: null,
      configurationForGroup: { ...mockItemConfigurationForGroup, flowTriggers: [] },
    };

    const findWarning = () => wrapper.findComponent(GlAlert);
    const findEmptyState = () => wrapper.findByTestId('no-automations-empty-state');
    const findAddButton = () => wrapper.findComponentByTestId('add-automation-button');

    describe.each`
      namespace    | item           | isGroupNamespace | warning
      ${'project'} | ${projectItem} | ${false}         | ${"This flow is enabled but has no automation, so it won't run in this project."}
      ${'group'}   | ${groupItem}   | ${true}          | ${"This flow is enabled but has no automation, so it won't run in any project in Group 1."}
    `('on a $namespace page', ({ item, isGroupNamespace, warning }) => {
      describe('when user can manage triggers', () => {
        beforeEach(() => {
          createComponent({
            props: { item },
            provide: { isGroupNamespace, glAbilities: manageAbilities },
          });
        });

        it('renders the warning alert', () => {
          expect(findWarning().props('variant')).toBe('warning');
          expect(findWarning().text()).toBe(warning);
        });

        it('renders the empty state with an "Add automation" button', () => {
          expect(findEmptyState().text()).toContain('No automations.');
          expect(findAddButton().text()).toBe('Add automation');
        });

        it('does not render the trigger event tokens', () => {
          expect(findEventTokens().exists()).toBe(false);
        });
      });

      describe('when user cannot manage triggers', () => {
        beforeEach(() => {
          createComponent({
            props: { item },
            provide: {
              isGroupNamespace,
              glAbilities: {
                createAiFlowTrigger: false,
                updateAiFlowTrigger: false,
                deleteAiFlowTrigger: false,
              },
            },
          });
        });

        it('renders the warning and "No automations." without actions', () => {
          expect(findWarning().text()).toBe(warning);
          expect(findEmptyState().text()).toBe('No automations.');
          expect(findAddButton().exists()).toBe(false);
          expect(findAllDropdowns()).toHaveLength(0);
        });
      });
    });

    it('does not HTML-escape the group name in the warning', () => {
      createComponent({
        props: {
          item: {
            ...groupItem,
            configurationForGroup: {
              ...groupItem.configurationForGroup,
              group: { ...groupItem.configurationForGroup.group, fullName: 'Group & Co' },
            },
          },
        },
        provide: { isGroupNamespace: true, glAbilities: manageAbilities },
      });

      expect(findWarning().text()).toBe(
        "This flow is enabled but has no automation, so it won't run in any project in Group & Co.",
      );
    });

    describe('when the item is not enabled', () => {
      beforeEach(() => {
        createComponent({
          props: { item: { ...mockFlow, configurationForProject: null } },
          provide: { glAbilities: manageAbilities },
        });
      });

      it('does not render the warning', () => {
        expect(findWarning().exists()).toBe(false);
        expect(findEmptyState().exists()).toBe(true);
      });
    });
  });

  describe('when flowTriggers exist and user can manage triggers', () => {
    beforeEach(() => {
      createComponent(withTriggers());
    });

    it('renders a token group per stored trigger', () => {
      const eventTokens = findAllEventTokens();

      expect(eventTokens).toHaveLength(2);
      expect(eventTokens.at(0).props('flowTrigger')).toEqual(mockFlowTrigger);
      expect(eventTokens.at(1).props('flowTrigger')).toEqual(mockFlowTriggerSecond);
    });

    it('renders a toggle per trigger reflecting its active state', () => {
      const toggles = findAllToggles();

      expect(toggles).toHaveLength(2);
      expect(toggles.at(0).props('value')).toBe(true);
      expect(toggles.at(1).props('value')).toBe(false);
    });

    it('renders an actions dropdown per trigger with Edit and Delete items', () => {
      const dropdowns = findAllDropdowns();

      expect(dropdowns).toHaveLength(2);

      const firstItems = dropdowns.at(0).props('items');
      expect(firstItems).toHaveLength(2);
      expect(firstItems[0].text).toBe('Edit');
      expect(firstItems[1].text).toBe('Delete');
    });
  });

  describe('when user cannot manage triggers', () => {
    beforeEach(() => {
      createComponent({
        props: {
          item: { ...mockFlow, configurationForProject: mockFlowConfigurationForProject },
        },
        provide: {
          glAbilities: {
            createAiFlowTrigger: false,
            updateAiFlowTrigger: false,
            deleteAiFlowTrigger: false,
          },
        },
      });
    });

    it('renders the trigger event tokens', () => {
      expect(findEventTokens().exists()).toBe(true);
    });

    it('does not render toggles or actions dropdowns', () => {
      expect(findAllToggles()).toHaveLength(0);
      expect(findAllDropdowns()).toHaveLength(0);
    });
  });

  describe.each`
    ability                  | toggleDisabled | expectedItems
    ${'updateAiFlowTrigger'} | ${false}       | ${['Edit']}
    ${'deleteAiFlowTrigger'} | ${true}        | ${['Delete']}
  `('when user only has $ability', ({ ability, toggleDisabled, expectedItems }) => {
    beforeEach(() => {
      createComponent({
        props: {
          item: { ...mockFlow, configurationForProject: mockFlowConfigurationForProject },
        },
        provide: { glAbilities: { [ability]: true } },
      });
    });

    it(`sets the toggle disabled to ${toggleDisabled}`, () => {
      expect(findAllToggles().at(0).props('disabled')).toBe(toggleDisabled);
    });

    it(`shows only the ${expectedItems} action`, () => {
      expect(
        findAllDropdowns()
          .at(0)
          .props('items')
          .map(({ text }) => text),
      ).toEqual(expectedItems);
    });
  });

  describe('editing a trigger', () => {
    const findAutomationModal = () => wrapper.findComponent(AutomationModal);
    const selectEdit = async () => {
      findAllDropdowns().at(0).props('items')[0].action();
      await nextTick();
    };

    beforeEach(() => {
      createComponent(withTriggers());
    });

    it('opens the automation modal', async () => {
      expect(findAutomationModal().exists()).toBe(false);

      await selectEdit();

      expect(findAutomationModal().props('automation')).toEqual(mockFlowTrigger);
    });

    describe('when the automation modal is hidden', () => {
      beforeEach(async () => {
        await selectEdit();
        await findAutomationModal().vm.$emit('hidden');
      });

      it('closes the modal', () => {
        expect(findAutomationModal().exists()).toBe(false);
      });
    });

    describe('when the automation is saved', () => {
      beforeEach(async () => {
        await waitForPromises();
        flowQueryHandler.mockClear();
        await selectEdit();
        findAutomationModal().vm.$emit('saved');
        await waitForPromises();
      });

      it('refetches the flow', () => {
        expect(flowQueryHandler).toHaveBeenCalledTimes(1);
      });
    });
  });

  describe('editing a trigger with different instructions per event', () => {
    const mixedTrigger = {
      ...mockFlowTrigger,
      eventTypes: [0, 1],
      goals: { mention: 'Answer the question.', assign: 'Fix the bug.' },
    };
    const abilities = {
      createAiFlowTrigger: true,
      updateAiFlowTrigger: true,
      deleteAiFlowTrigger: true,
    };

    it.each`
      namespace    | configuration                                                   | isGroupNamespace
      ${'project'} | ${{ configurationForProject: mockFlowConfigurationForProject }} | ${false}
      ${'group'}   | ${{ configurationForGroup: mockItemConfigurationForGroup }}     | ${true}
    `('opens the modal on a $namespace flow', async ({ configuration, isGroupNamespace }) => {
      const [key, value] = Object.entries(configuration)[0];
      createComponent({
        props: {
          item: { ...mockFlow, [key]: { ...value, flowTriggers: [mixedTrigger] } },
        },
        provide: {
          isGroupNamespace,
          glAbilities: abilities,
        },
      });

      findAllDropdowns().at(0).props('items')[0].action();
      await nextTick();

      expect(wrapper.findComponent(AutomationModal).props('automation')).toEqual(mixedTrigger);
    });
  });

  describe('trigger source by namespace', () => {
    const configurationForGroup = {
      ...mockItemConfigurationForGroup,
      flowTriggers: [mockFlowTriggerSecond],
    };

    it('does not list group triggers on a project page with only a group configuration', () => {
      createComponent({
        props: { item: { ...mockFlow, configurationForProject: null, configurationForGroup } },
        provide: {
          glAbilities: {
            createAiFlowTrigger: true,
            updateAiFlowTrigger: true,
            deleteAiFlowTrigger: true,
          },
        },
      });

      expect(findAllEventTokens()).toHaveLength(0);
      expect(findAllToggles()).toHaveLength(0);
      expect(findAllDropdowns()).toHaveLength(0);
    });

    it('lists only the group triggers on a group page', () => {
      createComponent({
        props: {
          item: {
            ...mockFlow,
            configurationForProject: mockFlowConfigurationForProject,
            configurationForGroup,
          },
        },
        provide: {
          isGroupNamespace: true,
          glAbilities: {
            createAiFlowTrigger: true,
            updateAiFlowTrigger: true,
            deleteAiFlowTrigger: true,
          },
        },
      });

      expect(findAllEventTokens()).toHaveLength(1);
      expect(findEventTokens().props('flowTrigger')).toEqual(mockFlowTriggerSecond);
    });
  });

  describe('editing a group trigger', () => {
    const findAutomationModal = () => wrapper.findComponent(AutomationModal);
    const configurationForGroup = {
      ...mockItemConfigurationForGroup,
      flowTriggers: [mockFlowTrigger],
    };

    beforeEach(async () => {
      createComponent({
        props: { item: { ...mockFlow, configurationForGroup } },
        provide: {
          isGroupNamespace: true,
          glAbilities: {
            createAiFlowTrigger: true,
            updateAiFlowTrigger: true,
            deleteAiFlowTrigger: true,
          },
        },
      });
      findAllDropdowns().at(0).props('items')[0].action();
      await nextTick();
    });

    it('passes the group flow to the modal as its target', () => {
      expect(findAutomationModal().props()).toMatchObject({
        automation: mockFlowTrigger,
        catalogItem: {
          id: configurationForGroup.id,
          item: {
            id: mockFlow.id,
            name: mockFlow.name,
            itemType: mockFlow.itemType,
            acceptsTriggerGoal: mockFlow.acceptsTriggerGoal,
            foundationalFlowReference: mockFlow.foundationalFlowReference,
          },
          parentItemConsumer: null,
        },
      });
    });
  });

  describe('adding a trigger', () => {
    const findAutomationModal = () => wrapper.findComponent(AutomationModal);
    const createEmptyComponent = ({ item, provide = {} }) =>
      createComponent({
        props: { item },
        provide: {
          glAbilities: {
            createAiFlowTrigger: true,
            updateAiFlowTrigger: true,
            deleteAiFlowTrigger: true,
          },
          ...provide,
        },
      });
    const addTrigger = async (options) => {
      createEmptyComponent(options);
      wrapper.findComponentByTestId('add-automation-button').vm.$emit('click');
      await nextTick();
    };

    it('opens the modal for the project flow', async () => {
      const configurationForProject = { ...mockFlowConfigurationForProject, flowTriggers: [] };
      await addTrigger({ item: { ...mockFlow, configurationForProject } });

      expect(findAutomationModal().props()).toMatchObject({
        automation: null,
        catalogItem: { id: configurationForProject.id },
      });
    });

    it('opens the modal for the group flow', async () => {
      const configurationForGroup = { ...mockItemConfigurationForGroup, flowTriggers: [] };
      await addTrigger({
        item: { ...mockFlow, configurationForProject: null, configurationForGroup },
        provide: { isGroupNamespace: true },
      });

      expect(findAutomationModal().props()).toMatchObject({
        automation: null,
        catalogItem: { id: configurationForGroup.id },
      });
    });

    describe('when the automation modal is hidden', () => {
      beforeEach(async () => {
        const configurationForProject = { ...mockFlowConfigurationForProject, flowTriggers: [] };
        await addTrigger({ item: { ...mockFlow, configurationForProject } });
        findAutomationModal().vm.$emit('hidden');
        await nextTick();
      });

      it('closes the modal', () => {
        expect(findAutomationModal().exists()).toBe(false);
      });
    });
  });

  describe('editing a project trigger', () => {
    it('passes the project flow to the modal as its target', async () => {
      createComponent(withTriggers());
      findAllDropdowns().at(0).props('items')[0].action();
      await nextTick();

      expect(wrapper.findComponent(AutomationModal).props('catalogItem')).toMatchObject({
        id: mockFlowConfigurationForProject.id,
        item: { id: mockFlow.id },
      });
    });
  });

  describe('when item is foundational', () => {
    beforeEach(() => {
      createComponent({
        props: {
          item: {
            ...mockFlow,
            foundational: true,
            configurationForProject: mockFlowConfigurationForProject,
          },
        },
        provide: {
          glAbilities: {
            createAiFlowTrigger: true,
            updateAiFlowTrigger: true,
            deleteAiFlowTrigger: true,
          },
        },
      });
    });

    it('does not render toggles or actions dropdowns', () => {
      expect(findAllToggles()).toHaveLength(0);
      expect(findAllDropdowns()).toHaveLength(0);
    });
  });

  describe('toggling a trigger', () => {
    describe('when the mutation succeeds', () => {
      beforeEach(async () => {
        createComponent(withTriggers());
        findAllToggles().at(0).vm.$emit('change', false);
        await waitForPromises();
      });

      it('calls the update mutation with the trigger id and new state', () => {
        expect(updateHandler).toHaveBeenCalledWith({
          input: { id: mockFlowTrigger.id, active: false },
        });
      });

      it('shows the off confirmation toast', () => {
        expect(toastShow).toHaveBeenCalledWith('Automation turned off');
      });
    });

    describe('when turning a trigger on', () => {
      beforeEach(async () => {
        createComponent(withTriggers());
        findAllToggles().at(1).vm.$emit('change', true);
        await waitForPromises();
      });

      it('shows the on confirmation toast', () => {
        expect(toastShow).toHaveBeenCalledWith('Automation turned on');
      });
    });

    describe('when the mutation returns errors', () => {
      beforeEach(async () => {
        createComponent({
          ...withTriggers(),
          handlers: { update: jest.fn().mockResolvedValue(mockUpdateWithErrors) },
        });
        findAllToggles().at(0).vm.$emit('change', false);
        await waitForPromises();
      });

      it('surfaces the error and does not show a toast', () => {
        expect(createAlert).toHaveBeenCalledWith({ message: 'Trigger could not be updated' });
        expect(toastShow).not.toHaveBeenCalled();
      });
    });

    describe('when the mutation rejects', () => {
      beforeEach(async () => {
        createComponent({
          ...withTriggers(),
          handlers: { update: jest.fn().mockRejectedValue(new Error('boom')) },
        });
        findAllToggles().at(0).vm.$emit('change', false);
        await waitForPromises();
      });

      it('surfaces a generic error', () => {
        expect(createAlert).toHaveBeenCalledWith(expect.objectContaining({ captureError: true }));
      });
    });
  });

  describe('deleting a trigger', () => {
    const openDeleteModal = async () => {
      const items = findAllDropdowns().at(0).props('items');
      items[1].action();
      await nextTick();
    };

    it('does not render the confirm modal until Delete is selected', () => {
      createComponent(withTriggers());

      expect(findModal().exists()).toBe(false);
    });

    describe('when Delete is selected', () => {
      beforeEach(async () => {
        createComponent(withTriggers());
        await openDeleteModal();
      });

      it('opens the confirm modal', () => {
        expect(findModal().exists()).toBe(true);
      });

      describe('and confirmed', () => {
        beforeEach(async () => {
          await findModal().props('actionFn')();
          await waitForPromises();
        });

        it('calls the delete mutation with the trigger id', () => {
          expect(deleteHandler).toHaveBeenCalledWith({ id: mockFlowTrigger.id });
        });

        it('shows a confirmation toast', () => {
          expect(toastShow).toHaveBeenCalledWith('Automation deleted successfully.');
        });

        it('closes the confirm modal', () => {
          expect(findModal().exists()).toBe(false);
        });
      });
    });

    describe('when the delete mutation returns errors', () => {
      beforeEach(async () => {
        createComponent({
          ...withTriggers(),
          handlers: { delete: jest.fn().mockResolvedValue(mockDeleteWithErrors) },
        });
        await openDeleteModal();
        await findModal().props('actionFn')();
        await waitForPromises();
      });

      it('surfaces the error and does not show a toast', () => {
        expect(createAlert).toHaveBeenCalledWith({ message: 'Trigger could not be deleted' });
        expect(toastShow).not.toHaveBeenCalled();
      });
    });

    describe('when the delete mutation rejects', () => {
      beforeEach(async () => {
        createComponent({
          ...withTriggers(),
          handlers: { delete: jest.fn().mockRejectedValue(new Error('boom')) },
        });
        await openDeleteModal();

        try {
          await findModal().props('actionFn')();
        } catch {
          // ConfirmActionModal rethrows; swallow so the assertion can run.
        }
        await waitForPromises();
      });

      it('surfaces a generic error', () => {
        expect(createAlert).toHaveBeenCalledWith(expect.objectContaining({ captureError: true }));
      });
    });
  });

  describe('when the project inherits the configuration from its top-level group', () => {
    const inheritedProvide = (glAbilities = {}) => ({
      projectPath: 'group-1/project-1',
      glFeatures: { aiCatalogGroupInheritedConsumers: true },
      glAbilities: {
        createAiFlowTrigger: true,
        updateAiFlowTrigger: true,
        deleteAiFlowTrigger: true,
        ...glAbilities,
      },
    });

    const createInheritedComponent = async (consumer) => {
      createComponent({
        props: { item: { ...mockFlow, configurationForProject: null } },
        provide: inheritedProvide(),
        handlers: {
          inheritedConsumer: jest.fn().mockResolvedValue(inheritedConsumerResponse(consumer)),
        },
      });
      await waitForPromises();
    };

    const findToggleWrapper = () => wrapper.findByTestId('flow-trigger-toggle-wrapper');

    it('fetches the configuration for the item in the project', async () => {
      await createInheritedComponent(mockInheritedConsumer());

      expect(inheritedConsumerHandler).toHaveBeenCalledWith({
        itemId: mockFlow.id,
        fullPath: 'group-1/project-1',
      });
    });

    it('lists the inherited triggers with a disabled toggle', async () => {
      await createInheritedComponent(
        mockInheritedConsumer({ flowTriggers: [mockInheritedTrigger] }),
      );

      expect(findAllEventTokens()).toHaveLength(1);
      expect(findAllToggles()).toHaveLength(1);
      expect(findAllToggles().at(0).props('disabled')).toBe(true);
    });

    describe('when the user can manage the group', () => {
      beforeEach(async () => {
        await createInheritedComponent(
          mockInheritedConsumer({ flowTriggers: [mockInheritedTrigger] }),
        );
      });

      it('shows only an action that edits the trigger in the group', () => {
        expect(findAllDropdowns().at(0).props('items')).toEqual([
          { text: 'Edit in Group 1', href: '/groups/group-1/-/automate/flows/1' },
        ]);
      });

      it('explains the disabled toggle in a focusable tooltip', () => {
        expect(getBinding(findToggleWrapper().element, 'gl-tooltip').value).toBe(
          'Managed by Group 1.',
        );
        expect(findToggleWrapper().attributes('tabindex')).toBe('0');
      });
    });

    describe('when the user cannot manage the group', () => {
      beforeEach(async () => {
        await createInheritedComponent(
          mockInheritedConsumer({ canManageGroup: false, flowTriggers: [mockInheritedTrigger] }),
        );
      });

      it('does not render the actions', () => {
        expect(findAllDropdowns()).toHaveLength(0);
      });

      it('explains the disabled toggle in a focusable tooltip', () => {
        expect(getBinding(findToggleWrapper().element, 'gl-tooltip').value).toBe(
          'Contact a maintainer of Group 1 to edit.',
        );
        expect(findToggleWrapper().attributes('tabindex')).toBe('0');
      });
    });

    describe('when the group has no automations', () => {
      beforeEach(async () => {
        await createInheritedComponent(mockInheritedConsumer());
      });

      it('does not offer to add an automation', () => {
        expect(wrapper.findByTestId('no-automations-empty-state').exists()).toBe(true);
        expect(wrapper.findComponentByTestId('add-automation-button').exists()).toBe(false);
      });
    });

    describe('when the project has no inherited configuration', () => {
      beforeEach(async () => {
        await createInheritedComponent({ ...mockInheritedConsumer(), consumerKind: 'DIRECT' });
      });

      it('renders nothing', () => {
        expect(wrapper.findComponent(AiCatalogItemField).exists()).toBe(false);
      });
    });

    describe('when the flag is disabled', () => {
      beforeEach(async () => {
        createComponent({
          props: { item: { ...mockFlow, configurationForProject: null } },
          provide: { ...inheritedProvide(), glFeatures: {} },
        });
        await waitForPromises();
      });

      it('does not fetch an inherited configuration', () => {
        expect(inheritedConsumerHandler).not.toHaveBeenCalled();
        expect(wrapper.findComponent(AiCatalogItemField).exists()).toBe(true);
      });
    });

    describe('when the project has its own configuration', () => {
      beforeEach(async () => {
        createComponent({
          props: {
            item: { ...mockFlow, configurationForProject: mockFlowConfigurationForProject },
          },
          provide: inheritedProvide(),
        });
        await waitForPromises();
      });

      it('does not fetch an inherited configuration', () => {
        expect(inheritedConsumerHandler).not.toHaveBeenCalled();
      });
    });
  });
});

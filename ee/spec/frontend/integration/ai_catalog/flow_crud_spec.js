import { GlModal } from '@gitlab/ui';
import { stubComponent } from 'helpers/stub_component';
import { TYPENAME_PROJECT } from '~/graphql_shared/constants';
import { convertToGraphQLId, getIdFromGraphQLId } from '~/graphql_shared/utils';
import SpaRoot from '~/vue_shared/spa/components/spa_root.vue';
import AiCatalogApp from 'ee/ai/catalog/ai_catalog_app.vue';
import { VISIBILITY_LEVEL_PRIVATE } from 'ee/ai/catalog/constants';
import aiCatalogFlowQuery from 'ee/ai/catalog/graphql/queries/ai_catalog_flow.query.graphql';
import {
  AI_CATALOG_FLOWS_DUPLICATE_ROUTE,
  AI_CATALOG_FLOWS_EDIT_ROUTE,
  AI_CATALOG_FLOWS_ROUTE,
  AI_CATALOG_FLOWS_SHOW_ROUTE,
} from 'ee/ai/catalog/router/constants';
import { capturedRequests, lastRequestVariables } from 'ee_jest/integration/core/operation_helpers';
import {
  setAbilities,
  setQueryVariant,
  setUserSession,
} from 'ee_jest/integration/helpers/setup_utils';
import {
  createPaneledPage,
  findToastMessages,
  getText,
  screen,
  waitAndClick,
  waitAndSetValue,
  waitForAssertion,
  waitForElement,
  whenEnabled,
  within,
} from 'ee_jest/integration/helpers/test_helpers';
import {
  aiCatalogFlowVariants,
  availableProjectsResponse,
  createConsumerResponse,
  createFlowResponse,
  flowNotEnabledResponse,
  flowResponse,
  resetAiCatalogCache,
  updateFlowResponse,
} from './handlers';
import {
  createApolloProvider,
  EXPLORE_PROVIDE,
  mountAiCatalogComponent,
  PROJECT_PROVIDE,
  SourceEditorStub,
} from './test_setup';

const flow = flowResponse.data.aiCatalogItem;
const notEnabledFlow = flowNotEnabledResponse.data.aiCatalogItem;
const createdFlow = createFlowResponse.data.aiCatalogFlowCreate.item;
const updatedFlow = updateFlowResponse.data.aiCatalogFlowUpdate.item;
const [availableProject] = availableProjectsResponse.data.projects.nodes;
const consumerProject =
  createConsumerResponse.data.aiCatalogItemConsumerCreate.itemConsumer.project;
const projectProvide = {
  ...PROJECT_PROVIDE,
  projectId: String(getIdFromGraphQLId(flow.project.id)),
  duoSettings: { duoCustomFlowsEnabled: true },
};
const projectId = convertToGraphQLId(TYPENAME_PROJECT, projectProvide.projectId);
const { pinnedItemVersion } = flow.configurationForProject;
const flowPath = `/flows/${getIdFromGraphQLId(flow.id)}`;
const editPath = `${flowPath}/edit`;
const duplicatePath = `${flowPath}/duplicate`;
const flowInput = {
  name: flow.name,
  description: flow.description,
  definition: flow.latestVersion.definition.trim(),
};

const GlModalStub = stubComponent(GlModal, {
  template: `<div :id="modalId"><slot></slot><button @click="$emit('primary', $event)">Confirm</button></div>`,
});

const findNameInput = () => screen.queryByLabelText('Display name');
const findDescription = () => screen.queryByLabelText('Description');
const findDefinition = () =>
  screen.queryByTestId('flow-form-definition')?.querySelector('textarea');
const submit = (form) =>
  form.dispatchEvent(new Event('submit', { bubbles: true, cancelable: true }));
const submitFlow = () => submit(findNameInput().closest('form'));
const findModal = (id) => document.getElementById(id);
const submitModal = async (id) => {
  const form = await waitForElement(() => findModal(id)?.querySelector('form') ?? null);
  submit(form);
};
const expectToast = (message) =>
  waitForAssertion(() => expect(findToastMessages()).toContain(message));

const openAction = async (action, label) => {
  await waitAndClick(
    () => screen.queryByTestId('more-actions-dropdown')?.querySelector('button') ?? null,
  );
  await waitAndClick(() => {
    const item = screen.queryByTestId(action);
    return item ? within(item).queryByRole('button', { name: label }) : null;
  });
};

const confirm = (id) => waitAndClick(() => findModal(id)?.querySelector('button') ?? null);
const enable = () => waitAndClick(whenEnabled(() => screen.queryByTestId('enable-button')));

const expectMutation = (operation, variables) => {
  expect(capturedRequests[operation]).toHaveLength(1);
  expect(lastRequestVariables(operation)).toEqual(variables);
};

describe('Flow CRUD', () => {
  let apolloProvider;
  let router;

  const mountFlow = (routePath, { explore = false, stubConfirmModal = false } = {}) => {
    const attachTo = createPaneledPage('flow-crud-page').appendChild(document.createElement('div'));
    apolloProvider = createApolloProvider();
    ({ router } = mountAiCatalogComponent({
      component: explore ? AiCatalogApp : SpaRoot,
      routePath,
      projectRouter: !explore,
      apolloProvider,
      attachTo,
      provide: explore ? EXPLORE_PROVIDE : projectProvide,
      stubs: {
        SourceEditor: SourceEditorStub,
        ...(stubConfirmModal && { GlModal: GlModalStub }),
      },
    }));
  };

  const watchFlowQuery = () => {
    // Keep an observer on the same variables while the mutation awaits its refetch.
    apolloProvider.defaultClient
      .watchQuery({ query: aiCatalogFlowQuery, variables: lastRequestVariables('aiCatalogFlow') })
      .subscribe();
  };

  const expectRoute = (name, id) =>
    waitForAssertion(() => {
      const { currentRoute } = router;
      const route = currentRoute.value ?? currentRoute;
      expect(route.name).toBe(name);
      if (id) expect(route.params.id).toBe(String(getIdFromGraphQLId(id)));
    });

  beforeEach(() => {
    resetAiCatalogCache();
    setUserSession(true);
  });

  afterEach(() => apolloProvider?.defaultClient?.stop());

  describe('New flow', () => {
    setupBeforeEach(async () => {
      setAbilities({ adminAiCatalogItem: true });
      mountFlow('/flows/new');
      await waitForElement(findNameInput);
    });

    it('creates a private flow and redirects to its show page', async () => {
      await waitAndSetValue(findNameInput, flowInput.name);
      await waitAndSetValue(findDescription, flowInput.description);
      await waitAndSetValue(() => findDefinition() ?? null, flowInput.definition);
      submitFlow();

      await expectRoute(AI_CATALOG_FLOWS_SHOW_ROUTE, createdFlow.id);
      expectMutation('createAiCatalogFlow', {
        input: { ...flowInput, projectId, visibility: VISIBILITY_LEVEL_PRIVATE },
      });
      await expectToast('Flow created.');
    });
  });

  describe('Edit flow', () => {
    describe('with permission', () => {
      setupBeforeEach(async () => {
        mountFlow(editPath);
        await waitForElement(findNameInput);
      });

      it('stays on the edit page', async () => {
        await expectRoute(AI_CATALOG_FLOWS_EDIT_ROUTE, flow.id);
      });

      it('pre-populates the form with the latest flow values', () => {
        expect(findNameInput().value).toBe(flow.name);
        expect(findDescription().value).toBe(flow.description);
        expect(findDefinition().value).toBe(flow.latestVersion.definition);
      });

      it('saves changes and redirects to the show page', async () => {
        watchFlowQuery();
        await waitAndSetValue(findNameInput, updatedFlow.name);
        submitFlow();

        await expectRoute(AI_CATALOG_FLOWS_SHOW_ROUTE, flow.id);
        expectMutation('updateAiCatalogFlow', {
          input: { ...flowInput, id: flow.id, name: updatedFlow.name, visibility: flow.visibility },
        });
        await expectToast('Flow updated.');
      });

      it('redirects without a toast after saving an unchanged form', async () => {
        watchFlowQuery();
        submitFlow();

        await expectRoute(AI_CATALOG_FLOWS_SHOW_ROUTE, flow.id);
        expectMutation('updateAiCatalogFlow', {
          input: { ...flowInput, id: flow.id, visibility: flow.visibility },
        });
        expect(findToastMessages()).toEqual([]);
      });
    });

    describe('without permission', () => {
      setupBeforeEach(() => {
        setQueryVariant(aiCatalogFlowVariants).developer();
        mountFlow(editPath);
      });

      it('redirects to the show page', async () => {
        await expectRoute(AI_CATALOG_FLOWS_SHOW_ROUTE, flow.id);
      });
    });
  });

  describe('Duplicate flow', () => {
    describe('with permission', () => {
      setupBeforeEach(async () => {
        mountFlow(duplicatePath);
        await waitForElement(findNameInput);
      });

      it('creates a private copy and redirects to its show page', async () => {
        submitFlow();

        await expectRoute(AI_CATALOG_FLOWS_SHOW_ROUTE, createdFlow.id);
        expectMutation('createAiCatalogFlow', {
          input: {
            name: `Copy of ${flow.name}`,
            description: flow.description,
            definition: pinnedItemVersion.definition.trim(),
            projectId,
            visibility: VISIBILITY_LEVEL_PRIVATE,
          },
        });
        await expectToast('Flow created.');
      });

      it('stays on the duplicate page', async () => {
        await expectRoute(AI_CATALOG_FLOWS_DUPLICATE_ROUTE, flow.id);
      });
    });

    describe('without permission', () => {
      setupBeforeEach(() => {
        setQueryVariant(aiCatalogFlowVariants).developer();
        mountFlow(duplicatePath);
      });

      it('redirects to the show page', async () => {
        await expectRoute(AI_CATALOG_FLOWS_SHOW_ROUTE, flow.id);
      });
    });
  });

  describe('Explore show page', () => {
    const findProjectCheckbox = () => {
      const projectPicker = screen.queryByTestId('project-multi-select');
      return projectPicker
        ? within(projectPicker).queryByRole('checkbox', {
            name: (label) => label.includes(availableProject.nameWithNamespace),
          })
        : null;
    };

    setupBeforeEach(async () => {
      setAbilities({ readAiCatalog: true });
      setQueryVariant(aiCatalogFlowVariants).notEnabled();
      mountFlow(`/flows/${getIdFromGraphQLId(notEnabledFlow.id)}`, { explore: true });
      await waitForElement(whenEnabled(() => screen.queryByTestId('enable-button')));
    });

    it('enables the flow in the selected project', async () => {
      await enable();
      await waitAndClick(findProjectCheckbox);
      await submitModal('enable-item-modal');

      await expectToast('Enabled in selected project(s).');
      expectMutation('createAiCatalogItemConsumerBulk', {
        input: expect.objectContaining({
          itemId: notEnabledFlow.id,
          projectIds: [availableProject.id],
        }),
      });
    });

    it('scopes available projects to the current item without enabling it', async () => {
      await enable();
      await waitForElement(findProjectCheckbox);

      expect(lastRequestVariables('aiCatalogAvailableProjects')).toMatchObject({
        itemId: notEnabledFlow.id,
      });
      expect(capturedRequests.createAiCatalogItemConsumerBulk ?? []).toHaveLength(0);
    });
  });

  describe('Project show page', () => {
    describe('with no project configuration', () => {
      setupBeforeEach(() => {
        setAbilities({ adminAiCatalogItemConsumer: true });
        setQueryVariant(aiCatalogFlowVariants).notEnabled();
        mountFlow(`/flows/${getIdFromGraphQLId(notEnabledFlow.id)}`);
      });

      it('enables the flow in the current project', async () => {
        await enable();
        await submitModal('enable-item-modal');

        await expectToast(`Flow enabled in ${consumerProject.name}.`);
        expectMutation('createAiCatalogItemConsumer', {
          input: expect.objectContaining({ itemId: notEnabledFlow.id, target: { projectId } }),
        });
      });
    });

    describe('with a pinned project version', () => {
      setupBeforeEach(async () => {
        setAbilities({ adminAiCatalogItemConsumer: true });
        mountFlow(flowPath, { stubConfirmModal: true });
        await waitForElement(() => screen.queryByTestId('metadata-version'));
      });

      it('disables the flow and switches the display to the latest version', async () => {
        expect(getText(screen.getByTestId('metadata-version'))).toContain(
          pinnedItemVersion.humanVersionName,
        );
        watchFlowQuery();
        await waitAndClick(() => screen.queryByTestId('disable-button'));
        await confirm('disable-item-modal');

        await expectToast('Flow disabled in this project.');
        expectMutation('deleteAiCatalogItemConsumer', { id: flow.configurationForProject.id });
        await waitForAssertion(() => {
          expect(getText(screen.getByTestId('metadata-version'))).toContain(
            flow.latestVersion.humanVersionName,
          );
        });
      });
    });

    describe('without permission to delete permanently', () => {
      setupBeforeEach(() => {
        mountFlow(flowPath, { stubConfirmModal: true });
      });

      it('hides the flow and returns to the flow list', async () => {
        await openAction('delete-button', 'Hide');
        await confirm('delete-item-modal');

        await expectRoute(AI_CATALOG_FLOWS_ROUTE);
        expectMutation('deleteAiCatalogFlow', { id: flow.id, forceHardDelete: false });
      });
    });

    describe('with permission to delete permanently', () => {
      setupBeforeEach(() => {
        setAbilities({ forceHardDeleteAiCatalogItem: true });
        mountFlow(flowPath, { stubConfirmModal: true });
      });

      it.each([
        ['Delete permanently', true],
        ['Hide from the AI Catalog', false],
      ])('returns to the flow list after choosing "%s"', async (label, forceHardDelete) => {
        await openAction('delete-button', 'Delete');
        const modal = await waitForElement(() => findModal('delete-item-modal'));
        const option = modal.querySelector(`input[value="${forceHardDelete}"]`);
        expect(getText(option.labels[0])).toContain(label);
        option.click();
        await waitForAssertion(() => expect(option.checked).toBe(true));
        await confirm('delete-item-modal');

        await expectRoute(AI_CATALOG_FLOWS_ROUTE);
        expectMutation('deleteAiCatalogFlow', { id: flow.id, forceHardDelete });
      });
    });

    describe('with permission to report', () => {
      setupBeforeEach(() => {
        setAbilities({ reportAiCatalogItem: true });
        mountFlow(flowPath);
      });

      it('reports the flow and shows a confirmation toast', async () => {
        const reason = 'SPAM_OR_LOW_QUALITY';
        const body = 'This flow is spam.';
        await openAction('report-button', 'Report to admin');
        const modal = await waitForElement(() => findModal('ai-catalog-item-report-modal'));
        modal.querySelector(`input[value="${reason}"]`).click();
        await waitAndSetValue(
          () => within(modal).queryByLabelText('Additional information', { exact: false }),
          body,
        );
        await submitModal('ai-catalog-item-report-modal');

        await expectToast('Report submitted successfully.');
        expectMutation('reportAiCatalogItem', { input: { id: flow.id, reason, body } });
      });
    });
  });
});

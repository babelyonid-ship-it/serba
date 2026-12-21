import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlDisclosureDropdown, GlTable } from '@gitlab/ui';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { stubComponent, RENDER_ALL_SLOTS_TEMPLATE } from 'helpers/stub_component';
import { createAlert } from '~/alert';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import ConfirmActionModal from '~/vue_shared/components/confirm_action_modal.vue';
import FlowVariablesField from 'ee/ai/catalog/components/flow_variables_field.vue';
import FlowVariableModal from 'ee/ai/catalog/components/flow_variable_modal.vue';
import updateItemConsumerVariables from 'ee/ai/catalog/graphql/mutations/update_ai_catalog_item_consumer_variables.mutation.graphql';
import aiCatalogFlowQuery from 'ee/ai/catalog/graphql/queries/ai_catalog_flow.query.graphql';
import { mockAiCatalogFlowResponse, mockFlow } from '../mock_data';

jest.mock('~/alert');
jest.mock('~/sentry/sentry_browser_wrapper');

Vue.use(VueApollo);

const consumerId = 'gid://gitlab/Ai::Catalog::ItemConsumer/12';
const masked = {
  id: 'gid://gitlab/Ai::Catalog::ItemConsumerVariable/1',
  key: 'SLACK_BOT_TOKEN',
  masked: true,
  value: null,
  updatedAt: '2026-11-30T10:00:00Z',
  __typename: 'AiCatalogItemConsumerVariable',
};
const plain = {
  id: 'gid://gitlab/Ai::Catalog::ItemConsumerVariable/2',
  key: 'API_ORG',
  masked: false,
  value: 'gitlab-analytics',
  updatedAt: '2026-12-01T10:00:00Z',
  __typename: 'AiCatalogItemConsumerVariable',
};
const newVariable = { key: 'NEW', value: 'secret-value-1', masked: true };

const manyVariables = (count) =>
  Array.from({ length: count }, (_, i) => ({ ...plain, id: `gid://${i}`, key: `KEY_${i}` }));

const mutationResponse = (errors = []) => ({
  data: {
    aiCatalogItemConsumerUpdate: {
      errors,
      itemConsumer: errors.length
        ? null
        : { id: consumerId, variables: [], __typename: 'AiCatalogItemConsumer' },
      __typename: 'AiCatalogItemConsumerUpdatePayload',
    },
  },
});

describe('FlowVariablesField', () => {
  let wrapper;
  let mutationHandler;
  let flowQueryHandler;
  const toastShow = jest.fn();

  const createComponent = ({
    variables = [masked, plain],
    canEdit = true,
    handler,
    mountFn = shallowMountExtended,
  } = {}) => {
    mutationHandler = handler || jest.fn().mockResolvedValue(mutationResponse());
    flowQueryHandler = jest.fn().mockResolvedValue(mockAiCatalogFlowResponse);

    const mockApollo = createMockApollo([
      [updateItemConsumerVariables, mutationHandler],
      [aiCatalogFlowQuery, flowQueryHandler],
    ]);
    // refetchQueries only refetches active queries, so keep the flow query observed.
    mockApollo.defaultClient
      .watchQuery({ query: aiCatalogFlowQuery, variables: { id: mockFlow.id } })
      .subscribe();

    wrapper = mountFn(FlowVariablesField, {
      apolloProvider: mockApollo,
      propsData: {
        flowName: 'Sentry triage',
        configuration: {
          id: consumerId,
          variables,
          userPermissions: { adminAiCatalogItemConsumer: canEdit },
        },
      },
      mocks: { $toast: { show: toastShow } },
      stubs: {
        CrudComponent: stubComponent(CrudComponent, { template: RENDER_ALL_SLOTS_TEMPLATE }),
        FlowVariableModal: true,
        ConfirmActionModal: true,
      },
    });
  };

  const findCrud = () => wrapper.findComponent(CrudComponent);
  const findAddButton = () => wrapper.findComponentByTestId('add-variable-button');
  const findLimitText = () => wrapper.findByTestId('variables-limit');
  const findModal = () => wrapper.findComponent(FlowVariableModal);
  const findDeleteModal = () => wrapper.findComponent(ConfirmActionModal);
  const findKeys = () => wrapper.findAllByTestId('variable-key').wrappers.map((w) => w.text());
  const findDropdowns = () => wrapper.findAllComponents(GlDisclosureDropdown);
  const runAction = (rowIndex, actionIndex) =>
    findDropdowns().at(rowIndex).props('items')[actionIndex].action();

  const openAdd = async () => {
    findAddButton().vm.$emit('click');
    await nextTick();
  };
  const submitNewVariable = async (input = newVariable) => {
    await openAdd();
    findModal().vm.$emit('submit', input);
    await waitForPromises();
  };

  describe('with variables', () => {
    beforeEach(() => {
      createComponent();
    });

    it('says which flow receives the variables and points to Secrets Manager', () => {
      expect(findCrud().props('description')).toBe(
        'Only this flow in this project receives these variables. To use one credential in several flows, store it in Secrets Manager.',
      );
    });

    it('shows the title, count and an enabled add button', () => {
      expect(findCrud().props()).toMatchObject({ title: 'Variables', count: 2 });
      expect(findAddButton().text()).toBe('Add variable');
      expect(findAddButton().props('disabled')).toBe(false);
      expect(findLimitText().exists()).toBe(false);
    });

    describe('when adding', () => {
      beforeEach(async () => {
        await openAdd();
      });

      it('opens the modal empty', () => {
        expect(findModal().props()).toMatchObject({ visible: true, variable: null });
      });

      describe('when the configuration changes while the modal is open', () => {
        beforeEach(async () => {
          await wrapper.setProps({
            configuration: {
              id: consumerId,
              variables: [masked, plain, { ...plain, id: 'gid://3', key: 'NEW' }],
              userPermissions: { adminAiCatalogItemConsumer: true },
            },
          });
        });

        it('keeps the keys captured on open', () => {
          expect(findModal().props('existingKeys')).toEqual(['API_ORG', 'SLACK_BOT_TOKEN']);
        });
      });
    });

    describe('when saving a variable', () => {
      beforeEach(async () => {
        await waitForPromises();
        flowQueryHandler.mockClear();
        await submitNewVariable();
      });

      it('sends the variable', () => {
        expect(mutationHandler).toHaveBeenCalledWith({ id: consumerId, variables: [newVariable] });
      });

      it('closes the modal and confirms', () => {
        expect(findModal().props('visible')).toBe(false);
        expect(toastShow).toHaveBeenCalledWith('Variable added.');
      });

      it('refetches the flow so the list shows the saved variable', () => {
        expect(flowQueryHandler).toHaveBeenCalledTimes(1);
      });
    });

    describe('when only the refresh fails', () => {
      beforeEach(async () => {
        await waitForPromises();
        flowQueryHandler.mockRejectedValue(new Error('refresh failed'));
        await submitNewVariable();
      });

      it('reports the save as done', () => {
        expect(findModal().props()).toMatchObject({ visible: false, serverErrors: [] });
        expect(toastShow).toHaveBeenCalledWith('Variable added.');
      });

      it('reports the refresh error', () => {
        expect(Sentry.captureException).toHaveBeenCalledWith(new Error('refresh failed'));
      });
    });
  });

  describe('when the server rejects the variable', () => {
    beforeEach(async () => {
      createComponent({
        handler: jest
          .fn()
          .mockResolvedValue(
            mutationResponse([
              'Variables key is reserved by GitLab. Use a different name',
              'Variables value cannot be blank',
              'Variables cannot be more than 20 per flow',
              'Variable not found',
            ]),
          ),
      });
      await submitNewVariable({ key: 'CI_X', value: 'secret-value-1', masked: true });
    });

    it('keeps the modal open and shows key errors under the key and others in the alert', () => {
      expect(findModal().props()).toMatchObject({
        visible: true,
        keyServerErrors: ['Key is reserved by GitLab. Use a different name'],
        serverErrors: [
          'Value cannot be blank',
          'Variables cannot be more than 20 per flow',
          'Variable not found',
        ],
      });
    });
  });

  describe('when the request fails', () => {
    beforeEach(async () => {
      createComponent({ handler: jest.fn().mockRejectedValue(new Error('boom')) });
      await submitNewVariable();
    });

    it('shows a generic error', () => {
      expect(findModal().props('serverErrors')).toEqual([
        'The variable could not be saved. Try again.',
      ]);
    });

    it('reports the error', () => {
      expect(Sentry.captureException).toHaveBeenCalledWith(new Error('boom'));
    });
  });

  describe('rows', () => {
    beforeEach(() => {
      createComponent({ mountFn: mountExtended });
    });

    it('lists keys from A to Z', () => {
      expect(findKeys()).toEqual(['API_ORG', 'SLACK_BOT_TOKEN']);
    });

    it('shows unmasked values and hides masked ones', () => {
      expect(wrapper.findByTestId('variable-value').text()).toBe('gitlab-analytics');
      expect(wrapper.findComponent(GlTable).text()).toContain('*****');
      expect(wrapper.findComponent(GlTable).text()).toContain('Masked');
    });

    describe('when editing', () => {
      beforeEach(async () => {
        runAction(1, 0);
        await nextTick();
      });

      it('opens the modal with the variable', () => {
        expect(findModal().props()).toMatchObject({ visible: true, variable: masked });
        expect(findModal().props('existingKeys')).toEqual(['API_ORG']);
      });
    });

    describe('when deleting', () => {
      beforeEach(async () => {
        runAction(1, 1);
        await nextTick();
      });

      it('asks first', () => {
        expect(findDeleteModal().props()).toMatchObject({
          title: 'Delete variable',
          actionText: 'Delete variable',
          variant: 'danger',
        });
      });

      describe('when confirmed', () => {
        beforeEach(async () => {
          await findDeleteModal().props('actionFn')();
        });

        it('deletes the variable', () => {
          expect(mutationHandler).toHaveBeenCalledWith({
            id: consumerId,
            variables: [{ id: masked.id, destroy: true }],
          });
        });

        it('confirms', () => {
          expect(toastShow).toHaveBeenCalledWith('Variable deleted.');
        });
      });

      describe('when the delete fails', () => {
        beforeEach(async () => {
          mutationHandler.mockResolvedValue(mutationResponse(['Variable not found']));
          await findDeleteModal().props('actionFn')();
        });

        it('shows an alert', () => {
          expect(createAlert).toHaveBeenCalledWith({ message: 'Variable not found' });
        });
      });

      describe('when the network fails', () => {
        let rejection;

        beforeEach(async () => {
          mutationHandler.mockRejectedValue(new Error('Failed to fetch'));
          rejection = await findDeleteModal()
            .props('actionFn')()
            .catch((e) => e);
        });

        it('rejects with a translated message', () => {
          expect(rejection).toBe('The variable could not be deleted. Try again.');
        });

        it('reports the error', () => {
          expect(Sentry.captureException).toHaveBeenCalledWith(new Error('Failed to fetch'));
        });
      });
    });
  });

  describe.each`
    count | disabled | showsLimit
    ${20} | ${true}  | ${true}
    ${19} | ${false} | ${false}
  `('with $count variables', ({ count, disabled, showsLimit }) => {
    beforeEach(() => {
      createComponent({ variables: manyVariables(count) });
    });

    it(`sets the add button disabled to ${disabled}`, () => {
      expect(findAddButton().props('disabled')).toBe(disabled);
    });

    it(`${showsLimit ? 'shows' : 'does not show'} the limit`, () => {
      expect(findLimitText().exists()).toBe(showsLimit);
    });
  });

  describe('without variables', () => {
    beforeEach(() => {
      createComponent({ variables: [] });
    });

    it('shows the empty text', () => {
      expect(findCrud().text()).toContain('No variables yet.');
    });
  });

  describe('when the user cannot edit', () => {
    beforeEach(() => {
      createComponent({ canEdit: false, mountFn: mountExtended });
    });

    it('hides the add button and row actions', () => {
      expect(findAddButton().exists()).toBe(false);
      expect(findDropdowns()).toHaveLength(0);
    });
  });

  describe('when the user cannot edit and is at the limit', () => {
    beforeEach(() => {
      createComponent({ canEdit: false, variables: manyVariables(20) });
    });

    it('hides the limit text', () => {
      expect(findLimitText().exists()).toBe(false);
    });
  });
});

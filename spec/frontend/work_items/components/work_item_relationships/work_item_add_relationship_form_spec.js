import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { GlForm, GlFormRadioGroup, GlAlert } from '@gitlab/ui';

import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';

import WorkItemAddRelationshipForm from '~/work_items/components/work_item_relationships/work_item_add_relationship_form.vue';
import WorkItemTokenInput from '~/work_items/components/shared/work_item_token_input.vue';
import addLinkedItemsMutation from '~/work_items/graphql/add_linked_items.mutation.graphql';
import { LINKED_ITEM_TYPE_VALUE, MAX_WORK_ITEMS } from '~/work_items/constants';

import {
  generateWorkItemsListWithId,
  workItemLinkedItemsFeaturesResponse,
} from 'ee_else_ce_jest/work_items/mock_data';

const linkedWorkItemResponse = (errors = []) => ({
  data: {
    workItemAddLinkedItems: {
      workItem: workItemLinkedItemsFeaturesResponse.data.namespace.workItem,
      errors,
      __typename: 'WorkItemAddLinkedItemsPayload',
    },
  },
});

describe('WorkItemAddRelationshipForm', () => {
  Vue.use(VueApollo);

  let wrapper;
  const linkedWorkItemsSuccessMutationHandler = jest
    .fn()
    .mockResolvedValue(linkedWorkItemResponse());

  const createComponent = async ({
    workItemId = 'gid://gitlab/WorkItem/1',
    workItemIid = '1',
    workItemType = 'Objective',
    childrenIds = [],
    linkedWorkItemsMutationHandler = linkedWorkItemsSuccessMutationHandler,
    hasBlockedWorkItemsFeature = true,
  } = {}) => {
    const mockApolloProvider = createMockApollo([
      [addLinkedItemsMutation, linkedWorkItemsMutationHandler],
    ]);

    wrapper = shallowMountExtended(WorkItemAddRelationshipForm, {
      apolloProvider: mockApolloProvider,
      propsData: {
        workItemId,
        workItemIid,
        workItemFullPath: 'test-project-path',
        workItemType,
        childrenIds,
        hasBlockedWorkItemsFeature,
      },
    });

    await waitForPromises();
  };

  const findLinkWorkItemForm = () => wrapper.findComponent(GlForm);
  const findLinkWorkItemButton = () => wrapper.findByTestId('link-work-item-button');
  const findMaxWorkItemNote = () => wrapper.findByTestId('max-work-item-note');
  const findRadioGroup = () => wrapper.findComponent(GlFormRadioGroup);
  const findWorkItemTokenInput = () => wrapper.findComponent(WorkItemTokenInput);
  const findGlAlert = () => wrapper.findComponent(GlAlert);

  beforeEach(async () => {
    await createComponent();
  });

  it('renders link work item form with default values', () => {
    expect(findLinkWorkItemForm().exists()).toBe(true);
    expect(findRadioGroup().props('options')).toEqual([
      { text: 'relates to', value: LINKED_ITEM_TYPE_VALUE.RELATED },
      { text: 'blocks', value: LINKED_ITEM_TYPE_VALUE.BLOCKS },
      { text: 'is blocked by', value: LINKED_ITEM_TYPE_VALUE.BLOCKED_BY },
    ]);
    expect(findLinkWorkItemButton().attributes().disabled).toBe('true');
    expect(findMaxWorkItemNote().text()).toBe('Add up to 10 items at a time.');
  });

  describe('when hasBlockedWorkItemsFeature is false', () => {
    beforeEach(async () => {
      await createComponent({ hasBlockedWorkItemsFeature: false });
    });

    it('does not render relationship type radio options', () => {
      expect(findLinkWorkItemForm().exists()).toBe(true);
      expect(findRadioGroup().exists()).toBe(false);
    });
  });

  it('renders work item token input with default props', () => {
    expect(findWorkItemTokenInput().props()).toMatchObject({
      value: [],
      fullPath: 'test-project-path',
      childrenIds: [],
      parentWorkItemId: 'gid://gitlab/WorkItem/1',
      areWorkItemsToAddValid: true,
    });
  });

  describe('linking a work item', () => {
    const selectWorkItemTokens = (workItems) => {
      findWorkItemTokenInput().vm.$emit('input', workItems);
    };

    describe('when work item is selected', () => {
      beforeEach(async () => {
        await selectWorkItemTokens([
          {
            id: 'gid://gitlab/WorkItem/644',
          },
        ]);
      });

      it('enables add button', () => {
        expect(findLinkWorkItemButton().attributes('disabled')).toBeUndefined();
      });
    });

    describe('when more than 10 work items are selected', () => {
      beforeEach(async () => {
        await selectWorkItemTokens(generateWorkItemsListWithId(MAX_WORK_ITEMS + 1));
      });

      it('disables button', () => {
        expect(findWorkItemTokenInput().props('areWorkItemsToAddValid')).toBe(false);
        expect(findLinkWorkItemButton().attributes().disabled).toBe('true');
        expect(findMaxWorkItemNote().exists()).toBe(false);
        expect(wrapper.text()).toContain('Only 10 items can be added at a time.');
      });
    });

    it.each`
      assertionName | linkTypeInput
      ${'related'}  | ${LINKED_ITEM_TYPE_VALUE.RELATED}
      ${'blocking'} | ${LINKED_ITEM_TYPE_VALUE.BLOCKED_BY}
    `('selects and links $assertionName work item', async ({ linkTypeInput }) => {
      findRadioGroup().vm.$emit('input', linkTypeInput);
      await selectWorkItemTokens([
        {
          id: 'gid://gitlab/WorkItem/641',
        },
        {
          id: 'gid://gitlab/WorkItem/642',
        },
      ]);

      expect(findWorkItemTokenInput().props('areWorkItemsToAddValid')).toBe(true);

      findLinkWorkItemForm().vm.$emit('submit', {
        preventDefault: jest.fn(),
        stopPropagation: jest.fn(),
      });
      await waitForPromises();

      expect(linkedWorkItemsSuccessMutationHandler).toHaveBeenCalledWith({
        input: {
          id: 'gid://gitlab/WorkItem/1',
          linkType: linkTypeInput,
          workItemsIds: ['gid://gitlab/WorkItem/641', 'gid://gitlab/WorkItem/642'],
        },
      });
    });

    it('shows a mutation error on the token input until the selected items change', async () => {
      const errorMessage = '#642 cannot be added: is a parent or child of this work item';
      const workItems = [{ id: 'gid://gitlab/WorkItem/641' }, { id: 'gid://gitlab/WorkItem/642' }];
      await createComponent({
        linkedWorkItemsMutationHandler: jest
          .fn()
          .mockResolvedValue(linkedWorkItemResponse([errorMessage])),
      });
      await selectWorkItemTokens(workItems);

      findLinkWorkItemForm().vm.$emit('submit', {
        preventDefault: jest.fn(),
        stopPropagation: jest.fn(),
      });
      await waitForPromises();

      expect(findGlAlert().exists()).toBe(false);
      expect(findWorkItemTokenInput().props('selectionError')).toBe(errorMessage);
      expect(findWorkItemTokenInput().props('value')).toEqual(workItems);
      expect(findMaxWorkItemNote().exists()).toBe(true);

      await selectWorkItemTokens(workItems.slice(0, 1));

      expect(findWorkItemTokenInput().props('selectionError')).toBeNull();
    });

    it('clears a mutation error on relationship type change', async () => {
      const errorMessage = '#642 cannot be added: is a parent or child of this work item';
      const workItems = [{ id: 'gid://gitlab/WorkItem/641' }, { id: 'gid://gitlab/WorkItem/642' }];
      await createComponent({
        linkedWorkItemsMutationHandler: jest
          .fn()
          .mockResolvedValue(linkedWorkItemResponse([errorMessage])),
      });
      await selectWorkItemTokens(workItems);

      findLinkWorkItemForm().vm.$emit('submit', {
        preventDefault: jest.fn(),
        stopPropagation: jest.fn(),
      });
      await waitForPromises();

      expect(findWorkItemTokenInput().props('selectionError')).toBe(errorMessage);

      findRadioGroup().vm.$emit('input', LINKED_ITEM_TYPE_VALUE.BLOCKS);
      await waitForPromises();

      expect(findWorkItemTokenInput().props('selectionError')).toBeNull();
    });

    it('shows a network error in the form alert', async () => {
      await createComponent({
        linkedWorkItemsMutationHandler: jest.fn().mockRejectedValue(new Error('Network Error')),
      });
      await selectWorkItemTokens([
        {
          id: 'gid://gitlab/WorkItem/641',
        },
      ]);

      findLinkWorkItemForm().vm.$emit('submit', {
        preventDefault: jest.fn(),
        stopPropagation: jest.fn(),
      });
      await waitForPromises();

      expect(findGlAlert().text()).toBe(
        'Something went wrong when trying to link a item. Please try again.',
      );
      expect(findWorkItemTokenInput().props('selectionError')).toBeNull();
    });

    it('ignores a mutation error for a previous relationship type', async () => {
      const { promise, resolve } = Promise.withResolvers();
      await createComponent({
        linkedWorkItemsMutationHandler: jest.fn().mockReturnValue(promise),
      });
      await selectWorkItemTokens([{ id: 'gid://gitlab/WorkItem/641' }]);

      findLinkWorkItemForm().vm.$emit('submit', {
        preventDefault: jest.fn(),
        stopPropagation: jest.fn(),
      });
      findRadioGroup().vm.$emit('input', LINKED_ITEM_TYPE_VALUE.BLOCKS);
      resolve(linkedWorkItemResponse(['Linked item failed']));
      await waitForPromises();

      expect(findWorkItemTokenInput().props('selectionError')).toBeNull();
    });
  });
});

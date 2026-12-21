import Vue, { h, nextTick, reactive } from 'vue';
import VueApollo from 'vue-apollo';
import { GlFormInput } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import WorkItemCustomFieldNumber from 'ee/work_items/components/work_item_custom_fields_number.vue';
import { newWorkItemId } from '~/work_items/utils';
import updateWorkItemCustomFieldsMutation from 'ee/work_items/graphql/update_work_item_custom_fields.mutation.graphql';
import { ENTER_KEY } from '~/lib/utils/keys';
import WorkItemSidebarWidget from '~/work_items/components/shared/work_item_sidebar_widget.vue';
import { CUSTOM_FIELDS_TYPE_NUMBER, CUSTOM_FIELDS_TYPE_TEXT } from '~/work_items/constants';

describe('WorkItemCustomFieldsNumber', () => {
  let wrapper;

  Vue.use(VueApollo);

  const defaultWorkItemId = 'gid://gitlab/WorkItem/1';

  const defaultField = {
    customField: {
      id: '1-number',
      fieldType: CUSTOM_FIELDS_TYPE_NUMBER,
      name: 'Number custom field label',
    },
    value: 5,
  };

  const mutationSuccessHandler = jest.fn().mockResolvedValue({
    data: {
      workItemUpdate: {
        workItem: {
          id: defaultWorkItemId,
        },
        errors: [],
      },
    },
  });

  const findEditButton = () => wrapper.findComponent('[data-testid="edit-button"]');
  const findInput = () => wrapper.findComponent(GlFormInput);
  const findValue = () => wrapper.find('[data-testid="custom-field-value"]');
  const findRemoveButton = () => wrapper.findComponent('[title="Remove number"]');

  const createComponent = ({
    canUpdate = true,
    customField = defaultField,
    mutationHandler = mutationSuccessHandler,
  } = {}) => {
    wrapper = shallowMount(WorkItemCustomFieldNumber, {
      apolloProvider: createMockApollo([[updateWorkItemCustomFieldsMutation, mutationHandler]]),
      propsData: {
        canUpdate,
        customField,
        workItemType: 'Task',
        workItemId: defaultWorkItemId,
      },
      stubs: {
        WorkItemSidebarWidget,
      },
    });
  };

  let parentState;

  const createComponentInParent = () => {
    parentState = reactive({ customField: defaultField });
    wrapper = shallowMount(
      {
        render: () =>
          h(WorkItemCustomFieldNumber, {
            canUpdate: true,
            customField: parentState.customField,
            workItemType: 'Task',
            workItemId: defaultWorkItemId,
          }),
      },
      {
        apolloProvider: createMockApollo([
          [updateWorkItemCustomFieldsMutation, mutationSuccessHandler],
        ]),
        stubs: { WorkItemCustomFieldsNumber: false, WorkItemSidebarWidget },
      },
    );
  };

  const updateCustomFieldFromParent = async (customField) => {
    parentState.customField = customField;
    await nextTick();
  };

  describe('rendering', () => {
    it('renders if custom field exists and type is correct', () => {
      createComponent();

      expect(wrapper.text()).toContain('Number custom field label');
    });

    it('does not render if custom field is empty', () => {
      createComponent({ customField: {} });

      expect(wrapper.text()).toContain('');
    });

    it('does not render if custom field type is incorrect', () => {
      createComponent({
        customField: {
          customField: {
            id: '1-text',
            fieldType: CUSTOM_FIELDS_TYPE_TEXT,
            name: 'Text custom field label',
          },
          value: 'Sample text',
        },
      });

      expect(wrapper.text()).toContain('');
    });

    describe('when editing', () => {
      beforeEach(async () => {
        createComponent();
        findEditButton().vm.$emit('click');
        await nextTick();
      });

      it('renders number input', () => {
        expect(findInput().attributes()).toMatchObject({
          min: '0',
          type: 'number',
        });
      });
    });
  });

  describe('value', () => {
    describe('when number is set', () => {
      beforeEach(() => {
        createComponent();
      });

      it('shows value', () => {
        expect(findValue().text()).toContain('5');
      });
    });

    describe('when no number is set', () => {
      beforeEach(() => {
        createComponent({
          customField: {
            customField: {
              id: '1-number',
              fieldType: CUSTOM_FIELDS_TYPE_NUMBER,
              name: 'Number custom field label',
            },
            value: null,
          },
        });
      });

      it('shows None', () => {
        expect(findValue().text()).toContain('None');
      });
    });

    describe('when invalid value type is received', () => {
      beforeEach(() => {
        createComponent({
          customField: {
            customField: {
              id: '1-number',
              fieldType: CUSTOM_FIELDS_TYPE_NUMBER,
              name: 'Number custom field label',
            },
            value: 'Text',
          },
        });
      });

      it('shows None', () => {
        expect(findValue().text()).toContain('None');
      });
    });
  });

  describe('updating the value', () => {
    describe('when option is selected if is create flow', () => {
      beforeEach(async () => {
        createComponent({ workItemId: newWorkItemId('Task') });
        await nextTick();
        const newValue = '10';
        await findEditButton().vm.$emit('click');
        findInput().vm.$emit('input', newValue);
        findInput().vm.$emit('blur');
        await waitForPromises();
      });

      it('does not call "workItemUpdate" mutation', () => {
        expect(mutationSuccessHandler).not.toHaveBeenCalled();
      });
    });

    describe('when updating number', () => {
      beforeEach(async () => {
        createComponent();
        const newValue = '10';
        findEditButton().vm.$emit('click');
        await nextTick();
        findInput().vm.$emit('input', newValue);
        findInput().vm.$emit('keydown', new KeyboardEvent('keydown', { key: ENTER_KEY }));
      });

      it('sends mutation with correct variables', () => {
        expect(mutationSuccessHandler).toHaveBeenCalledWith({
          input: {
            id: defaultWorkItemId,
            customFieldsWidget: [
              {
                customFieldId: defaultField.customField.id,
                numberValue: 10,
              },
            ],
          },
        });
      });
    });

    describe('when clearing the field', () => {
      beforeEach(async () => {
        createComponent();
        findEditButton().vm.$emit('click');
        await nextTick();
        findInput().vm.$emit('input', '');
        findInput().vm.$emit('keydown', new KeyboardEvent('keydown', { key: ENTER_KEY }));
      });

      it('sends null', () => {
        expect(mutationSuccessHandler).toHaveBeenCalledWith({
          input: {
            id: defaultWorkItemId,
            customFieldsWidget: [
              {
                customFieldId: defaultField.customField.id,
                numberValue: null,
              },
            ],
          },
        });
      });
    });

    it('allows setting of decimal values', async () => {
      createComponent();

      findEditButton().vm.$emit('click');
      await nextTick();
      findInput().vm.$emit('input', '-500.5');
      findInput().vm.$emit('keydown', new KeyboardEvent('keydown', { key: ENTER_KEY }));

      expect(mutationSuccessHandler).toHaveBeenCalledWith({
        input: {
          id: defaultWorkItemId,
          customFieldsWidget: [
            {
              customFieldId: defaultField.customField.id,
              numberValue: -500.5,
            },
          ],
        },
      });
    });

    describe('when the input value is the same', () => {
      beforeEach(async () => {
        createComponent();
        findEditButton().vm.$emit('click');
        await nextTick();
        findInput().vm.$emit('input', '5');
        findInput().vm.$emit('keydown', new KeyboardEvent('keydown', { key: ENTER_KEY }));
      });

      it('does not call mutation', () => {
        expect(mutationSuccessHandler).not.toHaveBeenCalled();
      });
    });

    describe('when mutation returns an error', () => {
      beforeEach(async () => {
        jest.spyOn(Sentry, 'captureException');
        const errorMessage = 'Failed to update';
        const mutationHandler = jest.fn().mockResolvedValue({
          data: {
            workItemUpdate: {
              errors: [errorMessage],
            },
          },
        });
        createComponent({ mutationHandler });
        findEditButton().vm.$emit('click');
        await nextTick();
        findInput().vm.$emit('input', '10');
        findInput().vm.$emit('keydown', new KeyboardEvent('keydown', { key: ENTER_KEY }));
        await waitForPromises();
      });

      it('emits error event', () => {
        expect(wrapper.emitted('error')).toEqual([
          ['Something went wrong while updating the Task. Please try again.'],
        ]);
        expect(Sentry.captureException).toHaveBeenCalled();
      });
    });

    describe('when mutation catches error', () => {
      beforeEach(async () => {
        jest.spyOn(Sentry, 'captureException');
        const errorHandler = jest.fn().mockRejectedValue(new Error());
        createComponent({ mutationHandler: errorHandler });
        findEditButton().vm.$emit('click');
        await nextTick();
        findInput().vm.$emit('input', '200');
        findInput().vm.$emit('keydown', new KeyboardEvent('keydown', { key: ENTER_KEY }));
        await waitForPromises();
      });

      it('emits error event', () => {
        expect(wrapper.emitted('error')).toEqual([
          ['Something went wrong while updating the Task. Please try again.'],
        ]);
        expect(Sentry.captureException).toHaveBeenCalled();
      });
    });
  });

  describe('when a number is typed but not saved yet', () => {
    beforeEach(async () => {
      createComponentInParent();
      findEditButton().vm.$emit('click');
      await nextTick();
      findInput().vm.$emit('input', '10');
      await nextTick();
    });

    it('shows the typed number', () => {
      expect(findInput().props('value')).toBe('10');
    });

    describe('and the work item updates with the same saved number', () => {
      beforeEach(async () => {
        await updateCustomFieldFromParent({ ...defaultField });
      });

      it('keeps the typed number', () => {
        expect(findInput().props('value')).toBe('10');
      });
    });

    describe('and the work item updates with a new saved number', () => {
      beforeEach(async () => {
        await updateCustomFieldFromParent({ ...defaultField, value: 7 });
      });

      it('shows the new saved number', () => {
        expect(findInput().props('value')).toBe(7);
      });
    });
  });

  describe('when no number is saved and a typed number is cleared', () => {
    beforeEach(async () => {
      createComponent({ customField: { ...defaultField, value: null } });
      findEditButton().vm.$emit('click');
      await nextTick();
      findInput().vm.$emit('input', '10');
      await nextTick();
      findRemoveButton().vm.$emit('click');
      await nextTick();
    });

    it('does not call the mutation', () => {
      expect(mutationSuccessHandler).not.toHaveBeenCalled();
    });

    it('shows None', () => {
      expect(findValue().text()).toBe('None');
    });
  });

  describe('when the typed number equals the saved number in another form', () => {
    beforeEach(async () => {
      createComponent();
      findEditButton().vm.$emit('click');
      await nextTick();
      findInput().vm.$emit('input', '5.0');
      findInput().vm.$emit('keydown', new KeyboardEvent('keydown', { key: ENTER_KEY }));
      await nextTick();
    });

    it('does not call the mutation', () => {
      expect(mutationSuccessHandler).not.toHaveBeenCalled();
    });

    it('shows the saved number', () => {
      expect(findValue().text()).toBe('5');
    });
  });
});

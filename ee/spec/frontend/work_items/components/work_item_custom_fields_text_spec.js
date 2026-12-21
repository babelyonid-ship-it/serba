import Vue, { h, nextTick, reactive } from 'vue';
import VueApollo from 'vue-apollo';
import { GlFormGroup, GlFormInput, GlLink, GlTruncate } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import createMockApollo from 'helpers/mock_apollo_helper';
import { stubComponent } from 'helpers/stub_component';
import waitForPromises from 'helpers/wait_for_promises';
import WorkItemCustomFieldText from 'ee/work_items/components/work_item_custom_fields_text.vue';
import { ENTER_KEY } from '~/lib/utils/keys';
import WorkItemSidebarWidget from '~/work_items/components/shared/work_item_sidebar_widget.vue';
import { CUSTOM_FIELDS_TYPE_NUMBER, CUSTOM_FIELDS_TYPE_TEXT } from '~/work_items/constants';
import { newWorkItemId } from '~/work_items/utils';
import updateWorkItemCustomFieldsMutation from 'ee/work_items/graphql/update_work_item_custom_fields.mutation.graphql';

describe('WorkItemCustomFieldsText', () => {
  let wrapper;

  Vue.use(VueApollo);

  const defaultWorkItemId = 'gid://gitlab/WorkItem/1';

  const defaultField = {
    customField: {
      id: '1-text',
      fieldType: CUSTOM_FIELDS_TYPE_TEXT,
      name: 'Text custom field label',
    },
    value: 'Sample text',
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
  const findFormGroup = () => wrapper.findComponent(GlFormGroup);
  const findLink = () => wrapper.findComponent(GlLink);
  const findText = () => wrapper.findComponent(GlTruncate);
  const findValue = () => wrapper.find('[data-testid="custom-field-value"]');

  const createComponent = ({
    canUpdate = true,
    customField = defaultField,
    mutationHandler = mutationSuccessHandler,
  } = {}) => {
    wrapper = shallowMount(WorkItemCustomFieldText, {
      apolloProvider: createMockApollo([[updateWorkItemCustomFieldsMutation, mutationHandler]]),
      propsData: {
        canUpdate,
        customField,
        workItemType: 'Task',
        workItemId: defaultWorkItemId,
      },
      stubs: {
        GlFormGroup: stubComponent(GlFormGroup, {
          props: ['description'],
        }),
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
          h(WorkItemCustomFieldText, {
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
        stubs: {
          WorkItemCustomFieldsText: false,
          GlFormGroup: stubComponent(GlFormGroup, { props: ['description'] }),
          WorkItemSidebarWidget,
        },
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

      expect(wrapper.text()).toContain('Text custom field label');
    });

    it('does not render if custom field is empty', () => {
      createComponent({ customField: {} });

      expect(wrapper.text()).toContain('');
    });

    it('does not render if custom field type is incorrect', () => {
      createComponent({
        customField: {
          id: '1-number',
          fieldType: CUSTOM_FIELDS_TYPE_NUMBER,
          name: 'Number custom field label',
        },
        value: 5,
      });

      expect(wrapper.text()).toContain('');
    });

    describe('when editing', () => {
      beforeEach(async () => {
        createComponent();
        findEditButton().vm.$emit('click');
        await nextTick();
      });

      it('renders text input', () => {
        expect(findInput().attributes()).toMatchObject({
          maxlength: '1024',
          placeholder: 'Enter text',
        });
      });
    });
  });

  describe('value', () => {
    describe('when no text is set', () => {
      beforeEach(() => {
        createComponent({
          customField: {
            customField: {
              id: '1-text',
              fieldType: CUSTOM_FIELDS_TYPE_TEXT,
              name: 'Text custom field label',
            },
            value: null,
          },
        });
      });

      it('shows None', () => {
        expect(findValue().text()).toContain('None');
      });
    });

    describe('when invalid value is received', () => {
      beforeEach(() => {
        createComponent({
          customField: {
            customField: {
              id: '1-text',
              fieldType: CUSTOM_FIELDS_TYPE_TEXT,
              name: 'Text custom field label',
            },
            value: 5,
          },
        });
      });

      it('shows None', () => {
        expect(findValue().text()).toContain('None');
      });
    });

    describe('when text is set', () => {
      beforeEach(() => {
        createComponent();
      });

      it('shows text', () => {
        expect(findLink().exists()).toBe(false);
        expect(findText().props('text')).toContain('Sample text');
      });
    });

    describe('when link is set', () => {
      beforeEach(() => {
        createComponent({
          customField: {
            customField: {
              id: '1-text',
              fieldType: CUSTOM_FIELDS_TYPE_TEXT,
              name: 'Text custom field label',
            },
            value: 'https://gitlab.com/gitlab-org/gitlab/-/work_items/41',
          },
        });
      });

      it('shows link value', () => {
        expect(findLink().attributes('href')).toBe(
          'https://gitlab.com/gitlab-org/gitlab/-/work_items/41',
        );
      });
    });

    it('shows character limit warning', async () => {
      createComponent();

      findEditButton().vm.$emit('click');
      await nextTick();

      // Generates a string that's > 90% of the CHARACTER_LIMIT
      const longText = 'a'.repeat(1000); // CHARACTER_LIMIT is 1024
      findInput().vm.$emit('input', longText);
      await nextTick();

      expect(findFormGroup().props('description')).toBe('24 characters remaining.');
    });
  });

  describe('updating the value', () => {
    describe('when option is selected if is create flow', () => {
      beforeEach(async () => {
        createComponent({ workItemId: newWorkItemId('Issue') });
        await nextTick();
        const newValue = 'Updated text';
        await findEditButton().vm.$emit('click');
        findInput().vm.$emit('input', newValue);
        findInput().vm.$emit('blur');
        await waitForPromises();
      });

      it('does not call "workItemUpdate" mutation', () => {
        expect(mutationSuccessHandler).not.toHaveBeenCalled();
      });
    });

    describe('when updating text', () => {
      let newValue;

      beforeEach(async () => {
        createComponent();
        newValue = 'Updated text';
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
                textValue: newValue,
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
                textValue: null,
              },
            ],
          },
        });
      });
    });

    describe('when the input value is the same', () => {
      beforeEach(async () => {
        createComponent();
        findEditButton().vm.$emit('click');
        await nextTick();
        findInput().vm.$emit('input', 'Sample text');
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
        findInput().vm.$emit('input', 'New text');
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
        findInput().vm.$emit('input', 'New text');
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

  describe('when text is typed but not saved yet', () => {
    beforeEach(async () => {
      createComponentInParent();
      findEditButton().vm.$emit('click');
      await nextTick();
      findInput().vm.$emit('input', 'Typed text');
      await nextTick();
    });

    it('shows the typed text', () => {
      expect(findInput().props('value')).toBe('Typed text');
    });

    describe('and the work item updates with the same saved text', () => {
      beforeEach(async () => {
        await updateCustomFieldFromParent({ ...defaultField });
      });

      it('keeps the typed text', () => {
        expect(findInput().props('value')).toBe('Typed text');
      });
    });

    describe('and the saved text is cleared on the server', () => {
      beforeEach(async () => {
        await updateCustomFieldFromParent({ ...defaultField, value: null });
      });

      it('clears the input', () => {
        expect(findInput().props('value')).toBe(null);
      });
    });
  });
});

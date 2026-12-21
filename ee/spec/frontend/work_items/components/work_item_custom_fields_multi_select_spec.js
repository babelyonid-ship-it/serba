import Vue, { h, nextTick, reactive } from 'vue';
import { GlLink } from '@gitlab/ui';
import VueApollo from 'vue-apollo';
import { shallowMount } from '@vue/test-utils';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import waitForPromises from 'helpers/wait_for_promises';
import createMockApollo from 'helpers/mock_apollo_helper';
import WorkItemSidebarDropdownWidget from '~/work_items/components/shared/work_item_sidebar_dropdown_widget.vue';
import WorkItemCustomFieldsMultiSelect from 'ee/work_items/components/work_item_custom_fields_multi_select.vue';
import { newWorkItemId } from '~/work_items/utils';
import { CUSTOM_FIELDS_TYPE_MULTI_SELECT, CUSTOM_FIELDS_TYPE_NUMBER } from '~/work_items/constants';
import updateWorkItemCustomFieldsMutation from 'ee/work_items/graphql/update_work_item_custom_fields.mutation.graphql';
import customFieldSelectOptionsQuery from 'ee/work_items/graphql/work_item_custom_field_select_options.query.graphql';

describe('WorkItemCustomFieldsMultiSelect', () => {
  let wrapper;

  Vue.use(VueApollo);

  const defaultWorkItemType = 'Issue';
  const defaultWorkItemId = 'gid://gitlab/WorkItem/1';

  const defaultField = {
    customField: {
      id: 'gid://gitlab/Issuables::CustomField/1',
      fieldType: CUSTOM_FIELDS_TYPE_MULTI_SELECT,
      name: 'Multi select custom field label',
    },
    selectedOptions: [
      {
        id: 'gid://gitlab/Issuables::CustomFieldSelectOption/1',
        value: 'Option 1',
      },
      {
        id: 'gid://gitlab/Issuables::CustomFieldSelectOption/2',
        value: 'Option 2',
      },
    ],
  };

  const querySuccessHandler = jest.fn().mockResolvedValue({
    data: {
      customField: {
        id: '1-select',
        selectOptions: [
          {
            id: 'gid://gitlab/Issuables::CustomFieldSelectOption/1',
            value: 'Option 1',
            __typename: 'CustomFieldSelectOption',
          },
          {
            id: 'gid://gitlab/Issuables::CustomFieldSelectOption/2',
            value: 'Option 2',
            __typename: 'CustomFieldSelectOption',
          },
          {
            id: 'gid://gitlab/Issuables::CustomFieldSelectOption/3',
            value: 'Option 3',
            __typename: 'CustomFieldSelectOption',
          },
        ],
        __typename: 'CustomField',
      },
    },
  });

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

  const findComponent = () => wrapper.findComponent(WorkItemCustomFieldsMultiSelect);
  const findSidebarDropdownWidget = () => wrapper.findComponent(WorkItemSidebarDropdownWidget);
  const findSelectValues = () => wrapper.findAllComponents(GlLink);

  const mockWorkItemConfigGetter = jest.fn().mockImplementation(() => {
    return {
      isGroupWorkItemType: null,
    };
  });

  const defaultProvide = {
    issuesListPath: '/flightjs/Flight/-/issues',
    epicsListPath: '/groups/flightjs/-/epics',
    getWorkItemTypeConfiguration: mockWorkItemConfigGetter,
  };

  const createComponent = ({
    canUpdate = true,
    workItemType = defaultWorkItemType,
    customField = defaultField,
    workItemId = defaultWorkItemId,
    queryHandler = querySuccessHandler,
    mutationHandler = mutationSuccessHandler,
    provide = {},
  } = {}) => {
    wrapper = shallowMount(WorkItemCustomFieldsMultiSelect, {
      apolloProvider: createMockApollo([
        [customFieldSelectOptionsQuery, queryHandler],
        [updateWorkItemCustomFieldsMutation, mutationHandler],
      ]),
      provide: {
        ...defaultProvide,
        ...provide,
      },
      propsData: {
        canUpdate,
        customField,
        workItemType,
        workItemId,
      },
    });
  };

  let parentState;

  const createComponentInParent = ({ mutationHandler = mutationSuccessHandler } = {}) => {
    parentState = reactive({ customField: defaultField });
    wrapper = shallowMount(
      {
        render: () =>
          h(WorkItemCustomFieldsMultiSelect, {
            canUpdate: true,
            customField: parentState.customField,
            workItemType: defaultWorkItemType,
            workItemId: defaultWorkItemId,
          }),
      },
      {
        apolloProvider: createMockApollo([
          [customFieldSelectOptionsQuery, querySuccessHandler],
          [updateWorkItemCustomFieldsMutation, mutationHandler],
        ]),
        provide: defaultProvide,
        stubs: { WorkItemCustomFieldsMultiSelect: false },
      },
    );
  };

  const updateCustomFieldFromParent = async (customField) => {
    parentState.customField = customField;
    await nextTick();
  };

  describe('rendering', () => {
    it('renders if custom field exists and type is correct', async () => {
      createComponent();

      await nextTick();

      expect(findComponent().exists()).toBe(true);
      expect(findSidebarDropdownWidget().exists()).toBe(true);
    });

    it('does not render if custom field is empty', async () => {
      createComponent({ customField: {} });

      await nextTick();

      expect(findComponent().exists()).toBe(true);
      expect(findSidebarDropdownWidget().exists()).toBe(false);
    });

    it('does not render if custom field type is incorrect', async () => {
      createComponent({
        customField: {
          customField: {
            id: '1-number',
            fieldType: CUSTOM_FIELDS_TYPE_NUMBER,
            name: 'Number custom field label',
          },
          selectedOptions: {
            id: 'number',
            value: 3,
          },
        },
      });

      await nextTick();

      expect(findComponent().exists()).toBe(true);
      expect(findSidebarDropdownWidget().exists()).toBe(false);
    });
  });

  it('displays correct label', () => {
    createComponent();

    expect(findSidebarDropdownWidget().props('dropdownLabel')).toBe(
      'Multi select custom field label',
    );
  });

  describe('value', () => {
    describe('when no option is set', () => {
      beforeEach(() => {
        createComponent({
          customField: {
            customField: {
              id: '1-select',
              fieldType: CUSTOM_FIELDS_TYPE_MULTI_SELECT,
              name: 'Multi select custom field label',
            },
            selectedOptions: null,
          },
        });
      });

      it('shows None', () => {
        expect(findSidebarDropdownWidget().props().toggleDropdownText).toContain('None');
      });
    });

    describe('when invalid value is received', () => {
      beforeEach(() => {
        createComponent({
          customField: {
            customField: {
              id: '1-select',
              fieldType: CUSTOM_FIELDS_TYPE_MULTI_SELECT,
              name: 'Multi select custom field label',
            },
            selectedOptions: 'Sample text',
          },
        });
      });

      it('shows None', () => {
        expect(findSidebarDropdownWidget().props().toggleDropdownText).toContain('None');
      });
    });

    describe('when it is defined', () => {
      beforeEach(() => {
        createComponent();
      });

      it('shows option selected on render', () => {
        expect(findSelectValues().at(0).attributes('title')).toBe('Option 1');
        expect(findSelectValues().at(1).attributes('title')).toBe('Option 2');
      });
    });

    describe('when it is an issue', () => {
      beforeEach(() => {
        createComponent();
      });

      it('generates correct search path for project/issues list for each option link', () => {
        expect(findSelectValues().at(0).attributes('href')).toBe(
          '/flightjs/Flight/-/issues/?custom-field[1]=1',
        );
        expect(findSelectValues().at(1).attributes('href')).toBe(
          '/flightjs/Flight/-/issues/?custom-field[1]=2',
        );
      });
    });

    describe('when isGroupWorkItemType is true', () => {
      beforeEach(() => {
        const provide = {
          getWorkItemTypeConfiguration: jest.fn().mockReturnValue({ isGroupWorkItemType: true }),
        };
        createComponent({ workItemType: 'Epic', provide });
      });

      it('generates correct search path for group/epics list for each option link', () => {
        expect(findSelectValues().at(0).attributes('href')).toBe(
          '/groups/flightjs/-/epics/?custom-field[1]=1',
        );
        expect(findSelectValues().at(1).attributes('href')).toBe(
          '/groups/flightjs/-/epics/?custom-field[1]=2',
        );
      });
    });
  });

  describe('Dropdown options', () => {
    it('fetches options only once the dropdown is shown', async () => {
      createComponent();

      expect(querySuccessHandler).not.toHaveBeenCalled();

      await findSidebarDropdownWidget().vm.$emit('dropdown-shown');

      expect(querySuccessHandler).toHaveBeenCalled();
    });

    it('shows dropdown options on list according to their state', async () => {
      createComponent();

      findSidebarDropdownWidget().vm.$emit('dropdown-shown');
      await waitForPromises();

      expect(findSidebarDropdownWidget().props('toggleDropdownText')).toBe('Option 1, Option 2');
      expect(findSidebarDropdownWidget().props('listItems')).toEqual([
        {
          options: [
            { text: 'Option 1', value: 'gid://gitlab/Issuables::CustomFieldSelectOption/1' },
            { text: 'Option 2', value: 'gid://gitlab/Issuables::CustomFieldSelectOption/2' },
          ],
          text: 'Selected',
        },
        {
          options: [
            { text: 'Option 3', value: 'gid://gitlab/Issuables::CustomFieldSelectOption/3' },
          ],
          text: 'All',
          textSrOnly: true,
        },
      ]);
    });

    describe('when dropdown is open and no option was selected', () => {
      beforeEach(async () => {
        createComponent({
          customField: {
            customField: {
              id: '1-select',
              fieldType: CUSTOM_FIELDS_TYPE_MULTI_SELECT,
              name: 'Multi select custom field label',
            },
            selectedOptions: null,
          },
        });
        findSidebarDropdownWidget().vm.$emit('dropdown-shown');
        await waitForPromises();
      });

      it('shows "None" on value', () => {
        expect(findSidebarDropdownWidget().props('toggleDropdownText')).toBe('None');
        expect(findSidebarDropdownWidget().props('listItems')).toEqual([
          { text: 'Option 1', value: 'gid://gitlab/Issuables::CustomFieldSelectOption/1' },
          { text: 'Option 2', value: 'gid://gitlab/Issuables::CustomFieldSelectOption/2' },
          { text: 'Option 3', value: 'gid://gitlab/Issuables::CustomFieldSelectOption/3' },
        ]);
      });
    });

    describe('when fetching options fails', () => {
      beforeEach(async () => {
        const errorQueryHandler = jest.fn().mockRejectedValue(new Error('Network error'));
        createComponent({ queryHandler: errorQueryHandler });
        findSidebarDropdownWidget().vm.$emit('dropdown-shown');
        await waitForPromises();
      });

      it('shows alert error', () => {
        expect(wrapper.emitted('error')).toEqual([
          [
            'Options could not be loaded for field: Multi select custom field label. Please try again.',
          ],
        ]);
      });
    });
  });

  describe('updating the selection', () => {
    describe('when option is selected if is create flow', () => {
      beforeEach(async () => {
        createComponent({ workItemId: newWorkItemId(defaultWorkItemType) });
        await nextTick();
        findSidebarDropdownWidget().vm.$emit(
          'update-value',
          'gid://gitlab/Issuables::CustomFieldSelectOption/2',
        );
        await nextTick();
      });

      it('does not call "workItemUpdate" mutation', () => {
        expect(mutationSuccessHandler).not.toHaveBeenCalled();
      });
    });

    describe('when selecting an option', () => {
      let newSelectedIds;

      beforeEach(async () => {
        createComponent();
        await nextTick();
        newSelectedIds = [
          'gid://gitlab/Issuables::CustomFieldSelectOption/1',
          'gid://gitlab/Issuables::CustomFieldSelectOption/2',
        ];
        findSidebarDropdownWidget().vm.$emit('update-value', newSelectedIds);
      });

      it('sends mutation with correct variables', () => {
        expect(mutationSuccessHandler).toHaveBeenCalledWith({
          input: {
            id: defaultWorkItemId,
            customFieldsWidget: [
              {
                customFieldId: defaultField.customField.id,
                selectedOptionIds: newSelectedIds,
              },
            ],
          },
        });
      });
    });

    describe('when clearing the selection', () => {
      beforeEach(async () => {
        createComponent();
        await nextTick();
        findSidebarDropdownWidget().vm.$emit('update-value', []);
      });

      it('sends null', () => {
        expect(mutationSuccessHandler).toHaveBeenCalledWith({
          input: {
            id: defaultWorkItemId,
            customFieldsWidget: [
              {
                customFieldId: defaultField.customField.id,
                selectedOptionIds: [],
              },
            ],
          },
        });
      });
    });

    it('shows loading state while updating', async () => {
      const mutationHandler = jest.fn().mockImplementation(() => new Promise(() => {}));

      createComponent({ mutationHandler });
      await nextTick();

      findSidebarDropdownWidget().vm.$emit('update-value', [
        'gid://gitlab/Issuables::CustomFieldSelectOption/1',
        'gid://gitlab/Issuables::CustomFieldSelectOption/2',
      ]);
      await nextTick();

      expect(findSidebarDropdownWidget().props('updateInProgress')).toBe(true);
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
        await nextTick();
        findSidebarDropdownWidget().vm.$emit('update-value', [
          'gid://gitlab/Issuables::CustomFieldSelectOption/1',
          'gid://gitlab/Issuables::CustomFieldSelectOption/2',
        ]);
        await waitForPromises();
      });

      it('emits error event', () => {
        expect(wrapper.emitted('error')).toEqual([
          ['Something went wrong while updating the Issue. Please try again.'],
        ]);
        expect(Sentry.captureException).toHaveBeenCalled();
      });
    });

    describe('when mutation catches error', () => {
      beforeEach(async () => {
        jest.spyOn(Sentry, 'captureException');
        const errorHandler = jest.fn().mockRejectedValue(new Error());
        createComponent({ mutationHandler: errorHandler });
        await nextTick();
        findSidebarDropdownWidget().vm.$emit('update-value', [
          'gid://gitlab/Issuables::CustomFieldSelectOption/1',
          'gid://gitlab/Issuables::CustomFieldSelectOption/2',
        ]);
        await waitForPromises();
      });

      it('emits error event', () => {
        expect(wrapper.emitted('error')).toEqual([
          ['Something went wrong while updating the Issue. Please try again.'],
        ]);
        expect(Sentry.captureException).toHaveBeenCalled();
      });
    });
  });

  describe('when the work item shows saved options', () => {
    beforeEach(() => {
      createComponentInParent();
    });

    it('shows the saved option names', () => {
      expect(findSelectValues().at(0).attributes('title')).toBe('Option 1');
    });

    describe('and a saved option is renamed', () => {
      beforeEach(async () => {
        await updateCustomFieldFromParent({
          ...defaultField,
          selectedOptions: [
            { ...defaultField.selectedOptions[0], value: 'Option 1 renamed' },
            defaultField.selectedOptions[1],
          ],
        });
      });

      it('shows the new option name', () => {
        expect(findSelectValues().at(0).attributes('title')).toBe('Option 1 renamed');
      });
    });
  });

  describe('when options are picked but not saved yet', () => {
    beforeEach(async () => {
      createComponentInParent();
      findSidebarDropdownWidget().vm.$emit('dropdown-shown');
      await waitForPromises();
      findSidebarDropdownWidget().vm.$emit('update-selected', [
        'gid://gitlab/Issuables::CustomFieldSelectOption/1',
        'gid://gitlab/Issuables::CustomFieldSelectOption/3',
      ]);
      await nextTick();
    });

    it('shows the picked options', () => {
      expect(findSidebarDropdownWidget().props('toggleDropdownText')).toBe('Option 1, Option 3');
    });

    describe('and the work item updates with the same saved options', () => {
      beforeEach(async () => {
        await updateCustomFieldFromParent({
          ...defaultField,
          selectedOptions: [...defaultField.selectedOptions],
        });
      });

      it('keeps the picked options', () => {
        expect(findSidebarDropdownWidget().props('toggleDropdownText')).toBe('Option 1, Option 3');
      });
    });

    describe('and the work item updates with new saved options', () => {
      beforeEach(async () => {
        await updateCustomFieldFromParent({
          ...defaultField,
          selectedOptions: [
            { id: 'gid://gitlab/Issuables::CustomFieldSelectOption/2', value: 'Option 2' },
          ],
        });
      });

      it('shows the new saved options', () => {
        expect(findSidebarDropdownWidget().props('toggleDropdownText')).toBe('Option 2');
      });
    });
  });

  describe('when picked options fail to save', () => {
    beforeEach(async () => {
      createComponent({ mutationHandler: jest.fn().mockRejectedValue(new Error()) });
      findSidebarDropdownWidget().vm.$emit('dropdown-shown');
      await waitForPromises();
      const pickedIds = ['gid://gitlab/Issuables::CustomFieldSelectOption/3'];
      findSidebarDropdownWidget().vm.$emit('update-selected', pickedIds);
      findSidebarDropdownWidget().vm.$emit('update-value', pickedIds);
      await waitForPromises();
    });

    it('shows the saved options again', () => {
      expect(findSidebarDropdownWidget().props('toggleDropdownText')).toBe('Option 1, Option 2');
    });
  });

  describe('work item type configuration', () => {
    describe('isGroupWorkItemType check', () => {
      describe.each`
        workItemType | isGroupWorkItemType | expectedListPath
        ${'Epic'}    | ${true}             | ${'/groups/flightjs/-/epics'}
        ${'Epic'}    | ${null}             | ${'/flightjs/Flight/-/issues'}
        ${'Issue'}   | ${false}            | ${'/flightjs/Flight/-/issues'}
        ${'Issue'}   | ${null}             | ${'/flightjs/Flight/-/issues'}
      `(
        'with workItemType=$workItemType and isGroupWorkItemType=$isGroupWorkItemType',
        ({ workItemType, isGroupWorkItemType, expectedListPath }) => {
          beforeEach(() => {
            mockWorkItemConfigGetter.mockImplementation(() => {
              return { isGroupWorkItemType };
            });

            const provide = { getWorkItemTypeConfiguration: mockWorkItemConfigGetter };

            createComponent({ workItemType, provide });
          });

          it('generates the correct search path', () => {
            expect(findSelectValues().at(0).attributes('href')).toContain(expectedListPath);
          });
        },
      );
    });
  });
});

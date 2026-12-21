import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlIcon, GlFormRadio, GlCollapsibleListbox, GlButton } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import createMockApollo from 'helpers/mock_apollo_helper';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import LifecycleDetail from 'ee/groups/settings/work_items/custom_status/lifecycle_detail.vue';
import WorkItemStatusBadge from 'ee/work_items/components/shared/work_item_status_badge.vue';
import LifecycleNameForm from 'ee/groups/settings/work_items/custom_status/lifecycle_name_form.vue';
import RemoveLifecycleConfirmationModal from 'ee/groups/settings/work_items/custom_status/remove_lifecycle_confirmation_modal.vue';
import removeLifecycleMutation from 'ee/groups/settings/work_items/custom_status/graphql/remove_lifecycle.mutation.graphql';
import { mockLifecycles, removeLifecycleSuccessResponse } from '../mock_data';

Vue.use(VueApollo);

describe('LifecycleDetail', () => {
  let wrapper;
  let mockApollo;

  const mockToast = {
    show: jest.fn(),
  };

  const mockLifecycle = {
    ...mockLifecycles[0],
    workItemTypes: [
      {
        id: 'gid://gitlab/WorkItems::Type/1',
        name: 'Issue',
        iconName: 'work-item-issue',
        __typename: 'WorkItemType',
      },
      {
        id: 'gid://gitlab/WorkItems::Type/2',
        name: 'Task',
        iconName: 'work-item-task',
        __typename: 'WorkItemType',
      },
    ],
  };

  const lifecycleWithoutTypes = {
    ...mockLifecycle,
    workItemTypes: [],
  };

  const lifecycleId = getIdFromGraphQLId(mockLifecycle.id);

  const findLifecycleDetail = () => wrapper.findByTestId('lifecycle-detail');
  const findRadioSelectionSlot = () => wrapper.findByTestId(`lifecycle-${lifecycleId}-select`);
  const findWorkItemTypeIcons = () =>
    wrapper.findByTestId(`lifecycle-${lifecycleId}-usage`).findAllComponents(GlIcon);
  const findWorkItemTypeNames = () => wrapper.findAllByTestId('work-item-type-name');
  const findUsageSection = () => wrapper.findByTestId(`lifecycle-${lifecycleId}-usage`);
  const findChangeLifecycleButton = () => findUsageSection().findComponent(GlButton);
  const findChangeLifecycleListBox = () => findUsageSection().findComponent(GlCollapsibleListbox);
  const findNotUsageSection = () => wrapper.findByTestId(`lifecycle-${lifecycleId}-no-usage`);
  const findLifecycleForm = () => wrapper.findComponent(LifecycleNameForm);
  const findRemoveLifecycleButton = () =>
    wrapper.findComponentByTestId(`remove-lifecycle-${lifecycleId}`);
  const findConfirmationModal = () => wrapper.findComponent(RemoveLifecycleConfirmationModal);
  const removeLifecycleSuccessHandler = jest.fn().mockResolvedValue(removeLifecycleSuccessResponse);

  const createWrapper = (props = {}) => {
    mockApollo = createMockApollo([[removeLifecycleMutation, removeLifecycleSuccessHandler]]);

    wrapper = shallowMountExtended(LifecycleDetail, {
      apolloProvider: mockApollo,
      propsData: {
        lifecycle: mockLifecycle,
        fullPath: 'test-group',
        ...props,
      },
      mocks: {
        $toast: mockToast,
      },
      stubs: {
        GlIcon,
        GlFormRadio,
        WorkItemStatusBadge,
        LifecycleNameForm,
        RemoveLifecycleConfirmationModal,
      },
    });
  };

  describe('default rendering', () => {
    beforeEach(() => {
      createWrapper({ showUsageSection: true });
    });

    it('renders the component with correct test id and styling', () => {
      expect(findLifecycleDetail().exists()).toBe(true);
      expect(findLifecycleDetail().classes()).toEqual([
        'gl-border',
        'gl-rounded-lg',
        'gl-bg-white',
        'gl-px-4',
        'gl-pt-4',
      ]);
    });

    it('renders lifecycle form with correct props for a non-default lifecycle', () => {
      expect(findLifecycleForm().props('isLifecycleTemplate')).toBe(false);
    });

    it('displays work item types with icons and names', () => {
      expect(findWorkItemTypeIcons()).toHaveLength(mockLifecycle.workItemTypes.length);

      findWorkItemTypeIcons().wrappers.forEach((icon, index) => {
        expect(icon.props('name')).toBe(mockLifecycle.workItemTypes[index].iconName);
      });

      // Check that work item type names are displayed
      findWorkItemTypeNames().wrappers.forEach((span, index) => {
        expect(span.text()).toContain(mockLifecycle.workItemTypes[index].name);
      });
    });

    it('displays usage section for a lifecycle with work item types', () => {
      expect(findUsageSection().exists()).toBe(true);
      expect(findUsageSection().text()).toContain('Usage:');
    });

    it('shows a list box to change lifecycle for more than one work item type', () => {
      expect(findChangeLifecycleButton().exists()).toBe(false);
      expect(findChangeLifecycleListBox().exists()).toBe(true);
    });

    describe('when the lifecycle has one work item type', () => {
      beforeEach(() => {
        createWrapper({
          showUsageSection: true,
          lifecycle: {
            ...mockLifecycle,
            workItemTypes: [
              {
                id: 'gid://gitlab/WorkItems::Type/1',
                name: 'Issue',
                iconName: 'work-item-issue',
                __typename: 'WorkItemType',
              },
            ],
          },
        });
      });

      it('shows a button to change the lifecycle', () => {
        expect(findChangeLifecycleButton().exists()).toBe(true);
        expect(findChangeLifecycleListBox().exists()).toBe(false);
      });
    });

    describe('when `showNotInUseSection` is true and the lifecycle has no work item types', () => {
      beforeEach(() => {
        createWrapper({
          showNotInUseSection: true,
          lifecycle: {
            ...mockLifecycle,
            workItemTypes: [],
          },
        });
      });

      it('displays the not usage section', () => {
        expect(findNotUsageSection().exists()).toBe(true);
      });
    });

    describe('when `showNotInUseSection` is true and the lifecycle has work item types', () => {
      beforeEach(() => {
        createWrapper({ showNotInUseSection: true });
      });

      it('does not display the not in use section', () => {
        expect(findNotUsageSection().exists()).toBe(false);
      });
    });
  });

  describe('when `isLifecycleTemplate` is true', () => {
    beforeEach(() => {
      createWrapper({ isLifecycleTemplate: true });
    });

    it('renders lifecycle form with correct props for a default lifecycle', () => {
      expect(findLifecycleForm().props('isLifecycleTemplate')).toBe(true);
    });
  });

  describe('when showRadioSelection is true', () => {
    beforeEach(() => {
      createWrapper({ showRadioSelection: true });
    });

    it('shows radio selection slot instead of heading', () => {
      expect(findLifecycleForm().exists()).toBe(false);
      expect(findRadioSelectionSlot().exists()).toBe(true);
    });
  });

  describe('when lifecycle has no work item types', () => {
    beforeEach(() => {
      createWrapper({ lifecycle: lifecycleWithoutTypes });
    });

    it('does not display the usage section', () => {
      expect(findUsageSection().exists()).toBe(false);
    });
  });

  describe('remove lifecycle', () => {
    beforeEach(() => {
      createWrapper({ lifecycle: lifecycleWithoutTypes, showNotInUseSection: true });
    });

    it('shows the remove lifecycle button in not in use section', () => {
      expect(findRemoveLifecycleButton().exists()).toBe(true);
      expect(findNotUsageSection().exists()).toBe(true);
    });

    describe('when showRemoveLifecycleButton is false', () => {
      beforeEach(() => {
        createWrapper({
          lifecycle: lifecycleWithoutTypes,
          showNotInUseSection: true,
          showRemoveLifecycleButton: false,
        });
      });

      it('does not show the remove lifecycle button', () => {
        expect(findRemoveLifecycleButton().exists()).toBe(false);
      });
    });

    it('shows confirmation modal on remove button click', async () => {
      findRemoveLifecycleButton().vm.$emit('click');
      await nextTick();

      expect(findConfirmationModal().props('isVisible')).toBe(true);
      expect(findConfirmationModal().props('lifecycleName')).toBe(mockLifecycle.name);
    });

    it('hides confirmation modal on cancel', async () => {
      // First show the modal
      findRemoveLifecycleButton().vm.$emit('click');
      await nextTick();
      expect(findConfirmationModal().props('isVisible')).toBe(true);

      // Then cancel
      findConfirmationModal().vm.$emit('cancel');
      await nextTick();

      expect(findConfirmationModal().props('isVisible')).toBe(false);
    });

    describe('remove action', () => {
      beforeEach(async () => {
        createWrapper({ lifecycle: lifecycleWithoutTypes, showNotInUseSection: true });

        // Show modal and confirm deletion
        findRemoveLifecycleButton().vm.$emit('click');
        await nextTick();
        findConfirmationModal().vm.$emit('continue');
        return waitForPromises();
      });

      it('calls mutation with correct variables', () => {
        expect(removeLifecycleSuccessHandler).toHaveBeenCalledWith({
          input: {
            namespacePath: 'test-group',
            id: mockLifecycle.id,
          },
        });
      });

      it('hides the confirmation modal', () => {
        expect(findConfirmationModal().props('isVisible')).toBe(false);
      });

      it('emits deleted event', () => {
        expect(wrapper.emitted('deleted')).toHaveLength(1);
      });

      it('shows success toast message', async () => {
        await nextTick();
        expect(mockToast.show).toHaveBeenCalledWith('Lifecycle deleted.');
      });
    });
  });
});

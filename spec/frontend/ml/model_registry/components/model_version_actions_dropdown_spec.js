import { mount } from '@vue/test-utils';
import ModelVersionActionsDropdown from '~/ml/model_registry/components/model_version_actions_dropdown.vue';
import DeleteModelVersionDisclosureDropdownItem from '~/ml/model_registry/components/delete_model_version_disclosure_dropdown_item.vue';

describe('ml/model_registry/components/model_version_actions_dropdown', () => {
  let wrapper;

  const createWrapper = (options = {}) => {
    wrapper = mount(ModelVersionActionsDropdown, {
      provide: {
        canWriteModelRegistry: true,
      },
      propsData: {
        modelVersion: {
          version: '1.0.0',
          id: 1,
        },
      },
      ...options,
    });
  };

  const findDeleteModelVersionItem = () =>
    wrapper.findComponent(DeleteModelVersionDisclosureDropdownItem);

  describe('when canWriteModelRegistry is true', () => {
    beforeEach(() => {
      createWrapper();
    });

    it('renders delete model version item', () => {
      expect(findDeleteModelVersionItem().exists()).toBe(true);
    });
  });

  describe('when canWriteModelRegistry is false', () => {
    beforeEach(() => {
      createWrapper({
        provide: {
          canWriteModelRegistry: false,
        },
      });
    });

    it('does not render delete model version item', () => {
      expect(findDeleteModelVersionItem().exists()).toBe(false);
    });
  });

  describe('when delete button is clicked', () => {
    beforeEach(() => {
      createWrapper();

      findDeleteModelVersionItem().vm.$emit('delete-model-version');
    });

    it('emits delete-model-version event', () => {
      expect(wrapper.emitted('delete-model-version')).toHaveLength(1);
    });
  });
});

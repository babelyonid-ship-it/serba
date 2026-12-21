import ModelCreate from '~/ml/model_registry/components/model_create.vue';
import NewMlModel from '~/ml/model_registry/apps/new_ml_model.vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';

describe('ml/model_registry/apps/new_ml_model.vue', () => {
  let wrapper;

  const mountComponent = (canWriteModelRegistry) => {
    wrapper = shallowMountExtended(NewMlModel, {
      propsData: {
        indexModelsPath: 'some/project/models',
        projectPath: 'project/path',
        maxAllowedFileSize: 1000,
        markdownPreviewPath: 'markdown/preview/path',
        canWriteModelRegistry,
      },
    });
  };

  const findModelCreate = () => wrapper.findComponent(ModelCreate);

  describe('when user has no permission', () => {
    beforeEach(() => {
      mountComponent(false);
    });

    it('does not render the model create component', () => {
      expect(findModelCreate().exists()).toBe(false);
    });
  });

  describe('when user has permission', () => {
    beforeEach(() => {
      mountComponent(true);
    });

    it('renders the model create component', () => {
      expect(findModelCreate().exists()).toBe(true);
    });
  });
});

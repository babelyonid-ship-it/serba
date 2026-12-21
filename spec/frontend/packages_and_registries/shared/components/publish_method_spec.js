import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import PublishMethod from '~/packages_and_registries/shared/components/publish_method.vue';
import { packageList } from 'jest/packages_and_registries/infrastructure_registry/components/mock_data';

describe('publish_method', () => {
  let wrapper;

  const [packageWithoutPipeline, packageWithPipeline] = packageList;

  const findPipelineRef = () => wrapper.findByTestId('pipeline-ref');
  const findPipelineSha = () => wrapper.findByTestId('pipeline-sha');
  const findManualPublish = () => wrapper.findByTestId('manually-published');

  const mountComponent = (packageEntity = {}, isGroup = false) => {
    wrapper = shallowMountExtended(PublishMethod, {
      propsData: {
        packageEntity,
        isGroup,
      },
    });
  };

  it('renders', () => {
    mountComponent(packageWithPipeline);
    expect(wrapper.element).toMatchSnapshot();
  });

  describe('pipeline information', () => {
    describe('when package has pipeline info', () => {
      beforeEach(() => {
        mountComponent(packageWithPipeline);
      });

      it('displays branch and commit', () => {
        expect(findPipelineRef().exists()).toBe(true);
        expect(findPipelineSha().exists()).toBe(true);
      });
    });

    describe('when package has no pipeline info', () => {
      beforeEach(() => {
        mountComponent(packageWithoutPipeline);
      });

      it('does not show any pipeline details', () => {
        expect(findPipelineRef().exists()).toBe(false);
        expect(findPipelineSha().exists()).toBe(false);
        expect(findManualPublish().exists()).toBe(true);
        expect(findManualPublish().text()).toBe('Manually published');
      });
    });
  });
});

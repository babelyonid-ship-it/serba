import { GlButton, GlDisclosureDropdown } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import RunPipelineButton from '~/ci/common/run_pipeline_button.vue';

describe('RunPipelineButton', () => {
  let wrapper;

  const defaultProps = {
    mergeRequestId: 123,
  };

  const defaultProvide = {
    newPipelinePath: '/project/-/pipelines/new',
  };

  const createComponent = ({ props = {} } = {}) => {
    wrapper = shallowMount(RunPipelineButton, {
      propsData: {
        ...defaultProps,
        ...props,
      },
      provide: {
        ...defaultProvide,
      },
    });
  };

  const findButton = () => wrapper.findComponent(GlButton);
  const findDropdown = () => wrapper.findComponent(GlDisclosureDropdown);

  describe('run pipeline button', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders the button', () => {
      expect(findButton().text()).toBe('Run pipeline');
    });

    describe('when clicked', () => {
      beforeEach(() => {
        findButton().vm.$emit('click');
      });

      it('emits run-pipeline', () => {
        expect(wrapper.emitted('run-pipeline')).toHaveLength(1);
      });
    });
  });

  describe('when isLoading is true', () => {
    beforeEach(() => {
      createComponent({ props: { isLoading: true } });
    });

    it('shows loading state', () => {
      expect(findButton().props('loading')).toBe(true);
    });
  });

  describe('dropdown', () => {
    it('renders the dropdown with correct URL', () => {
      createComponent();
      const items = findDropdown().props('items');

      expect(items[0].href).toBe('/project/-/pipelines/new?merge_request_iid=123');
    });

    describe('when mergeRequestId is not provided', () => {
      beforeEach(() => {
        createComponent({
          props: { mergeRequestId: null },
        });
      });

      it('does not render the dropdown', () => {
        expect(findDropdown().exists()).toBe(false);
      });
    });
  });
});

import { shallowMount } from '@vue/test-utils';
import { extendedWrapper } from 'helpers/vue_test_utils_helper';
import ExperimentComponent from '~/experimentation/components/gitlab_experiment.vue';

const defaultProps = { name: 'experiment_name' };
const defaultSlots = {
  candidate: `<p>Candidate</p>`,
  control: `<p>Control</p>`,
};

describe('ExperimentComponent', () => {
  let wrapper;

  const createComponent = (propsData = defaultProps, slots = defaultSlots) => {
    wrapper = extendedWrapper(shallowMount(ExperimentComponent, { propsData, slots }));
  };

  const mockVariant = (expectedVariant) => {
    window.gl = { experiments: { experiment_name: { variant: expectedVariant } } };
  };

  describe('when variant and experiment is set', () => {
    describe('when control is the active variant', () => {
      beforeEach(() => {
        mockVariant('control');

        createComponent();
      });

      it('renders control', () => {
        expect(wrapper.text()).toBe('Control');
      });
    });

    describe('when candidate is the active variant', () => {
      beforeEach(() => {
        mockVariant('candidate');

        createComponent();
      });

      it('renders candidate', () => {
        expect(wrapper.text()).toBe('Candidate');
      });
    });
  });

  describe('when variant or experiment is not set', () => {
    describe('when no variant is defined', () => {
      beforeEach(() => {
        mockVariant(undefined);

        createComponent();
      });

      it('renders the control slot', () => {
        expect(wrapper.text()).toBe('Control');
      });
    });

    describe('when behavior is not set for variant', () => {
      beforeEach(() => {
        mockVariant('non-existing-variant');

        createComponent(defaultProps, { control: `<p>First</p>`, other: `<p>Other</p>` });
      });

      it('renders nothing', () => {
        expect(wrapper.text()).toBe('');
      });
    });

    describe('when there are no slots', () => {
      beforeEach(() => {
        mockVariant('control');

        createComponent(defaultProps, {});
      });

      it('renders nothing', () => {
        expect(wrapper.text()).toBe('');
      });
    });
  });
});

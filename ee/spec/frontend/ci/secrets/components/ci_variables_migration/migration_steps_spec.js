import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import MigrationSteps from 'ee/ci/secrets/components/ci_variables_migration/migration_steps.vue';

describe('MigrationSteps', () => {
  let wrapper;

  const createComponent = (currentStep) => {
    wrapper = shallowMountExtended(MigrationSteps, { propsData: { currentStep } });
  };

  it.each([1, 2, 3])('marks only step %i as the current step', (currentStep) => {
    createComponent(currentStep);

    const steps = wrapper.findAll('li');

    expect(steps.wrappers.map((step) => step.attributes('aria-current'))).toEqual(
      [1, 2, 3].map((step) => (step === currentStep ? 'step' : undefined)),
    );
    expect(wrapper.find('ol').attributes('aria-label')).toBe(`Step ${currentStep} of 3`);
  });

  it('names the three steps', () => {
    createComponent(1);

    expect(wrapper.findAll('li').wrappers.map((step) => step.text())).toEqual([
      '1 Select variables',
      '2 Review',
      '3 Create secrets',
    ]);
  });
});

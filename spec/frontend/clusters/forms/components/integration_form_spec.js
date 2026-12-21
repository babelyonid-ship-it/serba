import { GlToggle, GlButton } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import IntegrationForm from '~/clusters/forms/components/integration_form.vue';

describe('ClusterIntegrationForm', () => {
  let wrapper;

  const defaultFormValues = {
    enabled: true,
    editable: true,
    environmentScope: '*',
    baseDomain: 'testDomain',
  };

  const createWrapper = (formValues = defaultFormValues) => {
    wrapper = shallowMount(IntegrationForm, {
      provide: {
        ...formValues,
        autoDevopsHelpPath: 'topics/autodevops/_index',
        externalEndpointHelpPath: 'user/project/clusters/_index.md#base-domain',
      },
    });
  };

  const findSubmitButton = () => wrapper.findComponent(GlButton);
  const findGlToggle = () => wrapper.findComponent(GlToggle);
  const findClusterEnvironmentScopeInput = () =>
    wrapper.findComponent('[id="cluster_environment_scope"]');

  describe('rendering', () => {
    beforeEach(() => createWrapper());

    it('enables toggle if editable is true', () => {
      expect(findGlToggle().props()).toMatchObject({
        disabled: false,
        label: IntegrationForm.i18n.toggleLabel,
      });
    });

    it('sets the envScope to default', () => {
      expect(findClusterEnvironmentScopeInput().attributes('value')).toBe(
        defaultFormValues.environmentScope,
      );
    });

    it('sets the baseDomain to default', () => {
      expect(wrapper.find('[id="cluster_base_domain"]').attributes('value')).toBe('testDomain');
    });

    describe('when editable is false', () => {
      beforeEach(() => {
        createWrapper({ ...defaultFormValues, editable: false });
      });

      it('disables toggle if editable is false', () => {
        expect(findGlToggle().props('disabled')).toBe(true);
      });

      it('does not render the save button', () => {
        expect(findSubmitButton().exists()).toBe(false);
      });
    });
  });

  describe.each(['testDomain', undefined])('with baseDomain %p', (baseDomain) => {
    beforeEach(() => createWrapper({ ...defaultFormValues, baseDomain }));

    it('disables the submit button on mount', () => {
      expect(findSubmitButton().props('disabled')).toBe(true);
    });
  });

  describe('reactivity', () => {
    beforeEach(() => createWrapper());

    it('enables the submit button on changing toggle to different value', async () => {
      await findGlToggle().vm.$emit('change', false);
      expect(findSubmitButton().props('disabled')).toBe(false);
    });

    it('enables the submit button on changing input values', async () => {
      await findClusterEnvironmentScopeInput().vm.$emit(
        'input',
        `${defaultFormValues.environmentScope}1`,
      );
      expect(findSubmitButton().props('disabled')).toBe(false);
    });
  });
});

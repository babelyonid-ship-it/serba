import { GlModal, GlSprintf, GlAlert } from '@gitlab/ui';

import { nextTick } from 'vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import Component from '~/feature_flags/components/configure_feature_flags_modal.vue';

describe('Configure Feature Flags Modal', () => {
  const mockEvent = { preventDefault: jest.fn() };
  const provide = {
    projectName: 'fakeProjectName',
    featureFlagsHelpPagePath: '/help/path',
    featureFlagsClientLibrariesHelpPagePath: '/help/path/#flags',
    featureFlagsClientExampleHelpPagePath: '/feature-flags#clientexample',
    unleashApiUrl: '/api/url',
  };

  const propsData = {
    instanceId: 'instance-id-token',
    isRotating: false,
    hasRotateError: false,
    canUserRotateToken: true,
  };

  let wrapper;
  const factory = (props = {}, { mountFn = shallowMountExtended, ...options } = {}) => {
    wrapper = mountFn(Component, {
      provide,
      stubs: { GlSprintf },
      propsData: {
        ...propsData,
        ...props,
      },
      ...options,
    });
  };

  const findGlModal = () => wrapper.findComponent(GlModal);
  const findPrimaryAction = () => findGlModal().props('actionPrimary');
  const findSecondaryAction = () => findGlModal().props('actionSecondary');
  const findProjectNameInput = () => wrapper.findComponent('#project_name_verification');
  const findDangerGlAlert = () =>
    wrapper.findAllComponents(GlAlert).filter((c) => c.props('variant') === 'danger');

  describe('idle', () => {
    beforeEach(factory);

    it('has Primary and Secondary actions', () => {
      expect(findPrimaryAction().text).toBe('Close');
      expect(findSecondaryAction().text).toBe('Regenerate instance ID');
    });

    it('disables the Regenerate instance ID action by default', () => {
      const { disabled } = findSecondaryAction().attributes;
      expect(disabled).toBe(true);
    });

    describe('when clicking the Regenerate instance ID action', () => {
      beforeEach(async () => {
        findGlModal().vm.$emit('secondary', mockEvent);
        await nextTick();
      });

      it('emits a `token` event', () => {
        expect(wrapper.emitted('token')).toEqual([[]]);
        expect(mockEvent.preventDefault).toHaveBeenCalled();
      });
    });

    it('clears the project name input after generating the token', async () => {
      findProjectNameInput().vm.$emit('input', provide.projectName);
      findGlModal().vm.$emit('primary', mockEvent);
      await nextTick();
      expect(findProjectNameInput().attributes('value')).toBe('');
    });

    it('provides an input for filling the project name', () => {
      expect(findProjectNameInput().exists()).toBe(true);
      expect(findProjectNameInput().attributes('value')).toBe('');
    });

    it('displays a help text', () => {
      const help = wrapper.find('p');
      expect(help.text()).toMatch(/More Information/);
    });

    it('has links to the documentation', () => {
      expect(wrapper.find('[data-testid="help-link"]').attributes('href')).toBe(
        provide.featureFlagsHelpPagePath,
      );
      expect(wrapper.find('[data-testid="help-client-link"]').attributes('href')).toBe(
        provide.featureFlagsClientLibrariesHelpPagePath,
      );
    });

    it('displays one and only one danger alert', () => {
      const dangerGlAlert = findDangerGlAlert();
      expect(dangerGlAlert).toHaveLength(1);
      expect(dangerGlAlert.at(0).text()).toMatch(/Regenerating the instance ID/);
    });

    it('displays a message asking to fill the project name', () => {
      expect(wrapper.find('[data-testid="prevent-accident-text"]').text()).toMatch(
        provide.projectName,
      );
    });

    it('displays the api URL in an input box', () => {
      const input = wrapper.find('#api-url');
      expect(input.attributes('value')).toBe('/api/url');
    });

    it('displays the instance ID in an input box', () => {
      const input = wrapper.find('#instance_id');
      expect(input.attributes('value')).toBe('instance-id-token');
    });
  });

  describe('verified', () => {
    beforeEach(factory);

    it('enables the secondary action', async () => {
      findProjectNameInput().vm.$emit('input', provide.projectName);
      await nextTick();
      const { disabled } = findSecondaryAction().attributes;
      expect(disabled).toBe(false);
    });
  });

  describe('cannot rotate token', () => {
    beforeEach(factory.bind(null, { canUserRotateToken: false }));

    it('does not display the Regenerate instance ID action', () => {
      expect(findSecondaryAction()).toBe(null);
    });

    it('does not display regenerating instance ID', () => {
      expect(findDangerGlAlert().exists()).toBe(false);
    });

    it('does not render the project name input', () => {
      expect(findProjectNameInput().exists()).toBe(false);
    });
  });

  describe('has rotate error', () => {
    beforeEach(() => {
      factory({ hasRotateError: true });
    });

    it('displays an error', () => {
      expect(wrapper.findByTestId('rotate-error').exists()).toBe(true);
      expect(wrapper.find('[name="warning"]').exists()).toBe(true);
    });
  });

  describe('is rotating', () => {
    beforeEach(factory.bind(null, { isRotating: true }));

    it('disables the project name input', () => {
      expect(findProjectNameInput().attributes('disabled')).toBeDefined();
    });
  });
});

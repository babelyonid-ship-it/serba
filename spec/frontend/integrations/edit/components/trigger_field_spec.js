import Vue, { nextTick } from 'vue';
import { PiniaVuePlugin } from 'pinia';
import { createTestingPinia } from '@pinia/testing';
import { shallowMount } from '@vue/test-utils';
import { GlFormCheckbox, GlFormInput } from '@gitlab/ui';

import TriggerField from '~/integrations/edit/components/trigger_field.vue';
import { integrationTriggerEventTitles } from '~/integrations/constants';
import { useIntegrationForm } from '~/integrations/edit/store';

Vue.use(PiniaVuePlugin);

describe('TriggerField', () => {
  let wrapper;

  const defaultProps = {
    event: { name: 'push_events' },
    type: 'gitlab_slack_application',
  };
  const mockField = { name: 'push_channel' };

  const createComponent = ({ props = {}, isInheriting = false } = {}) => {
    const pinia = createTestingPinia({ stubActions: false });
    const store = useIntegrationForm();
    Object.assign(store, {
      defaultState: isInheriting ? {} : null,
      override: !isInheriting,
    });

    wrapper = shallowMount(TriggerField, {
      propsData: { ...defaultProps, ...props },
      global: { plugins: [pinia] },
    });
  };

  const findGlFormCheckbox = () => wrapper.findComponent(GlFormCheckbox);
  const findGlFormInput = () => wrapper.findComponent(GlFormInput);
  const findHiddenInput = () => wrapper.find('input[type="hidden"]');

  describe('template', () => {
    it('renders enabled GlFormCheckbox', () => {
      createComponent();

      expect(findGlFormCheckbox().attributes('disabled')).toBeUndefined();
    });

    describe('when isInheriting is true', () => {
      beforeEach(() => {
        createComponent({ isInheriting: true });
      });

      it('renders disabled GlFormCheckbox', () => {
        expect(findGlFormCheckbox().attributes('disabled')).toBeDefined();
      });
    });

    it('renders correct title', () => {
      createComponent();

      expect(findGlFormCheckbox().text()).toMatchInterpolatedText(
        integrationTriggerEventTitles[defaultProps.event.name],
      );
    });

    describe('with the merge request event', () => {
      beforeEach(() => {
        createComponent({ props: { event: { name: 'merge_requests_events' } } });
      });

      it('renders the merge request title', () => {
        expect(findGlFormCheckbox().text()).toBe(
          'A merge request is created, merged, approved, closed, or reopened',
        );
      });
    });

    it('sets default value for hidden input', () => {
      createComponent();

      expect(findHiddenInput().attributes('value')).toBe('false');
    });

    it('renders hidden GlFormInput', () => {
      createComponent({
        props: {
          event: { name: 'push_events', field: mockField },
        },
      });

      expect(findGlFormInput().exists()).toBe(true);
      expect(findGlFormInput().isVisible()).toBe(false);
    });

    describe('checkbox is selected', () => {
      it('renders visible GlFormInput', async () => {
        createComponent({
          props: {
            event: { name: 'push_events', field: mockField },
          },
        });

        await findGlFormCheckbox().vm.$emit('input', true);

        expect(findGlFormInput().exists()).toBe(true);
        expect(findGlFormInput().isVisible()).toBe(true);
      });
    });

    it('toggles value of hidden input on checkbox input', async () => {
      createComponent({
        props: { event: { name: 'push_events', value: true } },
      });
      await nextTick;

      expect(findHiddenInput().attributes('value')).toBe('true');

      await findGlFormCheckbox().vm.$emit('input', false);

      expect(findHiddenInput().attributes('value')).toBe('false');
    });
  });
});

import { nextTick } from 'vue';
import { GlFormCheckbox, GlLink } from '@gitlab/ui';
import WebhookFormTriggerItem from '~/webhooks/components/webhook_form_trigger_item.vue';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';

describe('WebhookFormTriggerItem', () => {
  let wrapper;

  const label = 'Enable me';
  const helpText = 'Helpful text';
  const helpLinkPath = 'docs/help';
  const helpLinkText = 'Learn more';

  const createComponent = (mountFn = shallowMountExtended, { props } = {}) => {
    wrapper = mountFn(WebhookFormTriggerItem, {
      propsData: {
        triggerName: 'custom-trigger',
        inputName: 'custom_trigger',
        label,
        ...props,
      },
    });
  };

  const findTriggerCheckbox = () => wrapper.findComponent(GlFormCheckbox);
  const findHelpText = () => wrapper.find('.help-text');
  const findHelpLink = () => wrapper.findComponent(GlLink);

  describe('by default', () => {
    beforeEach(() => {
      createComponent();
    });
    it('displays the correct trigger text', () => {
      expect(wrapper.text()).toBe(label);
    });

    it('excludes help subtext if none is passed', () => {
      expect(findHelpText().exists()).toBe(false);
    });
  });

  describe('when help text is passed', () => {
    beforeEach(() => {
      createComponent(mountExtended, { props: { helpText } });
    });

    it('includes help subtext', () => {
      expect(findHelpText().text()).toBe(helpText);
    });
  });

  describe('help link', () => {
    describe('when both link text and link path are passed', () => {
      let link;

      beforeEach(() => {
        createComponent(mountExtended, { props: { helpText, helpLinkText, helpLinkPath } });

        link = findHelpLink();
      });

      it('includes link to docs', () => {
        expect(link.text()).toBe(helpLinkText);
        expect(link.attributes('href')).toContain(helpLinkPath);
      });
    });

    describe('when missing link text', () => {
      beforeEach(() => {
        createComponent(mountExtended, { props: { helpText, helpLinkPath } });
      });

      it('does not render link', () => {
        expect(findHelpLink().exists()).toBe(false);
      });
    });

    describe('when missing link path', () => {
      beforeEach(() => {
        createComponent(mountExtended, { props: { helpText, helpLinkText } });
      });

      it('does not render link', () => {
        expect(findHelpLink().exists()).toBe(false);
      });
    });
  });

  describe('when checkbox is checked and unchecked', () => {
    beforeEach(async () => {
      createComponent();
      const checkbox = findTriggerCheckbox();

      await checkbox.vm.$emit('input', true);
      await nextTick();

      await checkbox.vm.$emit('input', false);
    });

    it('correctly sends value', () => {
      expect(wrapper.emitted('input')).toEqual([[true], [false]]);
    });
  });

  describe('when the checkbox is checked', () => {
    beforeEach(() => {
      createComponent(mountExtended, { props: { value: true } });
    });

    it('sets the hidden input value to 1', () => {
      expect(wrapper.find('input[type="hidden"]').attributes('value')).toBe('1');
    });
  });

  describe('when the checkbox is unchecked', () => {
    let hiddenInput;

    beforeEach(async () => {
      createComponent(mountExtended, { props: { value: true } });
      hiddenInput = wrapper.find('input[type="hidden"]');

      wrapper.setProps({ value: false });
      await nextTick();
    });

    it('hidden input correctly changes', () => {
      expect(hiddenInput.attributes('value')).toBe('0');
    });
  });
});

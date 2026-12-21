import { nextTick } from 'vue';
import { GlAlert, GlFormSelect } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import ClaudeConfigurationForm from 'ee/ai/integrations/components/claude_configuration_form.vue';

const CANCEL_PATH = '/groups/my-group/-/automate/integrations';

describe('ClaudeConfigurationForm', () => {
  let wrapper;

  const createComponent = ({ props = {}, ...options } = {}) => {
    wrapper = mountExtended(ClaudeConfigurationForm, {
      propsData: { submitText: 'Enable Claude', cancelPath: CANCEL_PATH, ...props },
      ...options,
    });
  };

  const findSelect = () => wrapper.findComponent(GlFormSelect);
  const findError = () => wrapper.findComponent(GlAlert);
  const findSubmitButton = () => wrapper.findComponentByTestId('claude-configuration-submit');
  const findCancelButton = () => wrapper.findComponentByTestId('claude-configuration-cancel');
  const findNativeSelect = () => wrapper.find('select');
  const submit = () => wrapper.find('form').trigger('submit');

  describe('by default', () => {
    beforeEach(() => {
      createComponent();
    });

    it('says who can use Claude, without a control to change it', () => {
      const users = wrapper.findByTestId('claude-configuration-users');

      expect(users.find('h2').text()).toBe('Who can use Claude');
      expect(users.text()).toContain(
        "Every member of this group can use Claude once it's enabled. You can disable access for individual members later on the Claude page, under Member access.",
      );
      expect(users.findComponent(GlFormSelect).exists()).toBe(false);
    });

    it('asks what Claude can access', () => {
      const access = wrapper.findByTestId('claude-configuration-access');

      expect(access.find('h2').text()).toBe('What can Claude access');
      expect(access.text()).toContain('Limit where Claude can read and act.');
    });

    it('labels the boundary select', () => {
      expect(wrapper.find(`label[for="${findNativeSelect().attributes('id')}"]`).text()).toBe(
        'Boundary',
      );
    });

    it('starts on all groups and projects', () => {
      expect(findNativeSelect().element.value).toBe('ALL');
    });

    it('offers the three boundaries, with the two that need a picker disabled', () => {
      expect(findSelect().props('options')).toEqual([
        { value: 'ALL', text: 'All groups and projects', disabled: false },
        {
          value: 'ALLOW',
          text: 'Allow only selected groups and projects',
          disabled: true,
        },
        {
          value: 'DENY',
          text: 'Always deny selected groups and projects',
          disabled: true,
        },
      ]);
    });

    it('submits with the given text and cancels to the given path', () => {
      expect(findSubmitButton().text()).toBe('Enable Claude');
      expect(findSubmitButton().attributes('type')).toBe('submit');
      expect(findSubmitButton().props()).toMatchObject({ variant: 'confirm', loading: false });
      expect(findCancelButton().text()).toBe('Cancel');
      expect(findCancelButton().attributes('href')).toBe(CANCEL_PATH);
    });

    it('can be used: nothing is disabled and no error shows', () => {
      expect(findNativeSelect().element.disabled).toBe(false);
      expect(findCancelButton().props('disabled')).toBe(false);
      expect(findError().exists()).toBe(false);
    });

    it('emits the chosen boundary on submit', async () => {
      await submit();

      expect(wrapper.emitted('submit')).toEqual([[{ boundary: 'ALL' }]]);
    });
  });

  describe('while it is submitting', () => {
    beforeEach(() => {
      createComponent({ props: { isSubmitting: true } });
    });

    it('shows the submit button as loading', () => {
      expect(findSubmitButton().props('loading')).toBe(true);
    });

    it('disables the select and the cancel button', () => {
      expect(findNativeSelect().element.disabled).toBe(true);
      expect(findCancelButton().props('disabled')).toBe(true);
    });
  });

  describe('when it is given an error', () => {
    beforeEach(() => {
      createComponent({ props: { errorMessage: 'Could not enable Claude. Try again.' } });
    });

    it('shows it above the buttons, and it cannot be dismissed', () => {
      expect(findError().text()).toBe('Could not enable Claude. Try again.');
      expect(findError().props()).toMatchObject({ variant: 'danger', dismissible: false });
      expect(findError().element.compareDocumentPosition(findSubmitButton().element)).toBe(
        Node.DOCUMENT_POSITION_FOLLOWING,
      );
    });
  });

  describe('when an error arrives after a failed attempt', () => {
    beforeEach(async () => {
      createComponent({ attachTo: document.body });
      await wrapper.setProps({ errorMessage: 'Could not enable Claude. Try again.' });
      await nextTick();
    });

    it('moves focus to the error', () => {
      expect(document.activeElement).toBe(findError().element);
    });
  });

  describe('the rendered options', () => {
    beforeEach(() => {
      createComponent();
    });

    it('cannot be chosen if they need a picker', () => {
      expect(
        wrapper
          .findAll('option')
          .wrappers.map((option) => [option.text(), option.element.disabled]),
      ).toEqual([
        ['All groups and projects', false],
        ['Allow only selected groups and projects', true],
        ['Always deny selected groups and projects', true],
      ]);
    });
  });
});

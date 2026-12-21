import { shallowMount } from '@vue/test-utils';
import { GlFormGroup, GlFormCheckbox } from '@gitlab/ui';
import DuoAgentPlatformSettingsForm from 'ee/ai/settings/components/duo_agent_platform_settings_form.vue';

describe('DuoAgentPlatformSettingsForm', () => {
  let wrapper;

  const createComponent = ({ props = {}, slots = {}, provide = {} } = {}) => {
    wrapper = shallowMount(DuoAgentPlatformSettingsForm, {
      propsData: {
        enabled: true,
        ...props,
      },
      provide: {
        showDuoAgentPlatformEnablementSetting: true,
        ...provide,
      },
      slots,
      stubs: {
        GlFormCheckbox,
        GlFormGroup,
      },
    });
  };

  const findFormGroup = () => wrapper.findComponent(GlFormGroup);
  const findFormCheckbox = () => wrapper.findComponent(GlFormCheckbox);
  const findChildSettingsContainer = () =>
    wrapper.find('[data-testid="dap-child-settings-disabled-message"]');

  beforeEach(() => {
    createComponent();
  });

  describe('form group visibility', () => {
    describe('when showDuoAgentPlatformEnablementSetting is true', () => {
      beforeEach(() => {
        createComponent({
          provide: {
            showDuoAgentPlatformEnablementSetting: true,
          },
        });
      });

      it('renders the form group', () => {
        expect(findFormGroup().exists()).toBe(true);
      });
    });

    describe('when showDuoAgentPlatformEnablementSetting is false', () => {
      beforeEach(() => {
        createComponent({
          provide: {
            showDuoAgentPlatformEnablementSetting: false,
          },
        });
      });

      it('does not render the form group', () => {
        expect(findFormGroup().exists()).toBe(false);
      });
    });
  });

  it('renders the form group with label', () => {
    expect(findFormGroup().text()).toContain('GitLab Duo Agent Platform');
  });

  it('renders the checkbox with correct label', () => {
    expect(findFormCheckbox().exists()).toBe(true);
    expect(findFormCheckbox().text()).toContain(
      'Turn on GitLab Duo Agentic Chat, agents, and flows',
    );
  });

  describe('checkbox behavior', () => {
    describe('when enabled prop is true', () => {
      beforeEach(() => {
        createComponent({
          props: {
            enabled: true,
          },
        });
      });

      it('is checked', () => {
        expect(findFormCheckbox().props('checked')).toBe(true);
      });
    });

    describe('when enabled prop is false', () => {
      beforeEach(() => {
        createComponent({
          props: {
            enabled: false,
          },
        });
      });

      it('is unchecked', () => {
        expect(findFormCheckbox().props('checked')).toBe(false);
      });
    });

    describe('when checkbox is checked', () => {
      beforeEach(() => {
        createComponent({
          props: {
            enabled: false,
          },
        });
      });

      it('emits selected event with true', async () => {
        await findFormCheckbox().vm.$emit('input', true);

        expect(wrapper.emitted('selected')).toHaveLength(1);
        expect(wrapper.emitted('selected')[0]).toEqual([true]);
      });
    });

    describe('when checkbox is unchecked', () => {
      beforeEach(() => {
        createComponent({
          props: {
            enabled: true,
          },
        });
      });

      it('emits selected event with false', async () => {
        await findFormCheckbox().vm.$emit('input', false);

        expect(wrapper.emitted('selected')).toHaveLength(1);
        expect(wrapper.emitted('selected')[0]).toEqual([false]);
      });
    });
  });

  describe('child settings disabled banner', () => {
    describe('when showDuoAgentPlatformEnablementSetting is true', () => {
      describe('when enabled and not disabledCheckbox', () => {
        beforeEach(() => {
          createComponent({ props: { enabled: true, disabledCheckbox: false } });
        });

        it('does not show banner', () => {
          expect(findChildSettingsContainer().exists()).toBe(false);
        });
      });

      describe('when DAP is turned off', () => {
        beforeEach(() => {
          createComponent({ props: { enabled: false, disabledCheckbox: false } });
        });

        it('shows banner', () => {
          expect(findChildSettingsContainer().exists()).toBe(true);
          expect(findChildSettingsContainer().text()).toContain(
            'These settings are disabled because GitLab Duo Agent Platform is turned off.',
          );
        });
      });

      describe('when disabledCheckbox is true (outer form already shows it)', () => {
        beforeEach(() => {
          createComponent({ props: { enabled: false, disabledCheckbox: true } });
        });

        it('does not show banner', () => {
          expect(findChildSettingsContainer().exists()).toBe(false);
        });
      });
    });

    describe('when showDuoAgentPlatformEnablementSetting is false', () => {
      beforeEach(() => {
        createComponent({
          props: { enabled: false, disabledCheckbox: false },
          provide: { showDuoAgentPlatformEnablementSetting: false },
        });
      });

      it('never shows banner, even with DAP disabled', () => {
        expect(findChildSettingsContainer().exists()).toBe(false);
      });
    });
  });

  describe('disabled state', () => {
    describe('when disabledCheckbox prop is true', () => {
      beforeEach(() => {
        createComponent({ props: { disabledCheckbox: true } });
      });

      it('disables the checkbox', () => {
        expect(findFormCheckbox().props('disabled')).toBe(true);
      });

      it('does not show lock icon button', () => {
        expect(wrapper.find('button[type="button"]').exists()).toBe(false);
      });
    });

    describe('when disabledCheckbox prop is false', () => {
      beforeEach(() => {
        createComponent({ props: { disabledCheckbox: false } });
      });

      it('does not disable the checkbox', () => {
        expect(findFormCheckbox().props('disabled')).toBe(false);
      });
    });
  });
});

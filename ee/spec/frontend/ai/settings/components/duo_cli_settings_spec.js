import { shallowMount } from '@vue/test-utils';
import { GlFormCheckbox, GlFormGroup } from '@gitlab/ui';
import DuoCliSettings from 'ee/ai/settings/components/duo_cli_settings.vue';

describe('DuoCliSettings', () => {
  let wrapper;

  const createComponent = ({ props = {} } = {}) => {
    wrapper = shallowMount(DuoCliSettings, {
      propsData: {
        duoCliEnabled: true,
        ...props,
      },
      stubs: {
        GlFormCheckbox,
        GlFormGroup,
      },
    });
  };

  const findFormGroup = () => wrapper.findComponent(GlFormGroup);
  const findCheckbox = () => wrapper.findComponent(GlFormCheckbox);

  beforeEach(() => {
    createComponent();
  });

  it('renders the form group with the correct label', () => {
    expect(findFormGroup().exists()).toBe(true);
    expect(findFormGroup().text()).toContain('GitLab Duo CLI access');
  });

  it('renders the checkbox with the correct label', () => {
    expect(findCheckbox().exists()).toBe(true);
    expect(findCheckbox().text()).toContain('Turn on GitLab Duo CLI access');
  });

  describe('checkbox state', () => {
    describe('when duoCliEnabled is true', () => {
      beforeEach(() => {
        createComponent({ props: { duoCliEnabled: true } });
      });

      it('is checked', () => {
        expect(findCheckbox().props('checked')).toBe(true);
      });
    });

    describe('when duoCliEnabled is false', () => {
      beforeEach(() => {
        createComponent({ props: { duoCliEnabled: false } });
      });

      it('is unchecked', () => {
        expect(findCheckbox().props('checked')).toBe(false);
      });
    });
  });

  describe('disabled state', () => {
    describe('when disabled prop is true', () => {
      beforeEach(() => {
        createComponent({ props: { disabled: true } });
      });

      it('disables the checkbox', () => {
        expect(findCheckbox().props('disabled')).toBe(true);
      });
    });

    describe('when disabled prop is false', () => {
      beforeEach(() => {
        createComponent({ props: { disabled: false } });
      });

      it('does not disable the checkbox', () => {
        expect(findCheckbox().props('disabled')).toBe(false);
      });
    });
  });

  describe('change event', () => {
    describe('when checkbox is checked', () => {
      beforeEach(() => {
        createComponent({ props: { duoCliEnabled: false } });
      });

      it('emits change with true', async () => {
        await findCheckbox().vm.$emit('change', true);

        expect(wrapper.emitted('change')).toHaveLength(1);
        expect(wrapper.emitted('change')[0]).toEqual([true]);
      });
    });

    describe('when checkbox is unchecked', () => {
      beforeEach(() => {
        createComponent({ props: { duoCliEnabled: true } });
      });

      it('emits change with false', async () => {
        await findCheckbox().vm.$emit('change', false);

        expect(wrapper.emitted('change')).toHaveLength(1);
        expect(wrapper.emitted('change')[0]).toEqual([false]);
      });
    });
  });
});

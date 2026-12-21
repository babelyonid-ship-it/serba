import { shallowMount } from '@vue/test-utils';
import { GlFormCheckbox, GlFormGroup } from '@gitlab/ui';
import DuoProjectMemoryForm from 'ee/ai/settings/components/duo_project_memory_form.vue';

describe('DuoProjectMemoryForm', () => {
  let wrapper;

  const createComponent = ({ props = {} } = {}) => {
    wrapper = shallowMount(DuoProjectMemoryForm, {
      propsData: {
        duoProjectMemoryEnabled: false,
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

  it('renders the section title', () => {
    expect(findFormGroup().props('label')).toBe('Memory');
  });

  it('renders the checkbox label', () => {
    expect(findCheckbox().find('span').text()).toBe('Allow project memory');
  });

  it('renders the group-level help text by default', () => {
    expect(findCheckbox().text()).toContain(
      "Let users save what GitLab Duo remembers about each of this group's projects.",
    );
  });

  it('exposes the checkbox under a stable test id', () => {
    expect(wrapper.find('[data-testid="duo-project-memory-enabled-checkbox"]').exists()).toBe(true);
  });

  describe('when instanceLevel is true', () => {
    beforeEach(() => {
      createComponent({ props: { instanceLevel: true } });
    });

    it('renders the instance-level help text', () => {
      expect(findCheckbox().text()).toContain(
        'Let users save what GitLab Duo remembers about each project on this instance.',
      );
    });
  });

  describe.each`
    duoProjectMemoryEnabled | description
    ${true}                 | ${'checked'}
    ${false}                | ${'unchecked'}
  `(
    'when duoProjectMemoryEnabled is $duoProjectMemoryEnabled',
    ({ duoProjectMemoryEnabled, description }) => {
      beforeEach(() => {
        createComponent({ props: { duoProjectMemoryEnabled } });
      });

      it(`renders the checkbox as ${description}`, () => {
        expect(findCheckbox().props('checked')).toBe(duoProjectMemoryEnabled);
      });
    },
  );

  it.each([[true], [false]])('sets the checkbox disabled state to %p', (disabledCheckbox) => {
    createComponent({ props: { disabledCheckbox } });

    expect(findCheckbox().props('disabled')).toBe(disabledCheckbox);
  });

  describe.each([[true], [false]])('when the checkbox is toggled to %p', (value) => {
    beforeEach(() => {
      findCheckbox().vm.$emit('change', value);
    });

    it('emits change with the new value', () => {
      expect(wrapper.emitted('change')).toEqual([[value]]);
    });
  });
});

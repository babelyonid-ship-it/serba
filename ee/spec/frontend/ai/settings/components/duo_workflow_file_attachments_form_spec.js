import { shallowMount } from '@vue/test-utils';
import { GlFormCheckbox, GlFormGroup } from '@gitlab/ui';
import DuoWorkflowFileAttachmentsForm from 'ee/ai/settings/components/duo_workflow_file_attachments_form.vue';

describe('DuoWorkflowFileAttachmentsForm', () => {
  let wrapper;

  const createComponent = ({ props = {} } = {}) => {
    wrapper = shallowMount(DuoWorkflowFileAttachmentsForm, {
      propsData: {
        duoWorkflowFileAttachmentsEnabled: false,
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
  const findCheckboxLabel = () => findCheckbox().find('span');

  beforeEach(() => {
    createComponent();
  });

  it('renders the section title', () => {
    expect(findFormGroup().props('label')).toBe('File attachments');
  });

  it('renders the checkbox label', () => {
    expect(findCheckboxLabel().text()).toBe('Allow file attachments');
  });

  it('renders the help text', () => {
    expect(findCheckbox().text()).toContain(
      'Users can attach files to GitLab Duo Chat messages. GitLab sends attached files to the AI model.',
    );
  });

  it('exposes the checkbox under a stable test id', () => {
    expect(
      wrapper.find('[data-testid="duo-workflow-file-attachments-enabled-checkbox"]').exists(),
    ).toBe(true);
  });

  describe.each`
    duoWorkflowFileAttachmentsEnabled | description
    ${true}                           | ${'checked'}
    ${false}                          | ${'unchecked'}
  `(
    'when duoWorkflowFileAttachmentsEnabled is $duoWorkflowFileAttachmentsEnabled',
    ({ duoWorkflowFileAttachmentsEnabled, description }) => {
      beforeEach(() => {
        createComponent({ props: { duoWorkflowFileAttachmentsEnabled } });
      });

      it(`renders the checkbox as ${description}`, () => {
        expect(findCheckbox().props('checked')).toBe(duoWorkflowFileAttachmentsEnabled);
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

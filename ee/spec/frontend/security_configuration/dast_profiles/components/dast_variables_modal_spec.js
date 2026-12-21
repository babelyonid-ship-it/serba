import {
  GlModal,
  GlCollapsibleListbox,
  GlFormInput,
  GlFormGroup,
  GlFormRadioGroup,
  GlFormRadio,
  GlFormTextarea,
  GlSprintf,
} from '@gitlab/ui';
import { nextTick } from 'vue';
import DastVariablesModal from 'ee/security_configuration/dast_profiles/components/dast_variables_modal.vue';
import { mockAdditionalVariableOptions } from 'ee_jest/security_configuration/dast_profiles/mocks/mock_data';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';

describe('DastVariablesModal', () => {
  let wrapper;

  const descriptionLinkMock = 'More details [here](https://example.com)';
  const descriptionMock = 'More details';

  const variableMock = {
    id: 'DAST_ACTIVE_SCAN_TIMEOUT',
    type: 'Duration string',
    value: '3h',
    description: descriptionMock,
  };

  const createComponent = (props = {}, stubs = {}) => {
    wrapper = shallowMountExtended(DastVariablesModal, {
      propsData: props,
      provide: {
        additionalVariableOptions: mockAdditionalVariableOptions,
      },
      stubs: {
        GlFormGroup,
        GlSprintf,
        ...stubs,
      },
    });
  };

  const findModal = () => wrapper.findComponent(GlModal);
  const findVariableSelector = () => wrapper.findComponent(GlCollapsibleListbox);
  const findValueInput = () => wrapper.findComponent(GlFormInput);
  const findAllFormsGroups = () => wrapper.findAllComponents(GlFormGroup);
  const findRadioGroup = () => wrapper.findComponent(GlFormRadioGroup);
  const findAllFormRadio = () => wrapper.findAllComponents(GlFormRadio);
  const findFormTextArea = () => wrapper.findComponent(GlFormTextarea);
  const findDeleteButton = () => wrapper.findComponentByTestId('delete-btn');
  const findSubmitButton = () => wrapper.findComponentByTestId('submit-btn');

  beforeEach(() => {
    createComponent();
  });

  it('renders the modal', () => {
    expect(findModal().exists()).toBe(true);
  });

  it('renders all necessary components', () => {
    expect(findVariableSelector().exists()).toBe(true);
    expect(findValueInput().exists()).toBe(false);
  });

  describe('when modal is submitted with invalid `variable` data', () => {
    let preventDefault;

    beforeEach(async () => {
      preventDefault = jest.fn();
      await findModal().vm.$emit('primary', { preventDefault });
    });

    it('does not emit event', () => {
      expect(preventDefault).toHaveBeenCalled();
      expect(wrapper.emitted('add-variable')).toBeUndefined();
      expect(wrapper.emitted('update-variable')).toBeUndefined();
    });
  });

  describe('when modal is submitted with invalid `value` data', () => {
    let preventDefault;

    beforeEach(async () => {
      preventDefault = jest.fn();
      await findVariableSelector().vm.$emit('select', 'DAST_ACTIVE_SCAN_TIMEOUT');
      await findModal().vm.$emit('primary', { preventDefault });
    });

    it('does not emit event', () => {
      expect(preventDefault).toHaveBeenCalled();
      expect(wrapper.emitted('add-variable')).toBeUndefined();
      expect(wrapper.emitted('update-variable')).toBeUndefined();
    });
  });

  describe('when modal is closed', () => {
    beforeEach(async () => {
      await findModal().vm.$emit('hidden');
      await nextTick();
    });

    it('emits resetModal event', () => {
      expect(findModal().props('visible')).toBe(false);
    });
  });

  it('displays DAST variable dropdown', () => {
    expect(findVariableSelector().exists()).toBe(true);
    const items = findVariableSelector().props('items');
    expect(items.length).toBeGreaterThan(0);
  });

  it('renders the description with a link', () => {
    createComponent({
      variable: { ...variableMock, description: descriptionLinkMock },
    });

    expect(findAllFormsGroups().at(1).props('label')).toBe('Value');
    expect(wrapper.html()).toContain('More details <a href="https://example.com">here</a>');
  });

  it('renders the description without a link', () => {
    createComponent({
      variable: variableMock,
    });

    expect(findAllFormsGroups().at(1).props('label')).toBe('Value');
    expect(wrapper.html()).not.toContain('<a href');
  });

  it('displays variable items with secondary text as description.message', () => {
    const preSelectedVariables = [
      {
        variable: 'DAST_ACTIVE_SCAN_TIMEOUT',
        value: 'Duration string',
        description: descriptionLinkMock,
      },
    ];
    createComponent({
      preSelectedVariables,
    });

    const items = findVariableSelector().props('items');
    expect(items[0].secondaryText).not.toBe('More details here');
  });

  describe('on create mode', () => {
    describe('when the modal is open', () => {
      it('should display only one form-group', () => {
        expect(findAllFormsGroups()).toHaveLength(1);
      });
    });

    describe('when a boolean variable is selected', () => {
      beforeEach(async () => {
        await findVariableSelector().vm.$emit('select', 'DAST_AUTH_CLEAR_INPUT_FIELDS');
      });

      it('displays radio buttons', () => {
        expect(findRadioGroup().exists()).toBe(true);
      });
    });

    describe('when variable is not boolean or selector (for non-selector type)', () => {
      beforeEach(async () => {
        await findVariableSelector().vm.$emit('select', 'DAST_ACTIVE_SCAN_TIMEOUT');
      });

      it('displays form input', () => {
        expect(findValueInput().exists()).toBe(true);
      });
    });

    describe('when variable type is selector', () => {
      beforeEach(async () => {
        await findVariableSelector().vm.$emit('select', 'DAST_AUTH_BEFORE_LOGIN_ACTIONS');
      });

      it('displays textarea', () => {
        expect(findFormTextArea().exists()).toBe(true);
      });
    });

    describe('when type is null', () => {
      beforeEach(async () => {
        await findVariableSelector().vm.$emit('select', null);
      });

      it('does not display any form input', () => {
        expect(findAllFormsGroups().exists()).toBe(true);
        expect(findAllFormsGroups()).toHaveLength(1);
      });
    });

    describe('when modal is submitted with valid data', () => {
      beforeEach(async () => {
        createComponent(
          {},
          {
            GlModal: {
              template:
                '<div><slot name="modal-title"></slot><slot></slot><slot name="modal-footer"></slot></div>',
              methods: {
                hide: jest.fn(),
              },
            },
          },
        );
        await findVariableSelector().vm.$emit('select', 'DAST_ACTIVE_SCAN_TIMEOUT');
        await findValueInput().vm.$emit('input', '120');
        findSubmitButton().vm.$emit('click');
      });

      it('emits add-variable event', () => {
        expect(wrapper.emitted('update-variable')).toBeUndefined();
        expect(wrapper.emitted('add-variable')).toHaveLength(1);
        expect(wrapper.emitted('add-variable')).toEqual([
          [
            {
              variable: 'DAST_ACTIVE_SCAN_TIMEOUT',
              value: '120',
            },
          ],
        ]);
      });
    });
  });

  describe('on edit mode', () => {
    it('displays the Delete button', async () => {
      createComponent(
        {
          variable: variableMock,
        },
        {
          GlModal: {
            template: '<div><slot name="modal-footer"></slot></div>',
            methods: {
              hide: jest.fn(),
              show: jest.fn(),
            },
          },
        },
      );
      wrapper.vm.editVariable();
      await findSubmitButton().vm.$emit('click');
      expect(findDeleteButton().exists()).toBe(true);
    });

    describe('when a boolean variable is selected', () => {
      beforeEach(async () => {
        createComponent({
          variable: {
            id: 'DAST_AUTH_CLEAR_INPUT_FIELDS',
            value: 'true',
            type: 'boolean',
            description: descriptionMock,
          },
        });
        await nextTick();
      });

      it('displays radio buttons', () => {
        expect(findRadioGroup().exists()).toBe(true);
        expect(findAllFormRadio()).toHaveLength(2);
      });
    });

    describe('when variable is not boolean or selector (for non-selector type)', () => {
      beforeEach(async () => {
        createComponent({
          variable: {
            id: 'DAST_ACTIVE_SCAN_TIMEOUT',
            value: '3h',
            type: 'Duration string',
            description: descriptionMock,
          },
        });
        await nextTick();
      });

      it('displays form input', () => {
        expect(findValueInput().exists()).toBe(true);
      });
    });

    describe('when variable type is selector', () => {
      beforeEach(async () => {
        createComponent({
          variable: {
            id: 'DAST_AUTH_BEFORE_LOGIN_ACTIONS',
            value: 'css:.user',
            type: 'selector',
            description: descriptionMock,
          },
        });
        await nextTick();
      });

      it('displays textarea', () => {
        expect(findFormTextArea().exists()).toBe(true);
      });
    });

    describe('when type is null', () => {
      beforeEach(() => {
        createComponent({ variable: { type: null } });
      });

      it('does not display any form input', () => {
        expect(findAllFormsGroups().exists()).toBe(true);
        expect(findAllFormsGroups()).toHaveLength(1);
      });
    });

    describe('when modal is submitted with valid data', () => {
      beforeEach(() => {
        createComponent(
          {
            variable: variableMock,
          },
          {
            GlModal: {
              template: '<div><slot name="modal-footer"></slot></div>',
              methods: {
                hide: jest.fn(),
                show: jest.fn(),
              },
            },
          },
        );
        wrapper.vm.editVariable();
        findSubmitButton().vm.$emit('click');
      });

      it('emits update-variable event', () => {
        expect(wrapper.emitted('update-variable')).toHaveLength(1);
        expect(wrapper.emitted('add-variable')).toBeUndefined();
      });
    });

    describe('when the delete button is clicked', () => {
      beforeEach(async () => {
        createComponent(
          {
            variable: variableMock,
          },
          {
            GlModal: {
              template: '<div><slot name="modal-footer"></slot></div>',
              methods: {
                hide: jest.fn(),
                show: jest.fn(),
              },
            },
          },
        );
        wrapper.vm.editVariable();
        await nextTick();
        findDeleteButton().vm.$emit('click');
      });

      it('emits delete-variable event', () => {
        expect(wrapper.emitted('delete-variable')).toEqual([
          [{ variable: variableMock.id, value: variableMock.value }],
        ]);
      });
    });

    it('while `preSelectedVariables`, the items array should exclude those values', () => {
      const preSelectedVariables = [
        { variable: 'DAST_ACTIVE_SCAN_TIMEOUT', value: 'Duration string' },
      ];
      createComponent({
        preSelectedVariables,
      });
      expect(findVariableSelector().props('items')).not.toContain(preSelectedVariables);
    });
  });
});

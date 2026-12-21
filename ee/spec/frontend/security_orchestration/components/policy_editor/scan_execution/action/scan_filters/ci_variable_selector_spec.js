import { GlCollapsibleListbox } from '@gitlab/ui';
import SectionLayout from 'ee/security_orchestration/components/policy_editor/section_layout.vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import CiVariableSelector from 'ee/security_orchestration/components/policy_editor/scan_execution/action/scan_filters/ci_variable_selector.vue';

describe('CiVariableSelector', () => {
  let wrapper;

  const VARIABLE_EXAMPLE = 'DAST_PATHS_FILE';
  const CUSTOM_VARIABLE_EXAMPLE = 'CUSTOM_VARIABLE';
  const PREVIOUSLY_SELECTED_VARIABLE_EXAMPLE = 'DAST_ADVERTISE_SCAN';
  const VALUE = 'Test value';

  const DEFAULT_PROPS = {
    scanType: 'dast',
    selected: {},
    variable: '',
    value: '',
  };

  const createComponent = ({ propsData = {} } = {}) => {
    wrapper = shallowMountExtended(CiVariableSelector, {
      propsData: {
        ...DEFAULT_PROPS,
        ...propsData,
      },
      stubs: { SectionLayout, GlCollapsibleListbox },
    });
  };

  const findDropdown = () => wrapper.findComponent(GlCollapsibleListbox);
  const findValueInput = () => wrapper.findComponentByTestId('value-input');
  const findCustomVariableInput = () => wrapper.findComponentByTestId('custom-variable-input');
  const findSectionLayout = () => wrapper.findComponent(SectionLayout);
  const findCreateCustomVariableOption = () => wrapper.findComponentByTestId('custom-key-button');

  describe('empty variable', () => {
    describe('dropdown', () => {
      beforeEach(() => {
        createComponent({
          propsData: { selected: { [PREVIOUSLY_SELECTED_VARIABLE_EXAMPLE]: '' } },
        });
      });

      it('displays the dropdown with the correct props based on scan type', () => {
        expect(findDropdown().props('toggleText')).toBe('Select or Create a Key');
        expect(findSectionLayout().props('disableRemoveButton')).toBe(false);
        expect(findDropdown().props('items')).toContainEqual({
          text: VARIABLE_EXAMPLE,
          value: VARIABLE_EXAMPLE,
        });
      });

      describe('when searching', () => {
        beforeEach(async () => {
          await findDropdown().vm.$emit('search', VARIABLE_EXAMPLE);
        });

        it('updates the list items', () => {
          expect(findDropdown().props('items')).toEqual([
            { text: VARIABLE_EXAMPLE, value: VARIABLE_EXAMPLE },
          ]);
        });
      });

      it('does not display previously selected variables as options', () => {
        expect(findDropdown().props('items')).not.toContainEqual({
          text: PREVIOUSLY_SELECTED_VARIABLE_EXAMPLE,
          value: PREVIOUSLY_SELECTED_VARIABLE_EXAMPLE,
        });
      });

      describe('when an item is selected', () => {
        beforeEach(() => {
          findDropdown().vm.$emit('select', VARIABLE_EXAMPLE);
        });

        it('emits "input"', () => {
          expect(wrapper.emitted('input')).toEqual([[[VARIABLE_EXAMPLE, '']]]);
        });
      });

      it('allows for user to create a custom variable', async () => {
        await findCreateCustomVariableOption().vm.$emit('click');
        expect(findDropdown().exists()).toBe(false);
        expect(findCustomVariableInput().exists()).toBe(true);
      });

      it('does not display the validation outline', () => {
        expect(findDropdown().props('state')).toBe(true);
      });
    });

    describe('value input', () => {
      beforeEach(() => {
        createComponent({
          propsData: { selected: { [PREVIOUSLY_SELECTED_VARIABLE_EXAMPLE]: '' } },
        });
      });

      it('displays the form input with the correct props', () => {
        expect(findValueInput().attributes('value')).toBe('');
      });

      describe('when the input is changed', () => {
        beforeEach(() => {
          findValueInput().vm.$emit('input', VALUE);
        });

        it('updates the value', () => {
          expect(wrapper.emitted('input')).toEqual([[['', VALUE]]]);
        });
      });

      it('does not display the custom variable input', () => {
        expect(findCustomVariableInput().exists()).toBe(false);
      });
    });

    describe('removal', () => {
      describe('when a user removes the variable', () => {
        beforeEach(() => {
          createComponent({
            propsData: { selected: { [PREVIOUSLY_SELECTED_VARIABLE_EXAMPLE]: '' } },
          });
          findSectionLayout().vm.$emit('remove');
        });

        it('emits "remove" event', () => {
          expect(wrapper.emitted('remove')).toEqual([['']]);
        });
      });
    });

    describe('error', () => {
      it('does display the validation outline', () => {
        createComponent({
          propsData: {
            isErrorSource: true,
            selected: { [PREVIOUSLY_SELECTED_VARIABLE_EXAMPLE]: '' },
          },
        });
        expect(findDropdown().props('state')).toBe(false);
      });
    });
  });

  describe('standard variable', () => {
    beforeEach(() => {
      createComponent({ propsData: { variable: VARIABLE_EXAMPLE, value: VALUE } });
    });

    it('selects the variable from the dropdown', () => {
      expect(findDropdown().props('selected')).toEqual(VARIABLE_EXAMPLE);
    });

    it('displays the correct toggle text if an item is selected', () => {
      expect(findDropdown().props('toggleText')).toBe(VARIABLE_EXAMPLE);
    });

    it('displays the form input with the correct props', () => {
      expect(findValueInput().attributes('value')).toBe(VALUE);
    });

    it('does not display the custom variable input', () => {
      expect(findCustomVariableInput().exists()).toBe(false);
    });
  });

  describe('custom variable', () => {
    beforeEach(() => {
      createComponent({ propsData: { variable: CUSTOM_VARIABLE_EXAMPLE, value: VALUE } });
    });

    it('displays the custom variable input', () => {
      expect(findCustomVariableInput().exists()).toBe(true);
    });

    it('does not display the dropdown', () => {
      expect(findDropdown().exists()).toBe(false);
    });

    describe('when the user types in a variable', () => {
      const NEW_CUSTOM_VARIABLE = 'test';

      beforeEach(() => {
        findCustomVariableInput().vm.$emit('input', NEW_CUSTOM_VARIABLE);
      });

      it('emits "input"', () => {
        expect(wrapper.emitted('input')).toEqual([[[NEW_CUSTOM_VARIABLE, VALUE]]]);
      });
    });
  });

  describe('default variable', () => {
    it('disables remove button for a default variable', () => {
      createComponent({
        propsData: {
          disableRemoveButton: true,
          disableRemoveButtonTitle: 'disable title',
        },
      });

      expect(findSectionLayout().props('disableRemoveButton')).toBe(true);
      expect(findSectionLayout().props('disableRemoveButtonTitle')).toBe('disable title');
    });
  });
});

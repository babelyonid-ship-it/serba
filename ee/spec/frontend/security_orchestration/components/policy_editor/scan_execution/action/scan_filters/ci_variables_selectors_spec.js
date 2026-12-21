import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import CiVariablesSelectors from 'ee/security_orchestration/components/policy_editor/scan_execution/action/scan_filters/ci_variables_selectors.vue';
import CiVariableSelector from 'ee/security_orchestration/components/policy_editor/scan_execution/action/scan_filters/ci_variable_selector.vue';
import SectionLayout from 'ee/security_orchestration/components/policy_editor/section_layout.vue';
import { CI_VARIABLE } from 'ee/security_orchestration/components/policy_editor/scan_execution/action/scan_filters/constants';

describe('CiVariablesSelectors', () => {
  let wrapper;

  const DEFAULT_SCAN_TYPE = 'DAST';
  const VARIABLES = { key: 'new key', value: 'new value' };

  const createComponent = ({ propsData = {} } = {}) => {
    wrapper = shallowMountExtended(CiVariablesSelectors, {
      propsData: {
        scanType: DEFAULT_SCAN_TYPE,
        ...propsData,
      },
      stubs: { SectionLayout },
    });
  };

  const findAllCiVariableSelectors = () => wrapper.findAllComponents(CiVariableSelector);
  const findCiVariableSelector = () => findAllCiVariableSelectors().at(0);
  const findAddButton = () => wrapper.findComponentByTestId('add-variable-button');
  const findSectionLayout = () => wrapper.findComponent(SectionLayout);

  describe('default', () => {
    beforeEach(() => {
      createComponent();
    });

    it('displays the disabled "Add" button', () => {
      expect(findAddButton().attributes().disabled).toBe('true');
    });

    describe('when the "Add" button is clicked', () => {
      beforeEach(() => {
        findAddButton().vm.$emit('click');
      });

      it('emits "input" with a new variable', () => {
        expect(wrapper.emitted('input')).toEqual([[{ variables: { '': '' } }]]);
      });
    });

    describe('when the "remove" filter button is clicked', () => {
      beforeEach(() => {
        findSectionLayout().vm.$emit('remove');
      });

      it('emits "remove"', () => {
        expect(wrapper.emitted('remove')).toEqual([[CI_VARIABLE]]);
      });
    });

    describe('ci variable selector', () => {
      it('initially displays a single ci variable', () => {
        expect(findAllCiVariableSelectors()).toHaveLength(1);
        expect(findCiVariableSelector().props('isErrorSource')).toEqual(false);
      });

      describe('when a variable is updated', () => {
        beforeEach(() => {
          findCiVariableSelector().vm.$emit('input', [VARIABLES.key, VARIABLES.value]);
        });

        it('emits "input" with the updated variable', () => {
          expect(wrapper.emitted('input')).toEqual([
            [{ variables: { [VARIABLES.key]: VARIABLES.value } }],
          ]);
        });
      });
    });
  });

  describe('removing a variable', () => {
    describe('when a variable is being removed', () => {
      beforeEach(() => {
        createComponent({ propsData: { selected: { [VARIABLES.key]: VARIABLES.value, '': '' } } });
        findCiVariableSelector().vm.$emit('remove', VARIABLES.key);
      });

      it('emits "input" without the variable', () => {
        expect(wrapper.emitted('input')).toEqual([[{ variables: { '': '' } }]]);
        expect(findSectionLayout().props('disableRemoveButton')).toBe(false);
        expect(findSectionLayout().props('disableRemoveButtonTitle')).toBe('');
      });
    });

    describe('when the last ci variable is removed', () => {
      beforeEach(() => {
        createComponent({ propsData: { selected: { [VARIABLES.key]: VARIABLES.value } } });
        findCiVariableSelector().vm.$emit('remove', VARIABLES.key);
      });

      it('emits "remove"', () => {
        expect(wrapper.emitted('remove')).toEqual([[CI_VARIABLE]]);
      });
    });
  });

  describe('error', () => {
    describe('when the variables are an error source', () => {
      beforeEach(() => {
        createComponent({ propsData: { errorSources: [['actions', '0', 'variables']] } });
      });

      it('marks the ci variable selector as an error source', () => {
        expect(findCiVariableSelector().props('isErrorSource')).toEqual(true);
      });
    });
  });

  describe('default required variables', () => {
    describe('when selector has required variables', () => {
      beforeEach(() => {
        createComponent({
          propsData: { selected: { SECURE_ENABLE_LOCAL_CONFIGURATION: 'false' } },
        });
      });

      it('disables remove button', () => {
        expect(findSectionLayout().props('disableRemoveButton')).toBe(true);
        expect(findSectionLayout().props('disableRemoveButtonTitle')).toBe(
          'This is a required variable for this scanner and cannot be removed.',
        );
      });
    });
  });
});

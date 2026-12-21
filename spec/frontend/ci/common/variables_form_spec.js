import { GlFormGroup, GlLink, GlLoadingIcon, GlSprintf } from '@gitlab/ui';
import { nextTick } from 'vue';
import {
  shallowMountExtended,
  extendedWrapper,
  mountExtended,
} from 'helpers/vue_test_utils_helper';
import { helpPagePath } from '~/helpers/help_page_helper';
import Markdown from '~/vue_shared/components/markdown/non_gfm_markdown.vue';
import VariablesForm from '~/ci/common/variables_form.vue';
import { CI_VARIABLE_TYPE_FILE, CI_VARIABLE_TYPE_ENV_VAR } from '~/ci/pipeline_new/constants';

describe('Pipeline variables form group', () => {
  let wrapper;

  const createComponent = ({ props = {}, mountFn = shallowMountExtended, slots = {} } = {}) => {
    const stubs =
      mountFn === shallowMountExtended
        ? { GlFormGroup, GlSprintf }
        : { InputsAdoptionBanner: true };

    wrapper = mountFn(VariablesForm, {
      propsData: { ...props },
      stubs,
      slots,
    });
  };

  const findLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);
  const findVariableRows = () => wrapper.findAllByTestId('ci-variable-row-container');
  const findVariableTypes = () =>
    wrapper.findAllComponentsByTestId('pipeline-form-ci-variable-type');
  const findKeyInputs = () => wrapper.findAllByTestId('pipeline-form-ci-variable-key-field');
  const findKeyInputComponents = () =>
    wrapper.findAllComponentsByTestId('pipeline-form-ci-variable-key-field');
  const findValueInputs = () =>
    wrapper.findAllComponentsByTestId('pipeline-form-ci-variable-value-field');
  const findHiddenValueInputs = () =>
    wrapper.findAllByTestId('pipeline-form-ci-variable-hidden-value');
  const findVariableSecurityBtn = () => wrapper.findComponentByTestId('variable-security-btn');
  const findRemoveButtonAt = (i) =>
    extendedWrapper(findVariableRows().at(i)).findComponentByTestId('remove-ci-variable-button');
  const findRemoveButtonDesktopAt = (i) =>
    extendedWrapper(findVariableRows().at(i)).findComponentByTestId(
      'remove-ci-variable-button-desktop',
    );
  const findLoadingState = () => wrapper.findByTestId('ci-variables-loading');
  const findMarkdown = () => wrapper.findComponent(Markdown);
  const findVariableValuesListbox = () =>
    wrapper.findAllComponentsByTestId('pipeline-form-ci-variable-value-dropdown');
  const findKeyValidationErrorAt = (i) =>
    wrapper.findAllByTestId('pipeline-form-ci-variable-key-group').at(i).find('.invalid-feedback');
  const findKeyInputsAt = (i) => findKeyInputs().at(i);

  const addVariableToForm = async () => {
    const input = findKeyInputs().at(0);
    input.setValue('test_var');
    input.trigger('change');
    await nextTick();
  };

  describe('loading state', () => {
    describe('when loading', () => {
      beforeEach(() => {
        createComponent({ props: { isLoading: true } });
      });

      it('shows the loading icon', () => {
        expect(findLoadingIcon().exists()).toBe(true);
        expect(findVariableRows().exists()).toBe(false);
      });

      it('shows the loading message', () => {
        expect(findLoadingState().text()).toContain(
          'Loading CI/CD variables from the pipeline configuration.',
        );
        expect(findLoadingState().text()).toContain('This might take a few seconds.');
      });

      it('shows the prefilled variables hint', () => {
        expect(findLoadingState().text()).toContain(
          'Wait for loading to complete to use prefilled variables in the pipeline.',
        );
      });

      it('links to the prefill variables documentation', () => {
        const link = findLoadingState().findComponent(GlLink);

        expect(link.text()).toBe('prefilled variables');
        expect(link.attributes('href')).toBe(
          helpPagePath('ci/pipelines/_index', { anchor: 'prefill-variables-in-manual-pipelines' }),
        );
        expect(link.attributes('target')).toBe('_blank');
      });
    });

    describe('when not loading', () => {
      beforeEach(() => {
        createComponent();
      });

      it('shows the variable rows', () => {
        expect(findLoadingIcon().exists()).toBe(false);
        expect(findVariableRows().exists()).toBe(true);
      });

      it('does not show the prefilled variables hint', () => {
        expect(findLoadingState().exists()).toBe(false);
      });
    });
  });

  describe('Initial state and watchers', () => {
    beforeEach(() => {
      createComponent();
    });
    it('creates an empty variable row', () => {
      expect(findVariableRows()).toHaveLength(1);
      expect(findKeyInputComponents().at(0).props('value')).toBe('');
      expect(findValueInputs().at(0).props('value')).toBe('');
    });

    it('defaults to ENV_VAR variable type', () => {
      expect(findVariableTypes().at(0).props('selected')).toBe(CI_VARIABLE_TYPE_ENV_VAR);
    });

    it('does not show variable security button', () => {
      expect(findVariableSecurityBtn().exists()).toBe(false);
    });

    it('properly reacts to initialVariables changes', async () => {
      const newVariables = [
        { key: 'NEW_VAR', value: 'new-value', variableType: CI_VARIABLE_TYPE_FILE },
      ];
      await wrapper.setProps({ initialVariables: newVariables });

      expect(findVariableRows()).toHaveLength(2);

      expect(findKeyInputComponents().at(0).props('value')).toBe('NEW_VAR');
      expect(findValueInputs().at(0).props('value')).toBe('new-value');
      expect(findKeyInputComponents().at(1).props('value')).toBe('');
    });
  });

  describe('Variable operations', () => {
    beforeEach(() => {
      createComponent({ mountFn: mountExtended });
    });

    it('changes variable type', async () => {
      await findKeyInputs().at(0).setValue('test_key');

      findVariableTypes().at(0).vm.$emit('select', CI_VARIABLE_TYPE_FILE);
      await nextTick();
      expect(findVariableTypes().at(0).props('selected')).toBe(CI_VARIABLE_TYPE_FILE);
    });

    it('creates blank variable on input change event', async () => {
      expect(findVariableRows()).toHaveLength(1);
      await addVariableToForm();

      expect(findVariableRows()).toHaveLength(2);
      expect(findKeyInputComponents().at(1).props('value')).toBe('');
      expect(findValueInputs().at(1).props('value')).toBe('');
    });

    it('does not display remove icon for last row', async () => {
      await addVariableToForm();

      expect(findRemoveButtonAt(0).exists()).toBe(true);
      expect(findRemoveButtonDesktopAt(0).props('disabled')).toBe(false);
      expect(findRemoveButtonDesktopAt(0).classes('gl-invisible')).toBe(false);

      expect(findRemoveButtonAt(1).exists()).toBe(false);
      expect(findRemoveButtonDesktopAt(1).props('disabled')).toBe(true);
      expect(findRemoveButtonDesktopAt(1).classes('gl-invisible')).toBe(true);
    });

    it('removes ci variable row on remove icon button click', async () => {
      await addVariableToForm();
      expect(findVariableRows()).toHaveLength(2);

      findRemoveButtonAt(0).trigger('click');
      await nextTick();
      expect(findVariableRows()).toHaveLength(1);
    });

    it('emits update-variables event on mount', () => {
      expect(wrapper.emitted('update-variables')).toHaveLength(1);
    });

    describe('when variable is added', () => {
      beforeEach(async () => {
        await addVariableToForm();
      });

      it('emits update-variables event', () => {
        expect(wrapper.emitted('update-variables').at(-1)[0]).toMatchObject([
          { destroy: false, empty: true, key: 'test_var', value: '', variableType: 'ENV_VAR' },
          { destroy: false, empty: true, key: '', value: '', variableType: 'ENV_VAR' },
        ]);
      });
    });

    describe('when variable is removed', () => {
      beforeEach(async () => {
        await addVariableToForm();
        findRemoveButtonAt(0).trigger('click');
        await nextTick();
      });

      it('marks the variable as destroyed but keeps it in the emitted variables', () => {
        expect(wrapper.emitted('update-variables').at(-1)[0]).toMatchObject([
          { destroy: true, empty: true, key: 'test_var', value: '', variableType: 'ENV_VAR' },
          { destroy: false, empty: true, key: '', value: '', variableType: 'ENV_VAR' },
        ]);
      });
    });

    describe('when a variable value changes', () => {
      beforeEach(async () => {
        await addVariableToForm();

        const valueInput = findValueInputs().at(0);
        valueInput.setValue('some value');
        valueInput.trigger('change');
        await nextTick();
      });

      it('marks the variable as non-empty', () => {
        expect(wrapper.emitted('update-variables').at(-1)[0]).toMatchObject([
          {
            destroy: false,
            empty: false,
            key: 'test_var',
            value: 'some value',
            variableType: 'ENV_VAR',
          },
          { destroy: false, empty: true, key: '', value: '', variableType: 'ENV_VAR' },
        ]);
      });
    });

    it('invalidates key that has non-alphanumeric or underscore character', async () => {
      const message = 'Variable key can only contain letters, numbers, and underscores.';
      await findKeyInputsAt(0).setValue('invalid key');

      expect(findKeyValidationErrorAt(0).text()).toBe(message);
      expect(wrapper.emitted('validity-change')).toEqual([[false]]);
    });

    it('invalidates key that starts with number', async () => {
      const message = 'Variable key cannot start with a number.';
      await findKeyInputsAt(0).setValue('9key_starts_with_number');

      expect(findKeyValidationErrorAt(0).text()).toBe(message);
      expect(wrapper.emitted('validity-change')).toEqual([[false]]);
    });

    it('invalidates duplicate key', async () => {
      const message = 'Variable key already exists.';

      await findKeyInputsAt(0).setValue('duplicate_key');
      await findKeyInputsAt(0).trigger('change');

      await findKeyInputsAt(1).setValue('duplicate_key');

      expect(findKeyValidationErrorAt(1).text()).toBe(message);
      expect(wrapper.emitted('validity-change')).toEqual([[false]]);
    });

    it('validates the key again if it was changed from invalid to valid', async () => {
      const message = 'Variable key can only contain letters, numbers, and underscores.';

      await findKeyInputsAt(0).setValue('invalid key');

      expect(findKeyValidationErrorAt(0).text()).toBe(message);

      await findKeyInputsAt(0).setValue('valid_key');

      expect(findKeyValidationErrorAt(0).exists()).toBe(false);
      expect(wrapper.emitted('validity-change')[1]).toEqual([true]);
    });

    it('validates the empty key', async () => {
      await findKeyInputsAt(0).setValue('invalid key');
      await findKeyInputsAt(0).setValue('');

      expect(findKeyValidationErrorAt(0).exists()).toBe(false);
      expect(wrapper.emitted('validity-change')[1]).toEqual([true]);
    });

    it('re-validates the duplicate key once the original key was removed', async () => {
      await findKeyInputsAt(0).setValue('duplicate_key');
      await findKeyInputsAt(0).trigger('change');

      await findKeyInputsAt(1).setValue('duplicate_key');
      await findKeyInputsAt(1).trigger('change');

      expect(findKeyValidationErrorAt(1).exists()).toBe(true);
      expect(wrapper.emitted('validity-change')[0]).toEqual([false]);

      findRemoveButtonAt(0).trigger('click');
      await nextTick();

      expect(findKeyValidationErrorAt(1).exists()).toBe(false);
      expect(wrapper.emitted('validity-change')[1]).toEqual([true]);
    });

    it('re-validates the duplicate key once the original key was changed', async () => {
      await findKeyInputsAt(0).setValue('duplicate_key');
      await findKeyInputsAt(0).trigger('change');

      await findKeyInputsAt(1).setValue('duplicate_key');
      await findKeyInputsAt(1).trigger('change');

      expect(findKeyValidationErrorAt(1).exists()).toBe(true);
      expect(wrapper.emitted('validity-change')[0]).toEqual([false]);

      await findKeyInputsAt(0).setValue('duplicate_key_updated');
      await nextTick();

      expect(findKeyValidationErrorAt(1).exists()).toBe(false);
      expect(wrapper.emitted('validity-change')[1]).toEqual([true]);
    });

    it('emits validity-change event only for a change in form validity', async () => {
      await findKeyInputsAt(0).setValue('some_value');
      await findKeyInputsAt(0).setValue('some invalid value');

      await nextTick();

      expect(wrapper.emitted('validity-change')).toEqual([[false]]);
    });
  });

  describe('with variables from the parent', () => {
    const findKeyValues = () => findKeyInputs().wrappers.map((input) => input.element.value);

    beforeEach(() => {
      createComponent({
        mountFn: mountExtended,
        props: {
          initialVariables: [
            {
              uniqueId: 'var-cfg',
              key: 'CFG',
              value: '',
              variableType: CI_VARIABLE_TYPE_ENV_VAR,
              description: 'Config variable',
              destroy: false,
            },
          ],
        },
      });
    });

    it('keeps the new row on the first keystroke in its key', async () => {
      const newKeyInput = findKeyInputsAt(1).element;

      // A keystroke fires `input` only. On Vue 3, `setValue` also fires `change`, which adds a row.
      newKeyInput.value = 'N';
      await findKeyInputsAt(1).trigger('input');

      expect(findKeyInputsAt(1).element).toBe(newKeyInput);
      expect(findKeyValues()).toEqual(['CFG', 'N']);
    });

    describe('when a config variable changes', () => {
      beforeEach(async () => {
        await findKeyInputsAt(1).setValue('NEW_VAR');
        await findKeyInputsAt(1).trigger('change');
        await findKeyInputsAt(0).setValue('CFG2');
      });

      it('keeps a row the user added', () => {
        expect(findKeyValues()).toEqual(['CFG2', 'NEW_VAR', '']);
        expect(wrapper.emitted('update-variables').at(-1)[0]).toMatchObject([
          { key: 'CFG2' },
          { key: 'NEW_VAR' },
          { key: '' },
        ]);
      });
    });
  });

  describe('destroy variable', () => {
    beforeEach(() => {
      createComponent({
        mountFn: mountExtended,
        props: {
          initialVariables: [
            { key: 'VAR1', value: 'val1', variableType: CI_VARIABLE_TYPE_ENV_VAR },
            { key: 'VAR2', value: 'val2', variableType: CI_VARIABLE_TYPE_ENV_VAR },
          ],
        },
      });
    });

    it('handles multiple destroy operations', async () => {
      findRemoveButtonAt(1).trigger('click');
      await nextTick();
      findRemoveButtonAt(0).trigger('click');
      await nextTick();

      const emitted = wrapper.emitted('update-variables').at(-1)[0];
      expect(emitted.filter((v) => v.destroy)).toHaveLength(2);
    });

    it('prevents destroying the last empty row', () => {
      const lastRowIndex = findVariableRows().length - 1;
      expect(findVariableRows().at(lastRowIndex).exists()).toBe(true);
      expect(findRemoveButtonAt(lastRowIndex).exists()).toBe(false);
    });

    it('emits all variables including destroyed ones', async () => {
      findRemoveButtonAt(0).trigger('click');
      await nextTick();

      const emitted = wrapper.emitted('update-variables').at(-1)[0];
      const destroyedVar = emitted.find((v) => v.key === 'VAR1');

      expect(destroyedVar).toBeDefined();
      expect(destroyedVar.destroy).toBe(true);
    });

    it('hides destroyed variables from visible list', async () => {
      expect(findVariableRows()).toHaveLength(3); // 2 + empty row

      findRemoveButtonAt(0).trigger('click');
      await nextTick();

      expect(findVariableRows()).toHaveLength(2); // 1 + empty row
    });
  });

  describe('variable removal with responsive design', () => {
    beforeEach(async () => {
      await createComponent({
        props: {
          initialVariables: [
            { key: 'VAR1', value: 'val1', variableType: CI_VARIABLE_TYPE_ENV_VAR },
          ],
        },
      });
    });

    it('uses secondary button category on mobile', () => {
      expect(findRemoveButtonAt(0).exists()).toBe(true);

      expect(findRemoveButtonAt(0).props('size')).toBe('medium');
      expect(findRemoveButtonAt(0).props('icon')).toBe('remove');
      expect(findRemoveButtonAt(0).props('disabled')).toBe(false);
      expect(findRemoveButtonAt(0).props('category')).toBe('secondary');

      expect(findRemoveButtonAt(0).text()).toBe('Remove variable');
    });

    it('uses tertiary button category on desktop', () => {
      expect(findRemoveButtonDesktopAt(0).exists()).toBe(true);

      expect(findRemoveButtonDesktopAt(0).props('size')).toBe('medium');
      expect(findRemoveButtonDesktopAt(0).props('icon')).toBe('remove');
      expect(findRemoveButtonDesktopAt(0).props('disabled')).toBe(false);
      expect(findRemoveButtonDesktopAt(0).props('category')).toBe('tertiary');

      expect(findRemoveButtonDesktopAt(0).attributes('aria-label')).toBe('Remove variable 1');
    });
  });

  describe('Editing mode', () => {
    const mockVariables = [
      {
        id: '1',
        key: 'TEST_VAR_1',
        value: 'test-value-1',
        variableType: CI_VARIABLE_TYPE_FILE,
        destroy: false,
      },
      {
        id: '2',
        key: 'TEST_VAR_2',
        value: 'test-value-2',
        variableType: CI_VARIABLE_TYPE_ENV_VAR,
        destroy: false,
      },
    ];

    beforeEach(() => {
      createComponent({
        props: {
          initialVariables: mockVariables,
          editing: true,
        },
      });
    });

    it('displays existing variables', () => {
      expect(findVariableRows()).toHaveLength(3); // 2 existing + 1 empty
      expect(findKeyInputComponents().at(0).props('value')).toBe(mockVariables[0].key);
      expect(findKeyInputComponents().at(1).props('value')).toBe(mockVariables[1].key);
    });

    it('shows variable security button', () => {
      expect(findVariableSecurityBtn().exists()).toBe(true);
    });

    it('hides variable values by default', () => {
      expect(findHiddenValueInputs()).toHaveLength(2);
      expect(findValueInputs()).toHaveLength(1);
    });

    it('shows the reveal button label while values are hidden', () => {
      expect(findVariableSecurityBtn().text()).toBe('Reveal values');
    });

    describe('when security button is clicked', () => {
      beforeEach(async () => {
        findVariableSecurityBtn().vm.$emit('click');
        await nextTick();
      });

      it('toggles variable value visibility', async () => {
        expect(findHiddenValueInputs()).toHaveLength(0);
        expect(findValueInputs()).toHaveLength(3);
        expect(findValueInputs().at(0).props('value')).toBe(mockVariables[0].value);
        expect(findValueInputs().at(1).props('value')).toBe(mockVariables[1].value);
        expect(findVariableSecurityBtn().text()).toBe('Hide values');

        findVariableSecurityBtn().vm.$emit('click');
        await nextTick();

        expect(findHiddenValueInputs()).toHaveLength(2);
        expect(findValueInputs()).toHaveLength(1);
        expect(findVariableSecurityBtn().text()).toBe('Reveal values');
      });
    });
  });

  describe('Variable descriptions', () => {
    describe('when variable has description', () => {
      beforeEach(() => {
        const variablesWithDescription = [
          {
            key: 'VAR1',
            value: 'value1',
            variableType: CI_VARIABLE_TYPE_ENV_VAR,
            description: 'Variable with **Markdown** _description_',
          },
        ];

        createComponent({
          props: {
            initialVariables: variablesWithDescription,
          },
        });
      });

      it('renders markdown', () => {
        expect(findMarkdown().exists()).toBe(true);
        expect(findMarkdown().props('markdown')).toBe('Variable with **Markdown** _description_');
      });
    });

    describe('when variable has no description', () => {
      beforeEach(() => {
        const variablesWithoutDescription = [
          {
            key: 'VAR1',
            value: 'value1',
            variableType: CI_VARIABLE_TYPE_ENV_VAR,
          },
        ];

        createComponent({
          props: {
            initialVariables: variablesWithoutDescription,
          },
        });
      });

      it('does not render markdown', () => {
        expect(findMarkdown().exists()).toBe(false);
      });
    });
  });

  describe('Value options dropdown', () => {
    describe('when variable has multiple value options', () => {
      beforeEach(() => {
        const variablesWithOptions = [
          {
            key: 'ENV',
            value: 'prod',
            variableType: CI_VARIABLE_TYPE_ENV_VAR,
            valueOptions: ['dev', 'staging', 'prod'],
          },
        ];

        createComponent({
          props: {
            initialVariables: variablesWithOptions,
          },
          mountFn: mountExtended,
        });
      });

      it('shows dropdown', () => {
        expect(findVariableValuesListbox().exists()).toBe(true);
      });
    });

    it('removes duplicate options from the dropdown', () => {
      const variablesWithDuplicates = [
        {
          key: 'ENV',
          value: 'option1',
          variableType: CI_VARIABLE_TYPE_ENV_VAR,
          valueOptions: ['option1', 'option2', 'option1', 'option3', 'option2'],
        },
      ];

      createComponent({
        props: {
          initialVariables: variablesWithDuplicates,
        },
        mountFn: mountExtended,
      });

      expect(findVariableValuesListbox().at(0).props('items')).toEqual([
        { text: 'option1', value: 'option1' },
        { text: 'option2', value: 'option2' },
        { text: 'option3', value: 'option3' },
      ]);
    });

    describe('when variable has less than 2 value options', () => {
      beforeEach(() => {
        const variablesWithOneOption = [
          {
            key: 'VAR',
            value: 'only-option',
            variableType: CI_VARIABLE_TYPE_ENV_VAR,
            valueOptions: ['only-option'],
          },
        ];

        createComponent({
          props: {
            initialVariables: variablesWithOneOption,
          },
          mountFn: mountExtended,
        });
      });

      it('shows textarea', () => {
        expect(findVariableValuesListbox().exists()).toBe(false);
        expect(findValueInputs()).toHaveLength(2); // The variable + empty row
      });
    });
  });

  describe('Read-only mode', () => {
    const mockVariables = [
      {
        id: '1',
        key: 'TEST_VAR_1',
        value: 'test-value-1',
        variableType: CI_VARIABLE_TYPE_ENV_VAR,
        destroy: false,
      },
    ];

    beforeEach(() => {
      createComponent({
        mountFn: mountExtended,
        props: {
          initialVariables: mockVariables,
          editing: true,
          readOnly: true,
        },
      });
    });

    it('does not append an empty trailing row', () => {
      expect(findVariableRows()).toHaveLength(mockVariables.length);
    });

    it('disables the type, key, and value inputs', async () => {
      findVariableSecurityBtn().vm.$emit('click');
      await nextTick();

      expect(findVariableTypes().at(0).props('disabled')).toBe(true);
      expect(findKeyInputs().at(0).attributes('disabled')).toBeDefined();
      expect(findValueInputs().at(0).attributes('disabled')).toBeDefined();
    });

    describe('when multiple variables exist', () => {
      beforeEach(async () => {
        await wrapper.setProps({
          initialVariables: [
            ...mockVariables,
            {
              id: '2',
              key: 'TEST_VAR_2',
              value: 'test-value-2',
              variableType: CI_VARIABLE_TYPE_ENV_VAR,
              destroy: false,
            },
          ],
        });
      });

      it('does not render remove buttons', () => {
        expect(findRemoveButtonAt(0).exists()).toBe(false);
        expect(findRemoveButtonDesktopAt(0).exists()).toBe(false);
      });
    });
  });

  describe('description slot', () => {
    const descriptionContent = 'Custom description text';
    describe('when provided', () => {
      beforeEach(() => {
        createComponent({
          slots: {
            description: descriptionContent,
          },
        });
      });

      it('renders description slot content', () => {
        expect(wrapper.text()).toContain(descriptionContent);
      });
    });

    describe('when slot is not provided', () => {
      beforeEach(() => {
        createComponent();
      });

      it('does not render description section', () => {
        expect(wrapper.text()).not.toContain(descriptionContent);
      });
    });
  });
});

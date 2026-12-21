import { GlButton, GlCollapsibleListbox, GlFormInput, GlSprintf } from '@gitlab/ui';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import AgeRuleBuilder from 'ee/security_orchestration/components/policy_editor/dependency_firewall/rule/age_rule_builder.vue';
import AgeOverrideRow from 'ee/security_orchestration/components/policy_editor/dependency_firewall/rule/age_override_row.vue';
import { AGE_PURL_TYPE_LABELS } from 'ee/security_orchestration/components/policy_editor/dependency_firewall/constants';
import NameListTextarea from 'ee/security_orchestration/components/policy_editor/dependency_firewall/rule/name_list_textarea.vue';
import FieldRow from 'ee/security_orchestration/components/policy_editor/dependency_firewall/components/field_row.vue';
import HelpPopover from '~/vue_shared/components/help_popover.vue';

describe('AgeRuleBuilder', () => {
  let wrapper;

  const defaultRule = { id: 'rule_1', type: 'age', denied: [{ newer_than: 3 }] };

  const createWrapper = ({
    initRule = defaultRule,
    isActive = true,
    stubs = {},
    syncChanges = false,
  } = {}) => {
    wrapper = shallowMountExtended(AgeRuleBuilder, {
      propsData: { initRule, isActive },
      stubs: { GlSprintf, GlFormInput, FieldRow, AgeOverrideRow, ...stubs },
      listeners: syncChanges ? { changed: (rule) => wrapper.setProps({ initRule: rule }) } : {},
    });
  };

  const findDaysInput = () => wrapper.findComponentByTestId('age-days-input');
  const findNoGlobalHint = () => wrapper.findByTestId('age-no-global-hint');
  const findDaysError = () => wrapper.findByTestId('age-days-error');
  const findOverrideRows = () => wrapper.findAllByTestId('age-override-row');
  const findOverrideRow = (index) => wrapper.findAllComponents(AgeOverrideRow).at(index);
  const findEcosystem = (index) => findOverrideRow(index).findComponent(GlCollapsibleListbox);
  const findOverrideDays = (index) => findOverrideRow(index).findComponent(GlFormInput);
  const findRemoveOverride = (index) => findOverrideRow(index).findComponent(GlButton);
  const findAddOverride = () => wrapper.findComponentByTestId('age-add-override');
  const findExceptionsInput = () =>
    wrapper.findComponent(NameListTextarea).findComponent(GlFormInput);
  const emittedRule = () => wrapper.emitted('changed')[0][0];
  const lastEmittedRule = () => wrapper.emitted('changed').at(-1)[0];

  describe('when the YAML denied property is null', () => {
    beforeEach(() => {
      createWrapper({ initRule: { ...defaultRule, denied: null }, syncChanges: true });
    });

    it('renders an empty limit without changing the rule', () => {
      expect(findDaysInput().props('value')).toBe('');
      expect(findOverrideRows()).toHaveLength(0);
      expect(wrapper.emitted('changed')).toBeUndefined();
    });

    it('shows an error because the rule has no limit', () => {
      expect(findDaysError().text()).toBe('Enter a whole number of days from 1 to 365.');
      expect(findDaysInput().attributes('aria-describedby')).toBe(findDaysError().attributes('id'));
    });

    it('restores the default limit on blur', async () => {
      await findDaysInput().trigger('blur');

      expect(lastEmittedRule().denied).toEqual([{ newer_than: 3 }]);
      expect(findDaysError().exists()).toBe(false);
    });

    describe('when the card is not ticked', () => {
      beforeEach(() => {
        createWrapper({ initRule: { ...defaultRule, denied: null }, isActive: false });
      });

      it('shows no error', () => {
        expect(findDaysError().exists()).toBe(false);
      });
    });

    it('allows adding an ecosystem limit', async () => {
      await findAddOverride().vm.$emit('click');

      expect(lastEmittedRule()).toEqual({
        ...defaultRule,
        denied: [{ newer_than: 1, purl_type: 'maven' }],
      });
      expect(findOverrideRows()).toHaveLength(1);
    });
  });

  describe('when creating an ecosystem-only rule', () => {
    let selectSpy;

    beforeEach(async () => {
      selectSpy = jest.spyOn(HTMLInputElement.prototype, 'select');
      wrapper = mountExtended(AgeRuleBuilder, {
        attachTo: document.body,
        propsData: { initRule: defaultRule },
        listeners: {
          changed: (initRule) => wrapper.setProps({ initRule }),
        },
      });

      await wrapper.findByRole('button', { name: 'Add a different limit' }).trigger('click');
    });

    it('focuses the new ecosystem limit', () => {
      expect(document.activeElement).toBe(
        wrapper.findByRole('spinbutton', { name: 'Days for Maven' }).element,
      );
    });

    it('selects the initial limit so typing replaces it', () => {
      const input = wrapper.findByRole('spinbutton', { name: 'Days for Maven' }).element;

      expect(input.value).toBe('1');
      expect(selectSpy).toHaveBeenCalledTimes(1);
      expect(selectSpy.mock.contexts[0]).toBe(input);
    });

    it('labels the ecosystem picker', () => {
      expect(wrapper.findByRole('combobox', { name: 'Ecosystem' }).exists()).toBe(true);
    });

    it('keeps only the ecosystem limit after the limit for every ecosystem is cleared', async () => {
      await wrapper.findByRole('spinbutton', { name: 'Days for Maven' }).setValue('7');
      await findDaysInput().setValue('');

      expect(lastEmittedRule()).toEqual({
        ...defaultRule,
        denied: [{ newer_than: 7, purl_type: 'maven' }],
      });
      expect(findNoGlobalHint().exists()).toBe(true);
    });

    describe('when removing the ecosystem limit', () => {
      beforeEach(async () => {
        const removeButton = wrapper.findByRole('button', { name: 'Remove Maven' });
        removeButton.element.focus();
        await removeButton.trigger('click');
      });

      it('returns focus to the add button', () => {
        expect(findOverrideRows()).toHaveLength(0);
        expect(document.activeElement).toBe(
          wrapper.findByRole('button', { name: 'Add a different limit' }).element,
        );
      });
    });
  });

  describe('multiple ecosystems sharing a limit', () => {
    const rule = {
      id: 'rule_1',
      type: 'age',
      denied: [
        { newer_than: 3 },
        { newer_than: 7, purl_type: 'maven' },
        { newer_than: 7, purl_type: 'npm' },
        { newer_than: 14, purl_type: 'pypi' },
      ],
      exceptions: [{ purl: 'pkg:npm/my-lib' }],
    };

    beforeEach(() => {
      createWrapper({ initRule: rule, syncChanges: true });
    });

    it('groups equal ecosystem limits without changing the rule', () => {
      expect(findOverrideRows()).toHaveLength(2);
      expect(findEcosystem(0).props()).toMatchObject({
        multiple: true,
        selected: ['maven', 'npm'],
        toggleText: 'Maven, npm',
        resetButtonLabel: 'Clear all',
      });
      expect(findOverrideDays(0).props('value')).toBe('7');
      expect(wrapper.emitted('changed')).toBeUndefined();
    });

    it('keeps selected ecosystems available and excludes those used by another row', () => {
      expect(
        findEcosystem(0)
          .props('items')
          .map(({ value }) => value),
      ).toEqual([
        'maven',
        'npm',
        'gem',
        'composer',
        'conan',
        'golang',
        'nuget',
        'cargo',
        'swift',
        'pub',
      ]);
    });

    it('writes one entry per selected ecosystem and preserves other rule properties', async () => {
      await findEcosystem(0).vm.$emit('select', ['maven', 'npm', 'gem']);

      expect(lastEmittedRule()).toEqual({
        ...rule,
        denied: [
          rule.denied[0],
          rule.denied[1],
          rule.denied[2],
          { newer_than: 7, purl_type: 'gem' },
          rule.denied[3],
        ],
      });
    });

    it('updates every selected ecosystem without merging rows with matching days', async () => {
      const daysInput = findOverrideDays(0).element;
      const secondDaysInput = findOverrideDays(1).element;
      await findOverrideDays(0).vm.$emit('input', '14');

      expect(lastEmittedRule().denied).toEqual([
        { newer_than: 3 },
        { newer_than: 14, purl_type: 'maven' },
        { newer_than: 14, purl_type: 'npm' },
        { newer_than: 14, purl_type: 'pypi' },
      ]);
      expect(findOverrideRows()).toHaveLength(2);
      expect(findEcosystem(0).props('selected')).toEqual(['maven', 'npm']);
      expect(findEcosystem(1).props('selected')).toEqual(['pypi']);
      expect(findOverrideDays(0).element).toBe(daysInput);
      expect(findOverrideDays(1).element).toBe(secondDaysInput);
    });

    it('writes the corrected days to every entry in the group', async () => {
      await findOverrideDays(0).vm.$emit('input', '400');

      expect(lastEmittedRule().denied).toEqual([
        rule.denied[0],
        { newer_than: 365, purl_type: 'maven' },
        { newer_than: 365, purl_type: 'npm' },
        rule.denied[3],
      ]);
    });

    it('deselects one ecosystem and makes it available to other rows', async () => {
      await findEcosystem(0).vm.$emit('select', ['npm']);

      expect(lastEmittedRule().denied).toEqual([rule.denied[0], rule.denied[2], rule.denied[3]]);
      expect(findEcosystem(1).props('items')).toContainEqual({ value: 'maven', text: 'Maven' });
    });

    it('removes every entry belonging to the removed row', async () => {
      await findRemoveOverride(0).vm.$emit('click');

      expect(lastEmittedRule().denied).toEqual([rule.denied[0], rule.denied[3]]);
      expect(findOverrideRows()).toHaveLength(1);
      expect(findEcosystem(0).props('selected')).toEqual(['pypi']);
    });

    describe('when clearing all selections', () => {
      beforeEach(async () => {
        await findEcosystem(0).vm.$emit('reset');
      });

      it('removes only that row’s entries and retains its days for reselection', () => {
        expect(lastEmittedRule().denied).toEqual([rule.denied[0], rule.denied[3]]);
        expect(findOverrideRows()).toHaveLength(2);
        expect(findEcosystem(0).props('selected')).toEqual([]);
        expect(findEcosystem(0).props('toggleText')).toBe('Select ecosystems');
        expect(findOverrideDays(0).props('value')).toBe('7');
        expect(findAddOverride().exists()).toBe(false);
      });

      it('allows choosing several replacements with the retained limit', async () => {
        await findEcosystem(0).vm.$emit('select', ['gem', 'cargo']);

        expect(lastEmittedRule().denied).toEqual([
          { newer_than: 3 },
          { newer_than: 7, purl_type: 'gem' },
          { newer_than: 7, purl_type: 'cargo' },
          { newer_than: 14, purl_type: 'pypi' },
        ]);
        expect(findAddOverride().exists()).toBe(true);
      });

      it('retains the cleared row through global-limit and exception edits', async () => {
        await findDaysInput().vm.$emit('input', '5');
        await wrapper.findComponent(NameListTextarea).vm.$emit('input', ['pkg:npm/another-lib']);

        expect(findEcosystem(0).props('selected')).toEqual([]);
        expect(findOverrideDays(0).props('value')).toBe('7');
        expect(lastEmittedRule().denied).toEqual([{ newer_than: 5 }, rule.denied[3]]);
      });
    });

    describe('when a YAML edit replaces the rule', () => {
      beforeEach(async () => {
        await wrapper.setProps({
          initRule: {
            ...rule,
            id: 'rule_2',
            denied: [
              { newer_than: 2, purl_type: 'gem' },
              { newer_than: 2, purl_type: 'cargo' },
            ],
          },
        });
      });

      it('rebuilds the rows from the new YAML', () => {
        expect(findOverrideRows()).toHaveLength(1);
        expect(findEcosystem(0).props('selected')).toEqual(['gem', 'cargo']);
        expect(findOverrideDays(0).props('value')).toBe('2');
        expect(findDaysInput().props('value')).toBe('');
      });
    });

    describe('when an external edit changes limits without replacing the rule id', () => {
      beforeEach(async () => {
        await wrapper.setProps({
          initRule: { ...rule, denied: [{ newer_than: 21, purl_type: 'cargo' }] },
        });
      });

      it('replaces the old grouped limits', () => {
        expect(findOverrideRows()).toHaveLength(1);
        expect(findEcosystem(0).props('selected')).toEqual(['cargo']);
        expect(findOverrideDays(0).props('value')).toBe('21');
        expect(findDaysInput().props('value')).toBe('');
        expect(wrapper.emitted('changed')).toBeUndefined();
      });
    });

    describe('when a YAML edit clears the denied property', () => {
      beforeEach(async () => {
        await wrapper.setProps({ initRule: { ...rule, id: 'rule_2', denied: null } });
      });

      it('clears the old limits and allows entering a new global limit', async () => {
        expect(findOverrideRows()).toHaveLength(0);
        expect(findDaysInput().props('value')).toBe('');
        expect(wrapper.emitted('changed')).toBeUndefined();

        await findDaysInput().vm.$emit('input', '5');

        expect(lastEmittedRule()).toEqual({
          ...rule,
          id: 'rule_2',
          denied: [{ newer_than: 5 }],
        });
      });
    });

    describe('when a YAML edit regroups the same ecosystems', () => {
      beforeEach(async () => {
        await findOverrideDays(0).vm.$emit('input', '14');
        await wrapper.setProps({ initRule: { ...lastEmittedRule(), id: 'rule_from_yaml' } });
      });

      it('groups the equal limits on reload', () => {
        expect(findOverrideRows()).toHaveLength(1);
        expect(findEcosystem(0).props('selected')).toEqual(['maven', 'npm', 'pypi']);
        expect(findOverrideDays(0).props('value')).toBe('14');
      });
    });
  });

  describe('when clearing the last ecosystem-only limit', () => {
    beforeEach(async () => {
      createWrapper({
        initRule: { ...defaultRule, denied: [{ newer_than: 7, purl_type: 'maven' }] },
        syncChanges: true,
      });
      await findEcosystem(0).vm.$emit('reset');
    });

    it('emits no limits while the row waits for an ecosystem', () => {
      expect(lastEmittedRule().denied).toEqual([]);
      expect(findEcosystem(0).props('selected')).toEqual([]);
    });

    it('shows an error because the rule has no limit', () => {
      expect(findDaysError().text()).toBe('Enter a whole number of days from 1 to 365.');
    });

    it('restores an ecosystem-only rule after reselection', async () => {
      await findEcosystem(0).vm.$emit('select', ['npm', 'pypi']);

      expect(lastEmittedRule().denied).toEqual([
        { newer_than: 7, purl_type: 'npm' },
        { newer_than: 7, purl_type: 'pypi' },
      ]);
      expect(findDaysError().exists()).toBe(false);
    });
  });

  describe('when removing a row while another row has no selection', () => {
    beforeEach(async () => {
      wrapper = mountExtended(AgeRuleBuilder, {
        attachTo: document.body,
        propsData: {
          initRule: {
            ...defaultRule,
            denied: [
              { newer_than: 3 },
              { newer_than: 7, purl_type: 'maven' },
              { newer_than: 14, purl_type: 'npm' },
            ],
          },
        },
        listeners: { changed: (initRule) => wrapper.setProps({ initRule }) },
      });

      await wrapper
        .findByTestId('age-override-row')
        .findByRole('combobox', { name: 'Ecosystem' })
        .trigger('click');
      await wrapper.findByRole('button', { name: 'Clear all' }).trigger('click');
      await wrapper.findByRole('button', { name: 'Remove npm' }).trigger('click');
    });

    it('focuses the remaining picker because the add button is unavailable', () => {
      expect(findAddOverride().exists()).toBe(false);
      expect(findOverrideRows()).toHaveLength(1);
      expect(findOverrideDays(0).element.value).toBe('7');
      expect(document.activeElement).toBe(
        wrapper.findByRole('combobox', { name: 'Ecosystem' }).element,
      );
    });
  });

  describe('with the default rule', () => {
    beforeEach(() => {
      createWrapper();
    });

    it('renders the blurb', () => {
      expect(wrapper.findByTestId('age-blurb').text()).toBe(
        'Filter out versions you consider too new to trust.',
      );
    });

    it('shows the three-day limit for every ecosystem', () => {
      expect(findDaysInput().props('value')).toBe('3');
      expect(wrapper.findByTestId('age-limit-field').text()).toContain(
        'All ecosystems published less than',
      );
    });

    it('explains how the limit is counted and what it blocks', () => {
      expect(wrapper.findComponent(HelpPopover).props('options')).toEqual({
        content:
          "Counted from the day the version was published. A newer version is blocked when it's downloaded.",
      });
    });

    it('shows no ecosystem rows or missing-limit hint', () => {
      expect(findOverrideRows()).toHaveLength(0);
      expect(findNoGlobalHint().exists()).toBe(false);
    });

    it('offers to add a different limit', () => {
      expect(findAddOverride().text()).toBe('Add a different limit');
    });
  });

  describe('when the days input changes', () => {
    const rule = {
      id: 'rule_1',
      type: 'age',
      denied: [{ newer_than: 3 }, { newer_than: 7, purl_type: 'maven' }],
      exceptions: [{ purl: 'pkg:npm/my-lib' }],
    };

    beforeEach(() => {
      createWrapper({ initRule: rule });
    });

    it('writes a whole number and keeps overrides, exceptions and the id', () => {
      findDaysInput().vm.$emit('input', ' 14 ');

      expect(emittedRule()).toEqual({
        ...rule,
        denied: [{ newer_than: 14 }, { newer_than: 7, purl_type: 'maven' }],
      });
    });

    it('corrects the shown value on blur', async () => {
      await findDaysInput().setValue('400');
      await findDaysInput().trigger('blur');

      expect(findDaysInput().element.value).toBe('365');
      expect(lastEmittedRule().denied[0]).toEqual({ newer_than: 365 });
    });
  });

  describe('when entering scientific notation in the global limit', () => {
    beforeEach(() => {
      createWrapper({
        initRule: {
          ...defaultRule,
          denied: [{ newer_than: 3 }, { newer_than: 7, purl_type: 'maven' }],
        },
        syncChanges: true,
      });
    });

    it.each`
      value      | days
      ${'1e2'}   | ${100}
      ${'4e2'}   | ${365}
      ${'2.5e0'} | ${2}
      ${'5e-1'}  | ${1}
    `('writes and displays $days days for "$value"', async ({ value, days }) => {
      const input = wrapper.findByRole('spinbutton', { name: 'Days for all ecosystems' });

      await input.setValue(value);
      expect(lastEmittedRule().denied[0].newer_than).toBe(days);

      await input.trigger('blur');
      expect(input.element.value).toBe(String(days));
      expect(lastEmittedRule().denied[0].newer_than).toBe(days);
    });
  });

  describe('when the YAML has a quoted number', () => {
    beforeEach(() => {
      createWrapper({ initRule: { type: 'age', denied: [{ newer_than: '5' }] } });
      findDaysInput().vm.$emit('input', '5');
    });

    it('writes a number once the user edits it', () => {
      expect(emittedRule().denied).toEqual([{ newer_than: 5 }]);
    });
  });

  describe.each([
    [500, 365],
    [0, 1],
    [2.5, 2],
    ['5', 5],
    ['', 3],
    [null, 3],
  ])('when YAML supplies the invalid global limit %p', (value, corrected) => {
    beforeEach(() => {
      createWrapper({
        initRule: { ...defaultRule, denied: [{ newer_than: value }] },
        syncChanges: true,
      });
    });

    it('labels the invalid field without rewriting the YAML', () => {
      const error = wrapper.findByTestId('age-days-error');

      expect(error.text()).toBe('Enter a whole number of days from 1 to 365.');
      expect(findDaysInput().attributes('aria-invalid')).toBe('true');
      expect(findDaysInput().attributes('aria-describedby')).toBe(error.attributes('id'));
      expect(wrapper.emitted('changed')).toBeUndefined();
    });

    it('corrects the underlying value on blur and clears the error', async () => {
      await findDaysInput().trigger('blur');

      expect(lastEmittedRule().denied).toEqual([{ newer_than: corrected }]);
      expect(findDaysInput().element.value).toBe(String(corrected));
      expect(wrapper.findByTestId('age-days-error').exists()).toBe(false);
      expect(findDaysInput().attributes('aria-invalid')).not.toBe('true');
      expect(findDaysInput().attributes('aria-describedby')).toBeUndefined();
    });
  });

  describe('when the user clears a rule with no ecosystem limits', () => {
    beforeEach(async () => {
      createWrapper({
        initRule: { ...defaultRule, denied: [{ newer_than: 7 }] },
        syncChanges: true,
      });
      await findDaysInput().setValue('');
    });

    it('keeps the limit while the field is empty', () => {
      expect(wrapper.emitted('changed')).toBeUndefined();
    });

    it('puts the default back on blur', async () => {
      await findDaysInput().trigger('blur');

      expect(findDaysInput().element.value).toBe('3');
      expect(lastEmittedRule().denied).toEqual([{ newer_than: 3 }]);
    });
  });

  describe('when the rule has only ecosystem limits', () => {
    const rule = {
      type: 'age',
      denied: [
        { newer_than: 7, purl_type: 'maven' },
        { newer_than: 1, purl_type: 'npm' },
      ],
    };

    beforeEach(() => {
      createWrapper({ initRule: rule });
    });

    it('leaves the days input empty after blur', async () => {
      await findDaysInput().trigger('blur');

      expect(findDaysInput().element.value).toBe('');
      expect(wrapper.emitted('changed')).toBeUndefined();
    });

    it('says other ecosystems are not checked', () => {
      expect(findNoGlobalHint().text()).toBe('Ecosystems without their own limit are not checked.');
    });

    it('shows a row for each ecosystem limit', () => {
      expect(findOverrideRows()).toHaveLength(2);
      expect(findEcosystem(0).props('toggleText')).toBe('Maven');
      expect(findOverrideDays(0).props('value')).toBe('7');
      expect(findEcosystem(1).props('toggleText')).toBe('npm');
      expect(findOverrideDays(1).props('value')).toBe('1');
    });

    describe('when the user removes the last ecosystem limit', () => {
      beforeEach(async () => {
        await wrapper.setProps({ initRule: { ...rule, denied: [rule.denied[0]] } });
        findRemoveOverride(0).vm.$emit('click');
        await wrapper.setProps({ initRule: emittedRule() });
      });

      it('brings back the default limit for every ecosystem', () => {
        expect(emittedRule().denied).toEqual([{ newer_than: 3 }]);
        expect(findDaysInput().props('value')).toBe('3');
      });
    });

    it('does not emit until the user types a limit', () => {
      expect(wrapper.emitted('changed')).toBeUndefined();
    });

    describe('when the user types a limit', () => {
      beforeEach(() => {
        findDaysInput().vm.$emit('input', '5');
      });

      it('adds the limit for every ecosystem first, before the ecosystem limits', () => {
        expect(emittedRule().denied).toEqual([{ newer_than: 5 }, ...rule.denied]);
      });

      describe('when the user clears it again', () => {
        beforeEach(async () => {
          await wrapper.setProps({ initRule: emittedRule() });
          findDaysInput().vm.$emit('input', '');
          await wrapper.setProps({ initRule: lastEmittedRule() });
        });

        it('restores the ecosystem-only rule', () => {
          expect(lastEmittedRule()).toEqual(rule);
        });

        it('shows the missing-limit hint', () => {
          expect(findNoGlobalHint().exists()).toBe(true);
        });
      });
    });
  });

  describe('when the limit for every ecosystem comes after an ecosystem limit', () => {
    const rule = {
      type: 'age',
      denied: [{ newer_than: 7, purl_type: 'maven' }, { newer_than: 3 }],
    };

    beforeEach(() => {
      createWrapper({ initRule: rule });
      findDaysInput().vm.$emit('input', '');
    });

    it('removes only that limit and keeps the ecosystem limit', () => {
      expect(emittedRule().denied).toEqual([{ newer_than: 7, purl_type: 'maven' }]);
    });
  });

  describe('ecosystem limits', () => {
    const rule = {
      id: 'rule_1',
      type: 'age',
      denied: [
        { newer_than: 3 },
        { newer_than: 7, purl_type: 'maven' },
        { newer_than: 1, purl_type: 'npm' },
      ],
      exceptions: [{ purl: 'pkg:npm/my-lib' }],
    };

    beforeEach(() => {
      createWrapper({ initRule: rule });
    });

    it('offers only ecosystems no other row uses', () => {
      const offered = findEcosystem(0)
        .props('items')
        .map(({ value }) => value);

      expect(offered).toContain('maven');
      expect(offered).toContain('pypi');
      expect(offered).not.toContain('npm');
    });

    it('writes a new ecosystem to its own entry', () => {
      findEcosystem(0).vm.$emit('select', ['pypi']);

      expect(emittedRule()).toEqual({
        ...rule,
        denied: [rule.denied[0], { newer_than: 7, purl_type: 'pypi' }, rule.denied[2]],
      });
    });

    it('removes only that entry', () => {
      findRemoveOverride(0).vm.$emit('click');

      expect(emittedRule()).toEqual({ ...rule, denied: [rule.denied[0], rule.denied[2]] });
    });

    it('adds a row for the first unused ecosystem starting at 1 day', () => {
      findAddOverride().vm.$emit('click');

      expect(emittedRule().denied).toEqual([...rule.denied, { newer_than: 1, purl_type: 'pypi' }]);
    });

    describe('when every ecosystem has a limit', () => {
      beforeEach(() => {
        createWrapper({
          initRule: {
            type: 'age',
            denied: Object.keys(AGE_PURL_TYPE_LABELS).map((purlType) => ({
              newer_than: 3,
              purl_type: purlType,
            })),
          },
        });
      });

      it('hides the add button', () => {
        expect(findAddOverride().exists()).toBe(false);
      });
    });
  });

  describe('when the exceptions input changes', () => {
    beforeEach(() => {
      createWrapper();
      wrapper.findComponent(NameListTextarea).vm.$emit('input', ['pkg:npm/lodash']);
    });

    it('writes package URL exceptions and keeps the limits', () => {
      expect(emittedRule()).toEqual({ ...defaultRule, exceptions: [{ purl: 'pkg:npm/lodash' }] });
    });
  });

  describe('when the rule changes with the exceptions input mounted', () => {
    beforeEach(() => {
      createWrapper({ stubs: { NameListTextarea } });
    });

    describe('when a YAML edit replaces the rule with a new id', () => {
      beforeEach(async () => {
        await wrapper.setProps({
          initRule: { ...defaultRule, id: 'rule_2', exceptions: [{ purl: 'pkg:npm/lodash' }] },
        });
      });

      it('shows the new exceptions', () => {
        expect(findExceptionsInput().props('value')).toBe('pkg:npm/lodash');
      });

      describe('when the user adds another', () => {
        beforeEach(() => {
          findExceptionsInput().vm.$emit('input', 'pkg:npm/lodash, pkg:npm/react');
        });

        it('keeps both exceptions', () => {
          expect(emittedRule().exceptions).toEqual([
            { purl: 'pkg:npm/lodash' },
            { purl: 'pkg:npm/react' },
          ]);
        });
      });
    });

    describe('when a form edit keeps the id', () => {
      beforeEach(async () => {
        findExceptionsInput().vm.$emit('input', 'pkg:npm/lodash, ');
        await wrapper.setProps({ initRule: emittedRule() });
      });

      it('keeps what the user is typing', () => {
        expect(findExceptionsInput().props('value')).toBe('pkg:npm/lodash, ');
      });
    });
  });
});

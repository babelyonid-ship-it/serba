import { GlButton, GlCollapsibleListbox, GlFormInput, GlSprintf } from '@gitlab/ui';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import AgeOverrideRow from 'ee/security_orchestration/components/policy_editor/dependency_firewall/rule/age_override_row.vue';

describe('AgeOverrideRow', () => {
  let wrapper;
  const defaultRow = {
    id: 'row-1',
    newer_than: 7,
    entries: [{ newer_than: 7, purl_type: 'maven' }],
  };
  const createComponent = ({ row = defaultRow, fullMount = false } = {}) => {
    const mount = fullMount ? mountExtended : shallowMountExtended;
    wrapper = mount(AgeOverrideRow, {
      ...(fullMount ? { attachTo: document.body } : { stubs: { GlSprintf, GlFormInput } }),
      propsData: { row, unusedPurlTypes: ['pypi', 'gem'] },
      listeners: { changed: (updated) => wrapper.setProps({ row: updated }) },
    });
  };
  const findPicker = () => wrapper.findComponent(GlCollapsibleListbox);
  const findDays = () => wrapper.findByRole('spinbutton');
  const lastEmittedRow = () => wrapper.emitted('changed').at(-1)[0];

  describe('with a selected ecosystem', () => {
    beforeEach(() => createComponent());

    it('renders a sentence and descriptive control labels', () => {
      expect(wrapper.text()).toContain('published less than');
      expect(wrapper.text()).toContain('days ago');
      expect(findDays().attributes('aria-label')).toBe('Days for Maven');
      expect(wrapper.findByTestId('age-override-remove').attributes('aria-label')).toBe(
        'Remove Maven',
      );
    });

    it('offers selected and unused ecosystems in the configured order', () => {
      expect(findPicker().props('items')).toEqual([
        { value: 'maven', text: 'Maven' },
        { value: 'pypi', text: 'PyPI' },
        { value: 'gem', text: 'RubyGems' },
      ]);
      expect(findPicker().props('toggleText')).toBe('Maven');
    });

    it('keeps the limit until blur after the input is cleared', async () => {
      await findDays().setValue('');

      expect(wrapper.emitted('changed')).toBeUndefined();
      expect(findDays().element.value).toBe('');

      await findDays().trigger('blur');

      expect(lastEmittedRow()).toEqual({
        id: 'row-1',
        newer_than: 1,
        entries: [{ newer_than: 1, purl_type: 'maven' }],
      });
      expect(findDays().element.value).toBe('1');
      expect(wrapper.text()).toContain('day ago');
      expect(wrapper.text()).not.toContain('days ago');
    });

    it('emits removal without changing its row', async () => {
      await wrapper.findComponent(GlButton).vm.$emit('click');

      expect(wrapper.emitted('remove')).toHaveLength(1);
      expect(wrapper.emitted('changed')).toBeUndefined();
    });
  });

  describe('with multiple selected ecosystems', () => {
    beforeEach(() => {
      createComponent({
        row: {
          ...defaultRow,
          entries: [...defaultRow.entries, { newer_than: 7, purl_type: 'npm', extra: 'retained' }],
        },
      });
    });

    it.each([
      ['2.5', 2],
      ['0', 1],
      ['-3', 1],
      ['400', 365],
      ['1e2', 100],
      ['4e2', 365],
      ['2.5e0', 2],
      ['5e-1', 1],
    ])('writes and displays %s as %s days for every ecosystem', async (value, days) => {
      await findDays().setValue(value);
      await findDays().trigger('blur');

      expect(findDays().element.value).toBe(String(days));
      expect(lastEmittedRow()).toEqual({
        id: 'row-1',
        newer_than: days,
        entries: [
          { newer_than: days, purl_type: 'maven' },
          { newer_than: days, purl_type: 'npm', extra: 'retained' },
        ],
      });
    });
  });

  describe('with an unknown ecosystem from YAML', () => {
    beforeEach(() => {
      createComponent({
        row: { ...defaultRow, entries: [{ newer_than: 7, purl_type: 'hex' }] },
      });
    });

    it('retains the unknown ecosystem as a selectable, labelled option', () => {
      expect(findPicker().props('toggleText')).toBe('hex');
      expect(findPicker().props('selected')).toEqual(['hex']);
      expect(findPicker().props('items')).toContainEqual({ value: 'hex', text: 'hex' });
      expect(findDays().attributes('aria-label')).toBe('Days for hex');
    });
  });

  describe.each([
    [500, 365],
    [0, 1],
    [2.5, 2],
    ['5', 5],
    ['', 1],
    [null, 1],
  ])('when YAML supplies the invalid ecosystem limit %p', (value, corrected) => {
    beforeEach(() => {
      createComponent({
        row: {
          ...defaultRow,
          newer_than: value,
          entries: [{ newer_than: value, purl_type: 'maven' }],
        },
      });
    });

    it('labels the invalid field without rewriting the YAML', () => {
      const error = wrapper.findByTestId('age-override-days-error');

      expect(error.text()).toBe('Enter a whole number of days from 1 to 365.');
      expect(findDays().attributes('aria-invalid')).toBe('true');
      expect(findDays().attributes('aria-describedby')).toBe(error.attributes('id'));
      expect(wrapper.emitted('changed')).toBeUndefined();
    });

    it('corrects the underlying value on blur and clears the error', async () => {
      await findDays().trigger('blur');

      expect(lastEmittedRow().entries).toEqual([{ newer_than: corrected, purl_type: 'maven' }]);
      expect(findDays().element.value).toBe(String(corrected));
      expect(wrapper.findByTestId('age-override-days-error').exists()).toBe(false);
      expect(findDays().attributes('aria-invalid')).not.toBe('true');
      expect(findDays().attributes('aria-describedby')).toBeUndefined();
    });
  });

  describe('when clearing the real ecosystem picker', () => {
    beforeEach(async () => {
      createComponent({ fullMount: true });
      await wrapper.findByRole('combobox', { name: 'Ecosystem' }).trigger('click');
      await wrapper.findByRole('button', { name: 'Clear all' }).trigger('click');
    });

    it('preserves the days and returns focus to the labelled empty picker', () => {
      expect(lastEmittedRow()).toEqual({ id: 'row-1', newer_than: 7, entries: [] });
      expect(findDays().element.value).toBe('7');
      expect(findDays().attributes('aria-label')).toBe('Days for selected ecosystems');
      expect(wrapper.findByRole('button', { name: 'Remove ecosystem limit' }).exists()).toBe(true);
      expect(document.activeElement).toBe(
        wrapper.findByRole('combobox', { name: 'Ecosystem' }).element,
      );
    });

    it('uses the retained days for a replacement ecosystem', async () => {
      await wrapper.findByRole('option', { name: 'PyPI' }).trigger('click');

      expect(lastEmittedRow()).toEqual({
        id: 'row-1',
        newer_than: 7,
        entries: [{ newer_than: 7, purl_type: 'pypi' }],
      });
    });
  });
});

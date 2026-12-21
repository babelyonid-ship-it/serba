import { nextTick } from 'vue';
import { GlCollapsibleListbox } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import PanelSeverityFilter from 'ee/security_dashboard/components/panels/panel_severity_filter.vue';
import { ALL_ID } from 'ee/security_dashboard/components/shared/filtered_search/constants';
import { SEVERITY_LEVELS } from 'ee/security_dashboard/constants';

const SEVERITY_OPTIONS = Object.keys(SEVERITY_LEVELS).map((key) => key.toUpperCase());

describe('PanelSeverityFilter', () => {
  let wrapper;

  const createComponent = ({ props = {} } = {}) => {
    wrapper = shallowMountExtended(PanelSeverityFilter, {
      propsData: {
        value: [],
        ...props,
      },
    });
  };

  const findListbox = () => wrapper.findComponent(GlCollapsibleListbox);

  it('has correct props for the listbox', () => {
    createComponent();

    expect(findListbox().props()).toMatchObject({
      block: true,
      multiple: true,
      size: 'small',
    });
  });

  it.each(SEVERITY_OPTIONS)('shows "%s" severity option', (severity) => {
    createComponent();

    const items = findListbox().props('items');

    expect(items).toHaveLength(SEVERITY_OPTIONS.length + 1); // +1 for "All severities"
    expect(items[0]).toEqual({ value: ALL_ID, text: 'All severities' });

    const severityIndex = SEVERITY_OPTIONS.indexOf(severity);
    expect(items[severityIndex + 1].value).toBe(severity); // +1 for "All severities"
  });

  describe('when the given value is empty', () => {
    beforeEach(() => {
      createComponent({ props: { value: [] } });
    });

    it('selects "All severities" by default', () => {
      expect(findListbox().props('selected')).toEqual([ALL_ID]);
    });
  });

  describe('when the given value is not empty', () => {
    let value;

    beforeEach(() => {
      value = ['CRITICAL', 'HIGH'];
      createComponent({ props: { value } });
    });

    it('uses the given value', () => {
      expect(findListbox().props('selected')).toEqual(value);
    });
  });

  describe('when no specific severities are selected', () => {
    beforeEach(() => {
      createComponent();
    });

    it('shows "All severities" as toggle text', () => {
      expect(findListbox().props('toggleText')).toBe('All severities');
    });
  });

  describe('when a single severity is selected', () => {
    beforeEach(() => {
      createComponent({ props: { value: ['CRITICAL'] } });
    });

    it('shows specific severity names', () => {
      expect(findListbox().props('toggleText')).toBe('Critical');
    });
  });

  describe.each`
    severities                               | expectedText
    ${['CRITICAL', 'HIGH']}                  | ${'Critical +1 more'}
    ${['CRITICAL', 'HIGH', 'MEDIUM', 'LOW']} | ${'Critical +3 more'}
    ${SEVERITY_OPTIONS}                      | ${`Critical +${SEVERITY_OPTIONS.length - 1} more`}
  `('when multiple severities are selected: $severities', ({ severities, expectedText }) => {
    beforeEach(() => {
      createComponent({ props: { value: severities } });
    });

    it('shows multiple severity names with count', () => {
      expect(findListbox().props('toggleText')).toBe(expectedText);
    });
  });

  describe('when "All severities" is selected', () => {
    beforeEach(async () => {
      createComponent();
      findListbox().vm.$emit('select', ['CRITICAL', 'HIGH', ALL_ID]);
      await nextTick();
    });

    it('emits input with empty array', () => {
      expect(wrapper.emitted('input')).toEqual([[[]]]);
    });
  });

  describe('when specific severities are selected', () => {
    let selection;

    beforeEach(async () => {
      createComponent();
      selection = ['CRITICAL', 'HIGH'];
      findListbox().vm.$emit('select', selection);
      await nextTick();
    });

    it('emits input with filtered values', () => {
      expect(wrapper.emitted('input')).toEqual([[selection]]);
    });
  });

  it('filters out ALL_ID from emitted values', async () => {
    createComponent();

    const selection = ['CRITICAL', ALL_ID, 'HIGH'];

    findListbox().vm.$emit('select', selection);
    await nextTick();

    expect(wrapper.emitted('input')).toEqual([[['CRITICAL', 'HIGH']]]);
  });

  describe('when "All severities" is selected last in the selection', () => {
    beforeEach(async () => {
      createComponent();
      findListbox().vm.$emit('select', ['CRITICAL', ALL_ID]);
      await nextTick();
    });

    it('emits input with empty array', () => {
      expect(wrapper.emitted('input')).toEqual([[[]]]);
    });
  });
});

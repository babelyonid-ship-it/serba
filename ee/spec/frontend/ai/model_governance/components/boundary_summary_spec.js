import { GlBadge } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import BoundarySummary from 'ee/ai/model_governance/components/boundary_summary.vue';

const blocked = (rule) => ({ status: 'BLOCKED', rule, setBy: 'acme' });
const allowed = { status: 'ALLOWED', rule: null, setBy: null };

describe('BoundarySummary', () => {
  let wrapper;

  const createComponent = (results) => {
    wrapper = shallowMountExtended(BoundarySummary, { propsData: { results } });
  };

  it('shows the allowed count in a badge, then the non-zero counts by rule in a fixed order', () => {
    createComponent({
      a: blocked('boundary.model'),
      b: blocked('boundary.family'),
      c: blocked('boundary.provenance'),
      d: blocked('boundary.provenance'),
      e: allowed,
    });

    expect(wrapper.findComponent(GlBadge).text()).toBe('1 of 5 models allowed');
    expect(wrapper.findAll('span:not([aria-hidden])').wrappers.map((part) => part.text())).toEqual([
      '2 models excluded by provenance',
      '1 model blocked by family',
      '1 model blocked one by one',
    ]);
  });

  it.each`
    rule                     | one                                   | two
    ${'boundary.provenance'} | ${'1 model excluded by provenance'}   | ${'2 models excluded by provenance'}
    ${'boundary.provider'}   | ${'1 model with no allowed provider'} | ${'2 models with no allowed provider'}
    ${'boundary.family'}     | ${'1 model blocked by family'}        | ${'2 models blocked by family'}
    ${'boundary.model'}      | ${'1 model blocked one by one'}       | ${'2 models blocked one by one'}
  `('counts $rule in the singular and the plural', ({ rule, one, two }) => {
    createComponent({ a: blocked(rule) });

    expect(wrapper.findAll('span:not([aria-hidden])').at(0).text()).toBe(one);

    createComponent({ a: blocked(rule), b: blocked(rule) });

    expect(wrapper.findAll('span:not([aria-hidden])').at(0).text()).toBe(two);
  });

  describe('when nothing is blocked', () => {
    it('shows only the badge', () => {
      createComponent({ a: allowed });

      expect(wrapper.text()).toBe('1 of 1 model allowed');
    });
  });
});

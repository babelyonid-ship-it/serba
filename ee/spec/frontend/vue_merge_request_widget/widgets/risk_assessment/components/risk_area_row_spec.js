import { GlBadge, GlIcon } from '@gitlab/ui';
import { nextTick } from 'vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import RiskAreaRow from 'ee/vue_merge_request_widget/widgets/risk_assessment/components/risk_area_row.vue';
import { makeArea } from '../mock_data';

describe('RiskAreaRow', () => {
  let wrapper;

  const createComponent = (overrides = {}) => {
    wrapper = shallowMountExtended(RiskAreaRow, {
      propsData: { area: makeArea(overrides) },
      directives: { GlTooltip: createMockDirective('gl-tooltip') },
    });
  };

  const findToggle = () => wrapper.findComponentByTestId('risk-area-toggle');
  const findDetails = () => wrapper.findByTestId('risk-area-details');

  const expand = async () => {
    findToggle().vm.$emit('click');
    await nextTick();
  };

  it('shows the level, name and reason, with the details closed', () => {
    createComponent({ name: 'Auth & Sessions' });

    expect(wrapper.findComponent(GlBadge).props('variant')).toBe('danger');
    expect(wrapper.findComponent(GlBadge).text()).toBe('High');
    expect(wrapper.text()).toContain('Auth & Sessions');
    expect(wrapper.text()).toContain('Adds a nullable column.');
    expect(findToggle().attributes()).toMatchObject({
      'aria-expanded': 'false',
      'aria-label': 'Show details for Auth & Sessions',
      title: 'Show details for Auth & Sessions',
    });
    expect(getBinding(findToggle().element, 'gl-tooltip')).toBeDefined();
    expect(findDetails().isVisible()).toBe(false);
  });

  it('opens the details with the defining layer and the file count', async () => {
    createComponent({ layer: 'GROUP', filesCount: 1 });
    await expand();

    expect(findToggle().attributes()).toMatchObject({
      'aria-expanded': 'true',
      'aria-label': 'Hide details for db',
      'aria-controls': findDetails().attributes('id'),
    });
    expect(findDetails().text()).toContain('Defined in the group criteria.');
    expect(findDetails().text()).toContain('1 file');
  });

  it.each`
    case                             | area                                                  | note                                                                                    | warns
    ${'raised by the minimum level'} | ${{ assessedRiskLevel: 'MEDIUM', riskLevel: 'HIGH' }} | ${'GitLab Duo assessed it as Medium. The minimum level of the area raises it to High.'} | ${false}
    ${'fail closed'}                 | ${{ assessedRiskLevel: null, riskLevel: 'CRITICAL' }} | ${"GitLab Duo didn't return a risk level, so this area is set to the highest level."}   | ${true}
  `('explains a level that is $case', async ({ area, note, warns }) => {
    createComponent(area);
    await expand();

    expect(findDetails().text()).toContain(note);
    expect(findDetails().findComponent(GlIcon).exists()).toBe(warns);
  });

  describe('when the area has no file count', () => {
    beforeEach(async () => {
      createComponent({ filesCount: null });
      await expand();
    });

    it('leaves out the file count', () => {
      expect(findDetails().text()).not.toContain('file');
    });
  });
});

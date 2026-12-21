import { GlDashboardPanel } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import ProjectComplianceCard from 'ee/ai/governance/components/dashboard/cards/project_compliance_card.vue';

describe('ProjectComplianceCard', () => {
  let wrapper;

  const findFrameworks = () => wrapper.findAllByTestId('project-compliance-framework');

  beforeEach(() => {
    wrapper = mountExtended(ProjectComplianceCard);
  });

  it('renders a dashboard panel titled Project compliance', () => {
    expect(wrapper.findComponent(GlDashboardPanel).props('title')).toBe('Project compliance');
  });

  it('lists each framework with how many projects pass', () => {
    expect(
      findFrameworks().wrappers.map((framework) =>
        framework.findAll('p').wrappers.map((line) => line.text()),
      ),
    ).toEqual([
      ['EU AI Act', 'Projects passing: 8 of 9'],
      ['NIST AI RMF', 'Projects passing: 6 of 9'],
    ]);
  });

  it('sizes the passing part of each bar to the share of passing projects', () => {
    const passing = findFrameworks().at(0).find('.gl-bg-green-500');

    expect(passing.attributes('style')).toContain('width: 88.88');
  });

  it('notes where the results come from', () => {
    expect(wrapper.text()).toContain('Set by AI compliance frameworks');
  });
});

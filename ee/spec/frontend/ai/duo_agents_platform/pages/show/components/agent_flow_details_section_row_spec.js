import { GlLink, GlSkeletonLoader } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createMockDirective } from 'helpers/vue_mock_directive';
import AgentFlowDetailsSectionRow from 'ee/ai/duo_agents_platform/pages/show/components/agent_flow_details_section_row.vue';

describe('AgentFlowDetailsSectionRow', () => {
  let wrapper;

  const createComponent = (props = {}) => {
    wrapper = shallowMountExtended(AgentFlowDetailsSectionRow, {
      propsData: {
        row: { label: 'Flow', text: 'Software development', link: '/flows/1' },
        ...props,
      },
      directives: { GlTooltip: createMockDirective('gl-tooltip') },
    });
  };

  const findValue = () => wrapper.findByTestId('detail-value');

  it('renders the label as a term', () => {
    createComponent();

    expect(wrapper.find('dt').text()).toBe('Flow');
  });

  it('links the value', () => {
    createComponent();

    expect(findValue().findComponent(GlLink).attributes('href')).toBe('/flows/1');
    expect(findValue().text()).toBe('Software development');
  });

  describe('when loading', () => {
    beforeEach(() => {
      createComponent({ isLoading: true });
    });

    it('shows a skeleton instead of the value', () => {
      expect(wrapper.findComponent(GlSkeletonLoader).exists()).toBe(true);
      expect(findValue().exists()).toBe(false);
    });
  });

  describe('with CI jobs in a read-only session', () => {
    beforeEach(() => {
      createComponent({
        row: { label: 'CI jobs', type: 'jobItems', jobItems: [] },
        isReadOnlySession: true,
      });
    });

    it('says the jobs do not apply', () => {
      expect(findValue().text()).toBe('Not applicable');
    });
  });
});

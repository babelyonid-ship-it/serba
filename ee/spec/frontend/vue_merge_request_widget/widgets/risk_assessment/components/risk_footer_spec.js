import { GlLink, GlPopover } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import RiskFooter from 'ee/vue_merge_request_widget/widgets/risk_assessment/components/risk_footer.vue';
import TimeAgoTooltip from '~/vue_shared/components/time_ago_tooltip.vue';

describe('RiskFooter', () => {
  let wrapper;

  const criteriaFile = (overrides = {}) => ({
    layer: 'PROJECT',
    commitSha: '89abcdef0123456789abcdef0123456789abcdef',
    webPath:
      '/group/criteria/-/blob/89abcdef0123456789abcdef0123456789abcdef/.gitlab/duo/mr-risk-assessment-criteria.yaml',
    ...overrides,
  });

  const createComponent = (props = {}) => {
    wrapper = shallowMountExtended(RiskFooter, {
      propsData: {
        projectPath: 'group/proj',
        headSha: 'a1b2c3d4e5f60718293a4b5c6d7e8f9012345678',
        completedAt: '2026-11-17T10:00:00Z',
        criteriaFiles: [criteriaFile()],
        ...props,
      },
    });
  };

  const findLinks = () => wrapper.findByTestId('risk-about').findAllComponents(GlLink);

  it('opens on hover and focus, inside a container that keyboard users can tab into', () => {
    createComponent();

    expect(wrapper.findComponent(GlPopover).props()).toMatchObject({
      triggers: 'hover focus',
      container: wrapper.attributes('id'),
    });
  });

  it('links the assessed commit and the criteria file of each layer', () => {
    createComponent();

    expect(findLinks().wrappers.map((link) => [link.text(), link.attributes('href')])).toEqual([
      ['a1b2c3d4', '/group/proj/-/commit/a1b2c3d4e5f60718293a4b5c6d7e8f9012345678'],
      [
        'Project criteria at 89abcdef',
        '/group/criteria/-/blob/89abcdef0123456789abcdef0123456789abcdef/.gitlab/duo/mr-risk-assessment-criteria.yaml',
      ],
    ]);
    expect(wrapper.findComponent(TimeAgoTooltip).props('time')).toBe('2026-11-17T10:00:00Z');
  });

  describe('when the user cannot read their project', () => {
    beforeEach(() => {
      createComponent({ criteriaFiles: [criteriaFile({ layer: 'INSTANCE', webPath: null })] });
    });

    it('names the criteria file without a link', () => {
      expect(findLinks()).toHaveLength(1);
      expect(wrapper.findByTestId('risk-about').text()).toContain('Instance criteria at 89abcdef');
    });
  });
});

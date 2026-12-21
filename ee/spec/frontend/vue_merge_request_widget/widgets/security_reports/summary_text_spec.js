import { nextTick } from 'vue';
import { GlSprintf } from '@gitlab/ui';
import SummaryText from 'ee/vue_merge_request_widget/widgets/security_reports/summary_text.vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';

describe('MR Widget Security Reports - Summary Text', () => {
  let wrapper;

  const createComponent = ({ propsData = {} } = {}) => {
    wrapper = shallowMountExtended(SummaryText, {
      propsData: {
        totalNewVulnerabilities: 0,
        ...propsData,
      },
      stubs: { GlSprintf },
    });
  };

  describe('when is-loading is true', () => {
    beforeEach(async () => {
      createComponent({ propsData: { isLoading: true } });
      await nextTick();
    });

    it('should display a loading text', () => {
      expect(wrapper.findByText('Security scanning is loading').exists()).toBe(true);
    });
  });

  describe('when there are no new vulnerabilities', () => {
    beforeEach(async () => {
      createComponent();
      await nextTick();
    });

    it('should display a meaningful text', () => {
      expect(wrapper.html()).toBe(
        '<div>Security scanning detected no new potential vulnerabilities</div>',
      );
    });
  });

  describe('when there are new vulnerabilities', () => {
    beforeEach(async () => {
      createComponent({ propsData: { totalNewVulnerabilities: 5 } });
      await nextTick();
    });

    it('should display a meaningful text', () => {
      expect(wrapper.html()).toBe(
        '<div>Security scanning detected <strong>5</strong> new potential vulnerabilities</div>',
      );
    });
  });

  describe('when there are 25 new vulnerabilities and showAtLeastHint is true', () => {
    beforeEach(async () => {
      createComponent({ propsData: { totalNewVulnerabilities: 25, showAtLeastHint: true } });
      await nextTick();
    });

    it('should provide a ui hint', () => {
      expect(wrapper.html()).toBe(
        '<div>Security scanning detected <strong>at least</strong> <strong>25</strong> new potential vulnerabilities</div>',
      );
    });
  });

  describe('when there are 25 new vulnerabilities but showAtLeastHint is false', () => {
    beforeEach(async () => {
      createComponent({ propsData: { totalNewVulnerabilities: 25, showAtLeastHint: false } });
      await nextTick();
    });

    it('should not provide a ui hint', () => {
      expect(wrapper.html()).toBe(
        '<div>Security scanning detected <strong>25</strong> new potential vulnerabilities</div>',
      );
    });
  });

  describe('when error property is true', () => {
    beforeEach(() => {
      createComponent({ propsData: { error: true, scanner: 'Container Scanning' } });
    });

    it('should display an error message', () => {
      expect(wrapper.findByText('Container Scanning: Loading resulted in an error').exists()).toBe(
        true,
      );
    });
  });

  it.each`
    totalNewVulnerabilities | showAtLeastHint | expected
    ${3}                    | ${false}        | ${'<div>SAST detected <strong>3</strong> potential vulnerabilities for the source branch only</div>'}
    ${25}                   | ${true}         | ${'<div>SAST detected <strong>at least</strong> <strong>25</strong> potential vulnerabilities for the source branch only</div>'}
  `(
    'shows $totalNewVulnerabilities findings for the source branch only',
    ({ totalNewVulnerabilities, showAtLeastHint, expected }) => {
      createComponent({
        propsData: {
          totalNewVulnerabilities,
          showAtLeastHint,
          scanner: 'SAST',
          sourceBranchOnly: true,
        },
      });

      expect(wrapper.html()).toBe(expected);
    },
  );
});

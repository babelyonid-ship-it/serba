import { shallowMount } from '@vue/test-utils';
import { componentNames } from '~/ci/reports/components/issue_body';
import IssueStatusIcon from '~/ci/reports/components/issue_status_icon.vue';
import ReportItem from '~/ci/reports/components/report_item.vue';
import { STATUS_SUCCESS } from '~/ci/reports/constants';

describe('ReportItem', () => {
  describe('showReportSectionStatusIcon', () => {
    let wrapper;

    describe('when the prop is false', () => {
      beforeEach(() => {
        wrapper = shallowMount(ReportItem, {
          propsData: {
            issue: { foo: 'bar' },
            component: componentNames.CodequalityIssueBody,
            status: STATUS_SUCCESS,
            showReportSectionStatusIcon: false,
          },
        });
      });

      it('does not render CI Status Icon', () => {
        expect(wrapper.findComponent(IssueStatusIcon).exists()).toBe(false);
      });
    });

    describe('when the prop is not specified', () => {
      beforeEach(() => {
        wrapper = shallowMount(ReportItem, {
          propsData: {
            issue: { foo: 'bar' },
            component: componentNames.CodequalityIssueBody,
            status: STATUS_SUCCESS,
          },
        });
      });

      it('shows status icon', () => {
        expect(wrapper.findComponent(IssueStatusIcon).exists()).toBe(true);
      });
    });
  });
});

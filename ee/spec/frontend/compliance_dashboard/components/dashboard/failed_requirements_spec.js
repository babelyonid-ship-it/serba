import { shallowMount } from '@vue/test-utils';
import { GlEmptyState } from '@gitlab/ui';
import { GL_LIGHT } from '~/constants';
import FailedRequirements from 'ee/compliance_dashboard/components/dashboard/failed_requirements.vue';
import StatusChart from 'ee/compliance_dashboard/components/dashboard/components/status_chart.vue';

describe('Failed requirements panel', () => {
  let wrapper;
  let requirementsProp;

  function createComponent(requirements) {
    requirementsProp = {
      passed: 1,
      pending: 1,
      failed: 1,
      ...requirements,
    };

    wrapper = shallowMount(FailedRequirements, {
      propsData: {
        failedRequirements: requirementsProp,
        colorScheme: GL_LIGHT,
      },
    });
  }

  describe('when no requirements statuses are available', () => {
    beforeEach(() => {
      createComponent({ passed: 0, pending: 0, failed: 0 });
    });

    it('renders empty state', () => {
      expect(wrapper.findComponent(GlEmptyState).exists()).toBe(true);
    });
  });

  describe('when notApplicable is null and other counts are zero', () => {
    beforeEach(() => {
      createComponent({ passed: 0, pending: 0, failed: 0, notApplicable: null });
    });

    it('renders empty state', () => {
      expect(wrapper.findComponent(GlEmptyState).exists()).toBe(true);
    });
  });

  describe('when only not applicable requirements are available', () => {
    beforeEach(() => {
      createComponent({ passed: 0, pending: 0, failed: 0, notApplicable: 2 });
    });

    it('renders chart', () => {
      expect(wrapper.findComponent(GlEmptyState).exists()).toBe(false);
      expect(wrapper.findComponent(StatusChart).exists()).toBe(true);
    });
  });

  describe('when requirements are available', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders chart with correct props', () => {
      const chartProps = wrapper.findComponent(StatusChart).props();
      expect(chartProps).toStrictEqual(
        expect.objectContaining({
          colorScheme: GL_LIGHT,
          path: FailedRequirements.ROUTE_STANDARDS_ADHERENCE,
          data: requirementsProp,
        }),
      );
    });
  });
});

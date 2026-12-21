import { shallowMount } from '@vue/test-utils';
import HealthStatus from '~/work_items/list/components/health_status.vue';

const IssueHealthStatus = { template: '<div></div>', props: ['healthStatus'] };

describe('HealthStatus', () => {
  let wrapper;

  const issueWithHealthStatus = {
    healthStatus: 'onTrack',
  };

  const issueWithWidgetHealthStatus = {
    features: { healthStatus: { healthStatus: 'onTrack' } },
  };

  const issueWithoutHealthStatus = {};

  const findIssueHealthStatus = () => wrapper.findComponent(IssueHealthStatus);

  const mountComponent = ({ issue, hasIssuableHealthStatusFeature = false } = {}) =>
    shallowMount(HealthStatus, {
      provide: { hasIssuableHealthStatusFeature },
      propsData: { issue },
      stubs: { IssueHealthStatus },
    });

  describe('when hasIssuableHealthStatusFeature=false', () => {
    it('does not render IssueHealthStatus', () => {
      wrapper = mountComponent({
        issue: issueWithHealthStatus,
        hasIssuableHealthStatusFeature: false,
      });

      expect(findIssueHealthStatus().exists()).toBe(false);
    });
  });

  describe('when hasIssuableHealthStatusFeature=true', () => {
    describe('when healthStatus is defined on issue', () => {
      beforeEach(() => {
        wrapper = mountComponent({
          issue: issueWithHealthStatus,
          hasIssuableHealthStatusFeature: true,
        });
      });

      it('renders IssueHealthStatus', () => {
        expect(findIssueHealthStatus().props('healthStatus')).toBe('onTrack');
      });
    });

    describe('when healthStatus is defined on widget', () => {
      beforeEach(() => {
        wrapper = mountComponent({
          issue: issueWithWidgetHealthStatus,
          hasIssuableHealthStatusFeature: true,
        });
      });

      it('renders IssueHealthStatus', () => {
        expect(findIssueHealthStatus().props('healthStatus')).toBe('onTrack');
      });
    });

    describe('when no health status is defined', () => {
      beforeEach(() => {
        wrapper = mountComponent({
          issue: issueWithoutHealthStatus,
          hasIssuableHealthStatusFeature: true,
        });
      });

      it('does not render IssueHealthStatus', () => {
        expect(findIssueHealthStatus().exists()).toBe(false);
      });
    });
  });
});

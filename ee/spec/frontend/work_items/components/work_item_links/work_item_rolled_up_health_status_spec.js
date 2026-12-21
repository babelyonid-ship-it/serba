import { GlSprintf } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import WorkItemRolledUpHealthStatus from 'ee/work_items/components/work_item_links/work_item_rolled_up_health_status.vue';

import { mockRolledUpHealthStatus } from '../../mock_data';

describe('WorkItem Rolled up health data spec', () => {
  let wrapper;

  const createComponent = ({
    rolledUpHealthStatus = mockRolledUpHealthStatus,
    healthStatus = null,
  } = {}) => {
    wrapper = shallowMountExtended(WorkItemRolledUpHealthStatus, {
      propsData: {
        rolledUpHealthStatus,
        healthStatus,
      },
      stubs: {
        GlSprintf,
      },
    });
  };

  const findWrapper = () => wrapper.findByTestId('rolled-up-health-status-wrapper');
  const findElement = (dataTestid) => wrapper.findByTestId(dataTestid);
  const findButton = () => wrapper.find('button');

  describe('when the count of each status is 0', () => {
    beforeEach(() => {
      createComponent({
        rolledUpHealthStatus: mockRolledUpHealthStatus.map((healthStatus) => ({
          ...healthStatus,
          count: 0,
        })),
      });
    });

    it('does not render rolled up health status', () => {
      expect(findWrapper().exists()).toBe(false);
    });
  });

  describe('when at least one of the status count is greater than 0', () => {
    beforeEach(() => {
      createComponent({
        rolledUpHealthStatus: mockRolledUpHealthStatus.map((healthStatus, index) => ({
          ...healthStatus,
          count: index === 0 ? 1 : 0,
        })),
      });
    });

    it('renders the rolled up health status', () => {
      expect(findWrapper().exists()).toBe(true);
    });
  });

  it('the toggle button has the label "Health status"', () => {
    createComponent();

    expect(findButton().attributes('aria-label')).toBe('Health status');
  });

  describe('health status', () => {
    describe.each`
      healthStatusType    | healthStatusCount | label                | countDataTestId            | labelDataTestId
      ${'onTrack'}        | ${0}              | ${'items on track'}  | ${'on-track-count'}        | ${'on-track-info'}
      ${'onTrack'}        | ${1}              | ${'item on track'}   | ${'on-track-count'}        | ${'on-track-info'}
      ${'onTrack'}        | ${10}             | ${'items on track'}  | ${'on-track-count'}        | ${'on-track-info'}
      ${'atRisk'}         | ${0}              | ${'items at risk'}   | ${'at-risk-count'}         | ${'at-risk-info'}
      ${'atRisk'}         | ${1}              | ${'item at risk'}    | ${'at-risk-count'}         | ${'at-risk-info'}
      ${'atRisk'}         | ${10}             | ${'items at risk'}   | ${'at-risk-count'}         | ${'at-risk-info'}
      ${'needsAttention'} | ${0}              | ${'need attention'}  | ${'needs-attention-count'} | ${'needs-attention-info'}
      ${'needsAttention'} | ${1}              | ${'needs attention'} | ${'needs-attention-count'} | ${'needs-attention-info'}
      ${'needsAttention'} | ${10}             | ${'need attention'}  | ${'needs-attention-count'} | ${'needs-attention-info'}
    `(
      'when count of $healthStatusType is $healthStatusCount',
      ({ healthStatusType, healthStatusCount, label, countDataTestId, labelDataTestId }) => {
        beforeEach(() => {
          createComponent({
            rolledUpHealthStatus: mockRolledUpHealthStatus.map((healthStatus) => ({
              ...healthStatus,
              count:
                healthStatus.healthStatus === healthStatusType
                  ? healthStatusCount
                  : healthStatus.count,
            })),
          });
        });

        it('displays the correct values', () => {
          expect(findElement(countDataTestId).text()).toBe(`${healthStatusCount}`);
          expect(findElement(labelDataTestId).text()).toContain(label);
        });
      },
    );
  });
});

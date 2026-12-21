import { shallowMount } from '@vue/test-utils';
import { extendedWrapper } from 'helpers/vue_test_utils_helper';
import StatusCell from '~/ci/jobs_page/components/job_cells/status_cell.vue';
import { mockJobsNodes } from 'jest/ci/jobs_mock_data';

describe('Duration Cell', () => {
  let wrapper;

  const findJobDuration = () => wrapper.findByTestId('job-duration');
  const findJobFinishedTime = () => wrapper.findByTestId('job-finished-time');
  const findDurationIcon = () => wrapper.findComponentByTestId('duration-icon');
  const findFinishedTimeIcon = () => wrapper.findComponentByTestId('finished-time-icon');

  const createComponent = (props) => {
    wrapper = extendedWrapper(
      shallowMount(StatusCell, {
        propsData: {
          job: {
            id: mockJobsNodes[0].id,
            detailedStatus: mockJobsNodes[0].detailedStatus,
            ...props,
          },
        },
      }),
    );
  };

  describe('when no properties are present', () => {
    beforeEach(() => {
      createComponent();
    });

    it('does not display duration or finished time', () => {
      expect(findJobDuration().exists()).toBe(false);
      expect(findJobFinishedTime().exists()).toBe(false);
    });
  });

  describe('when the duration and finishedAt properties are present', () => {
    beforeEach(() => {
      createComponent({
        duration: 7,
        finishedAt: '2021-04-26T13:37:52Z',
      });
    });

    it('displays duration and finished time', () => {
      expect(findJobDuration().exists()).toBe(true);
      expect(findJobFinishedTime().exists()).toBe(true);
    });
  });

  describe('when the duration property is present', () => {
    beforeEach(() => {
      createComponent({ duration: 7 });
    });

    it('displays only the duration of the job', () => {
      expect(findJobDuration().exists()).toBe(true);
      expect(findJobFinishedTime().exists()).toBe(false);
    });
  });

  describe('when the finishedAt property is present', () => {
    beforeEach(() => {
      createComponent({ finishedAt: '2021-04-26T13:37:52Z' });
    });

    it('displays only the finished time of the job', () => {
      expect(findJobFinishedTime().exists()).toBe(true);
      expect(findJobDuration().exists()).toBe(false);
    });
  });

  it('displays icons for finished time and duration', () => {
    const props = {
      duration: 7,
      finishedAt: '2021-04-26T13:37:52Z',
    };

    createComponent(props);

    expect(findFinishedTimeIcon().props('name')).toBe('calendar');
    expect(findDurationIcon().props('name')).toBe('timer');
  });

  it('renders a tooltip explaining the duration', () => {
    createComponent({ duration: 7 });

    expect(findJobDuration().attributes('title')).toBe('Total time to run');
  });
});

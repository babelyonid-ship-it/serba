import {
  getAge,
  calculateDeploymentStatus,
  calculateStatefulSetStatus,
  calculateDaemonSetStatus,
  calculateJobStatus,
  calculateCronJobStatus,
  generateServicePortsString,
  getPodStatusText,
} from '~/kubernetes_dashboard/helpers/k8s_integration_helper';
import { useFakeDate } from 'helpers/fake_date';

describe('k8s_integration_helper', () => {
  describe('getAge', () => {
    useFakeDate(2023, 10, 23, 10, 10);

    describe.each`
      condition                          | measures     | timestamp                 | expected
      ${'timestamp > 1 day'}             | ${'days'}    | ${'2023-07-31T11:50:59Z'} | ${'114d'}
      ${'timestamp = 1 day'}             | ${'days'}    | ${'2023-11-21T11:50:59Z'} | ${'1d'}
      ${'1 day > timestamp > 1 hour'}    | ${'hours'}   | ${'2023-11-22T11:50:59Z'} | ${'22h'}
      ${'timestamp = 1 hour'}            | ${'hours'}   | ${'2023-11-23T08:50:59Z'} | ${'1h'}
      ${'1 hour > timestamp >1  minute'} | ${'minutes'} | ${'2023-11-23T09:50:59Z'} | ${'19m'}
      ${'timestamp = 1 minute'}          | ${'minutes'} | ${'2023-11-23T10:08:59Z'} | ${'1m'}
      ${'1 minute > timestamp'}          | ${'seconds'} | ${'2023-11-23T10:09:17Z'} | ${'43s'}
      ${'timestamp = 1 second'}          | ${'seconds'} | ${'2023-11-23T10:09:59Z'} | ${'1s'}
    `('when $condition', ({ measures, timestamp, expected }) => {
      it(`returns age in ${measures}`, () => {
        expect(getAge(timestamp)).toBe(expected);
      });
    });
  });

  describe('calculateDeploymentStatus', () => {
    const pending = {
      conditions: [
        { type: 'Available', status: 'False' },
        { type: 'Progressing', status: 'True' },
      ],
    };
    const ready = {
      conditions: [
        { type: 'Available', status: 'True' },
        { type: 'Progressing', status: 'False' },
      ],
    };
    const failed = {
      conditions: [
        { type: 'Available', status: 'False' },
        { type: 'Progressing', status: 'False' },
      ],
    };

    describe.each`
      condition                                        | status     | expected
      ${'Available is false and Progressing is true'}  | ${pending} | ${'Pending'}
      ${'Available is true and Progressing is false'}  | ${ready}   | ${'Ready'}
      ${'Available is false and Progressing is false'} | ${failed}  | ${'Failed'}
    `('when $condition', ({ status, expected }) => {
      it(`returns status as ${expected}`, () => {
        expect(calculateDeploymentStatus({ status })).toBe(expected);
      });
    });
  });

  describe('calculateStatefulSetStatus', () => {
    const ready = {
      status: { readyReplicas: 2 },
      spec: { replicas: 2 },
    };
    const failed = {
      status: { readyReplicas: 1 },
      spec: { replicas: 2 },
    };

    describe.each`
      condition                                                  | item      | expected
      ${'there are less readyReplicas than replicas in spec'}    | ${failed} | ${'Failed'}
      ${'there are the same amount of readyReplicas as in spec'} | ${ready}  | ${'Ready'}
    `('when $condition', ({ item, expected }) => {
      it(`returns status as ${expected}`, () => {
        expect(calculateStatefulSetStatus(item)).toBe(expected);
      });
    });
  });

  describe('calculateDaemonSetStatus', () => {
    const ready = {
      status: { numberMisscheduled: 0, numberReady: 2, desiredNumberScheduled: 2 },
    };
    const failed = {
      status: { numberMisscheduled: 1, numberReady: 1, desiredNumberScheduled: 2 },
    };

    describe.each`
      condition                                                                                        | item      | expected
      ${'there are less numberReady than desiredNumberScheduled or the numberMisscheduled is present'} | ${failed} | ${'Failed'}
      ${'there are the same amount of numberReady and desiredNumberScheduled'}                         | ${ready}  | ${'Ready'}
    `('when $condition', ({ item, expected }) => {
      it(`returns status as ${expected}`, () => {
        expect(calculateDaemonSetStatus(item)).toBe(expected);
      });
    });
  });

  describe('calculateJobStatus', () => {
    const completed = {
      status: { failed: 0, succeeded: 2 },
      spec: { completions: 2 },
    };
    const failed = {
      status: { failed: 1, succeeded: 1 },
      spec: { completions: 2 },
    };
    const anotherFailed = {
      status: { failed: 0, succeeded: 1 },
      spec: { completions: 2 },
    };

    describe.each`
      condition                                                                          | item             | expected
      ${'there are no failed and succeeded amount is equal to completions number'}       | ${completed}     | ${'Completed'}
      ${'there are some failed statuses'}                                                | ${failed}        | ${'Failed'}
      ${'there are some failed and succeeded amount is not equal to completions number'} | ${anotherFailed} | ${'Failed'}
    `('when $condition', ({ item, expected }) => {
      it(`returns status as ${expected}`, () => {
        expect(calculateJobStatus(item)).toBe(expected);
      });
    });
  });

  describe('calculateCronJobStatus', () => {
    const ready = {
      status: { active: 0, lastScheduleTime: '2023-11-21T11:50:59Z' },
      spec: { suspend: 0 },
    };
    const failed = {
      status: { active: 1, lastScheduleTime: null },
      spec: { suspend: 0 },
    };
    const suspended = {
      status: { active: 0, lastScheduleTime: '2023-11-21T11:50:59Z' },
      spec: { suspend: 1 },
    };

    describe.each`
      condition                                                          | item         | expected
      ${'there are no active and the lastScheduleTime is present'}       | ${ready}     | ${'Ready'}
      ${'there are some active and the lastScheduleTime is not present'} | ${failed}    | ${'Failed'}
      ${'there are some suspend in the spec'}                            | ${suspended} | ${'Suspended'}
    `('when $condition', ({ item, expected }) => {
      it(`returns status as ${expected}`, () => {
        expect(calculateCronJobStatus(item)).toBe(expected);
      });
    });
  });

  describe('generateServicePortsString', () => {
    const port = '8080';
    const protocol = 'TCP';
    const nodePort = '31732';

    it('returns empty string if no ports provided', () => {
      expect(generateServicePortsString([])).toBe('');
    });

    describe('when a single port is provided', () => {
      it('returns port and protocol', () => {
        expect(generateServicePortsString([{ port, protocol }])).toBe(`${port}/${protocol}`);
      });

      it('returns port, protocol and nodePort', () => {
        expect(generateServicePortsString([{ port, protocol, nodePort }])).toBe(
          `${port}:${nodePort}/${protocol}`,
        );
      });
    });

    it('returns joined strings of ports if multiple are provided', () => {
      expect(
        generateServicePortsString([
          { port, protocol },
          { port, protocol, nodePort },
        ]),
      ).toBe(`${port}/${protocol}, ${port}:${nodePort}/${protocol}`);
    });
  });

  describe('getPodStatusText', () => {
    it('returns an empty string if no status is provided', () => {
      expect(getPodStatusText()).toBe('');
    });

    describe('when no containerStatuses or reason exists', () => {
      it('returns phase', () => {
        const status = {
          phase: 'Running',
        };

        expect(getPodStatusText(status)).toBe('Running');
      });
    });

    describe('when reason exists and no containerStatuses', () => {
      it('returns status reason', () => {
        const status = {
          phase: 'Running',
          reason: 'NodeLost',
        };

        expect(getPodStatusText(status)).toBe('NodeLost');
      });
    });

    describe('when containerStatuses exist', () => {
      it('returns waiting reason from container', () => {
        const status = {
          phase: 'Pending',
          containerStatuses: [
            {
              state: {
                waiting: {
                  reason: 'ContainerCreating',
                },
              },
            },
          ],
        };

        expect(getPodStatusText(status)).toBe('ContainerCreating');
      });

      it('returns terminated reason from container', () => {
        const status = {
          phase: 'Failed',
          containerStatuses: [
            {
              state: {
                terminated: {
                  reason: 'Error',
                },
              },
            },
          ],
        };

        expect(getPodStatusText(status)).toBe('Error');
      });
    });

    describe('when multiple containers exist', () => {
      it('returns the first container with waiting reason', () => {
        const status = {
          phase: 'Pending',
          containerStatuses: [
            {
              state: {},
            },
            {
              state: {
                waiting: {
                  reason: 'ImagePullBackOff',
                },
              },
            },
          ],
        };

        expect(getPodStatusText(status)).toBe('ImagePullBackOff');
      });
    });

    it('prioritizes waiting reason over terminated reason', () => {
      const status = {
        phase: 'Pending',
        containerStatuses: [
          {
            state: {
              waiting: {
                reason: 'CrashLoopBackOff',
              },
              terminated: {
                reason: 'Error',
              },
            },
          },
        ],
      };

      expect(getPodStatusText(status)).toBe('CrashLoopBackOff');
    });

    it('handles empty containerStatuses array', () => {
      const status = {
        phase: 'Pending',
        containerStatuses: [],
      };

      expect(getPodStatusText(status)).toBe('Pending');
    });

    it('handles null or undefined state properties', () => {
      const status = {
        phase: 'Running',
        containerStatuses: [
          {
            state: null,
          },
          {
            // No state property
          },
        ],
      };

      expect(getPodStatusText(status)).toBe('Running');
    });
  });
});

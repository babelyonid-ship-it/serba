import timezoneMock from 'timezone-mock';
import {
  getBusiest,
  getPeriod,
  getRequesterGroups,
  REQUESTER_GROUPS,
  sumRequests,
} from 'ee/usage_quotas/requests/utils';

describe('getPeriod', () => {
  afterEach(() => {
    timezoneMock.unregister();
  });

  it('returns today and the day 13 days before it', () => {
    expect(getPeriod(new Date('2026-12-02T12:00:00Z'))).toEqual({
      start: '2026-11-19',
      end: '2026-12-02',
    });
  });

  describe('in a time zone behind UTC, late in the evening', () => {
    beforeEach(() => {
      timezoneMock.register('US/Eastern');
    });

    it('uses the UTC day, which is already the next day', () => {
      expect(getPeriod(new Date('2026-12-02T23:30:00-05:00'))).toEqual({
        start: '2026-11-20',
        end: '2026-12-03',
      });
    });
  });
});

describe('getBusiest', () => {
  const day = (date, used, limit) => ({ startedAt: `${date}T14:17:23Z`, used, limit });

  it('returns the day with the highest peak, and the limit of the latest day', () => {
    expect(
      getBusiest([
        day('2026-11-30', 12000, 5000),
        day('2026-12-02', 9300, 10000),
        day('2026-12-01', 10600, 10000),
      ]),
    ).toEqual({ used: 12000, startedAt: '2026-11-30T14:17:23Z', limit: 10000 });
  });

  it('returns no limit while it is not confirmed yet', () => {
    expect(getBusiest([day('2026-12-02', 238000, null)])).toEqual({
      used: 238000,
      startedAt: '2026-12-02T14:17:23Z',
      limit: null,
    });
  });

  it('returns null without days', () => {
    expect(getBusiest([])).toBeNull();
  });
});

describe('sumRequests', () => {
  it('adds up all requests and those that would be blocked', () => {
    expect(
      sumRequests([
        { date: '2026-12-01', requestCount: 3600000, wouldBlockCount: 241000 },
        { date: '2026-12-02', requestCount: 1600000, wouldBlockCount: 0 },
      ]),
    ).toEqual({ requestCount: 5200000, wouldBlockCount: 241000 });
  });

  it('returns zero without days', () => {
    expect(sumRequests([])).toEqual({ requestCount: 0, wouldBlockCount: 0 });
  });
});

describe('getRequesterGroups', () => {
  it('returns the groups in a fixed order, whatever order the API sends', () => {
    const groups = getRequesterGroups([
      { group: REQUESTER_GROUPS.ANONYMOUS, requestCount: 3 },
      { group: REQUESTER_GROUPS.OTHER_MEMBERS, requestCount: 1 },
      { group: REQUESTER_GROUPS.NON_MEMBERS, requestCount: 2 },
    ]);

    expect(groups.map(({ group }) => group)).toEqual([
      REQUESTER_GROUPS.OTHER_MEMBERS,
      REQUESTER_GROUPS.NON_MEMBERS,
      REQUESTER_GROUPS.ANONYMOUS,
    ]);
  });

  it('leaves out the groups the API does not send', () => {
    expect(getRequesterGroups([{ group: REQUESTER_GROUPS.NON_MEMBERS }])).toHaveLength(1);
  });
});

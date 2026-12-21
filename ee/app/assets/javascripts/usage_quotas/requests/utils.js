import { nDaysBefore, toISODateFormat } from '~/lib/utils/datetime_utility';

export const PERIOD_DAYS = 14;

// The first and last UTC day the tab covers, as yyyy-mm-dd: today and the 13 days before it.
export const getPeriod = (now = new Date()) => ({
  start: toISODateFormat(nDaysBefore(now, PERIOD_DAYS - 1, { utc: true }), true),
  end: toISODateFormat(now, true),
});

// The day with the highest peak, and the current limit (the latest day's),
// so the figure shows whether the current limit would have blocked it.
export const getBusiest = (days) => {
  if (!days.length) return null;

  const peak = days.reduce((a, b) => (b.used > a.used ? b : a));
  const latest = days.reduce((a, b) => (b.startedAt > a.startedAt ? b : a));
  return { used: peak.used, startedAt: peak.startedAt, limit: latest.limit };
};

// The 14-day totals of all requests and of those that would be blocked.
export const sumRequests = (days) => {
  return days.reduce(
    (total, day) => ({
      requestCount: total.requestCount + day.requestCount,
      wouldBlockCount: total.wouldBlockCount + day.wouldBlockCount,
    }),
    { requestCount: 0, wouldBlockCount: 0 },
  );
};

export const TOP_REQUESTERS_LIMIT = 5;

// Mirrors the rate limiter's requester_type: deploy tokens are the only requesters that aren't users.
export const REQUESTER_TYPES = {
  USER: 'USER',
  DEPLOY_TOKEN: 'DEPLOY_TOKEN',
};

// The UserType values Owners can act on by name. Every other user type is one of GitLab's own bots.
export const USER_TYPES = {
  HUMAN: 'HUMAN',
  SERVICE_ACCOUNT: 'SERVICE_ACCOUNT',
  PROJECT_BOT: 'PROJECT_BOT',
};

// The API folds everyone outside the top 5 into these groups, so the table adds up to the group's
// total. Listed in the order the card shows them.
export const REQUESTER_GROUPS = {
  OTHER_MEMBERS: 'OTHER_MEMBERS',
  NON_MEMBERS: 'NON_MEMBERS',
  ANONYMOUS: 'ANONYMOUS',
};

export const getRequesterGroups = (groups) =>
  Object.values(REQUESTER_GROUPS).flatMap((type) => groups.filter(({ group }) => group === type));

export const TOP_ENDPOINTS_LIMIT = 5;

// Mirrors the rate limiter's traffic_class.
export const TRAFFIC_CLASSES = {
  API: 'API',
  GIT: 'GIT',
  WEB: 'WEB',
};

// The API folds every endpoint outside the top 5 into this group, so the table adds up to the
// group's total.
export const ENDPOINT_GROUPS = {
  OTHER_ENDPOINTS: 'OTHER_ENDPOINTS',
};

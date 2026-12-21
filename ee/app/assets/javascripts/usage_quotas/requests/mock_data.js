import { nDaysBefore, nSecondsBefore, toISODateFormat } from '~/lib/utils/datetime_utility';
import {
  ENDPOINT_GROUPS,
  PERIOD_DAYS,
  REQUESTER_GROUPS,
  REQUESTER_TYPES,
  TRAFFIC_CLASSES,
  USER_TYPES,
} from './utils';

// Stands in for the ingestion watermark: data written up to 5 minutes ago.
const SECONDS_SINCE_UPDATE = 5 * 60;

// All requests and those that would be blocked, per day, oldest first. Today is still running.
const REQUESTS = [
  2950000, 3200000, 2700000, 3600000, 3100000, 2250000, 2400000, 3300000, 3000000, 3450000, 2800000,
  2200000, 3150000, 1600000,
];
const WOULD_BLOCK = [0, 0, 0, 241000, 0, 0, 0, 0, 0, 148000, 0, 0, 0, 0];

// Busiest minute and busiest hour of each of the 14 days, oldest first.
const BUSIEST_MINUTES = [
  8200, 9100, 7600, 10600, 8800, 6900, 7200, 9400, 8100, 10200, 7700, 6500, 8900, 9300,
];
const BUSIEST_HOURS = [
  181000, 204000, 166000, 238000, 197000, 142000, 151000, 213000, 189000, 226000, 172000, 139000,
  201000, 208000,
];

// The top 5 by name, most requests first, and the groups the API folds everyone else into. Together
// they add up to the totals above, so the card and the status card agree.
/* eslint-disable @gitlab/require-i18n-strings -- mock data only, stands in for the names the API returns */
/* eslint-disable @gitlab/no-hardcoded-urls -- mock data only, the API returns the paths */
const TOP_REQUESTERS = [
  {
    id: 'gid://gitlab/User/2',
    name: 'ci-deploy-bot',
    webPath: '/ci-deploy-bot',
    requesterType: REQUESTER_TYPES.USER,
    userType: USER_TYPES.SERVICE_ACCOUNT,
    requestCount: 5200000,
    wouldBlockCount: 112000,
  },
  {
    id: 'gid://gitlab/User/1',
    name: 'Maria Lopez',
    webPath: '/maria.lopez',
    requesterType: REQUESTER_TYPES.USER,
    userType: USER_TYPES.HUMAN,
    requestCount: 3100000,
    wouldBlockCount: 0,
  },
  {
    id: 'gid://gitlab/DeployToken/1',
    name: 'registry-pull',
    webPath: '/groups/stark/-/settings/repository#js-deploy-tokens',
    requesterType: REQUESTER_TYPES.DEPLOY_TOKEN,
    userType: null,
    requestCount: 2400000,
    wouldBlockCount: 86000,
  },
  {
    id: 'gid://gitlab/User/4',
    name: 'group_stark_bot',
    webPath: '/group_stark_bot',
    requesterType: REQUESTER_TYPES.USER,
    userType: USER_TYPES.PROJECT_BOT,
    requestCount: 1100000,
    wouldBlockCount: 0,
  },
  {
    id: 'gid://gitlab/User/3',
    name: 'Chen Wei',
    webPath: '/chen.wei',
    requesterType: REQUESTER_TYPES.USER,
    userType: USER_TYPES.HUMAN,
    requestCount: 640000,
    wouldBlockCount: 0,
  },
];
/* eslint-enable @gitlab/no-hardcoded-urls */

const REQUESTER_GROUP_COUNTS = [
  { group: REQUESTER_GROUPS.OTHER_MEMBERS, requestCount: 19460000, wouldBlockCount: 71000 },
  { group: REQUESTER_GROUPS.NON_MEMBERS, requestCount: 4900000, wouldBlockCount: 120000 },
  { group: REQUESTER_GROUPS.ANONYMOUS, requestCount: 2900000, wouldBlockCount: 0 },
];
/* eslint-enable @gitlab/require-i18n-strings */

// The UTC day `index` days into the period, oldest first, as yyyy-mm-dd.
const periodDay = (now, index) =>
  toISODateFormat(nDaysBefore(now, PERIOD_DAYS - 1 - index, { utc: true }), true);

// Limiter windows start with the first request, so they don't sit on the full minute or hour.
const busiestPerDay = (now, { peaks, limit, time }) =>
  peaks.map((used, index) => ({
    __typename: 'RequestsUsageBusiestPeriod',
    startedAt: `${periodDay(now, index)}T${time}Z`,
    used,
    limit,
  }));

const requestsPerDay = (now) =>
  REQUESTS.map((requestCount, index) => ({
    __typename: 'RequestsUsageDay',
    date: periodDay(now, index),
    requestCount,
    wouldBlockCount: WOULD_BLOCK[index],
  }));

// The top 5 by requests, most first, and the group the API folds every other endpoint into.
// Together they add up to the totals above, so the card and the status card agree.
const TOP_ENDPOINTS = [
  {
    path: 'GET /api/:version/projects/:id/repository/files/:file_path',
    trafficClass: TRAFFIC_CLASSES.API,
    requestCount: 7300000,
    wouldBlockCount: 120000,
  },
  {
    path: 'GET /api/:version/projects/:id/merge_requests',
    trafficClass: TRAFFIC_CLASSES.API,
    requestCount: 4400000,
    wouldBlockCount: 52000,
  },
  {
    path: 'GET /:namespace/:project.git/info/refs',
    trafficClass: TRAFFIC_CLASSES.GIT,
    requestCount: 3600000,
    wouldBlockCount: 41000,
  },
  {
    path: 'POST /:namespace/:project.git/git-upload-pack',
    trafficClass: TRAFFIC_CLASSES.GIT,
    requestCount: 3100000,
    wouldBlockCount: 38000,
  },
  {
    path: '/:namespace/:project/-/merge_requests',
    trafficClass: TRAFFIC_CLASSES.WEB,
    requestCount: 1300000,
    wouldBlockCount: 0,
  },
];

const ENDPOINT_GROUP_COUNTS = [
  { group: ENDPOINT_GROUPS.OTHER_ENDPOINTS, requestCount: 20000000, wouldBlockCount: 138000 },
];

// An Ultimate group measured before enforcement: some requests would be blocked by the
// per-minute limit. Ultimate's hourly group limit is not confirmed yet, so it is null.
export const getMockRequestsUsage = (now = new Date()) => ({
  __typename: 'RequestsUsage',
  updatedAt: nSecondsBefore(now, SECONDS_SINCE_UPDATE).toISOString(),
  // eslint-disable-next-line @gitlab/require-i18n-strings -- mock data only, stands in for the plan name the API returns
  planName: 'Ultimate',
  requestsPerDay: requestsPerDay(now),
  topRequesters: {
    __typename: 'RequestsUsageTopRequesters',
    nodes: TOP_REQUESTERS.map((requester) => ({
      __typename: 'RequestsUsageRequester',
      ...requester,
    })),
    groups: REQUESTER_GROUP_COUNTS.map((group) => ({
      __typename: 'RequestsUsageRequesterGroup',
      ...group,
    })),
  },
  topEndpoints: {
    __typename: 'RequestsUsageTopEndpoints',
    nodes: TOP_ENDPOINTS.map((endpoint) => ({
      __typename: 'RequestsUsageEndpoint',
      id: `${endpoint.trafficClass}:${endpoint.path}`,
      ...endpoint,
    })),
    groups: ENDPOINT_GROUP_COUNTS.map((group) => ({
      __typename: 'RequestsUsageEndpointGroup',
      ...group,
    })),
  },
  busiestMinutes: busiestPerDay(now, { peaks: BUSIEST_MINUTES, limit: 10000, time: '14:32:10' }),
  busiestHours: busiestPerDay(now, { peaks: BUSIEST_HOURS, limit: null, time: '14:17:23' }),
});

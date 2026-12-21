import { join } from 'node:path';
import { HttpResponse } from 'msw';
import {
  loadFixturesMap,
  mapStaticOperationHandlers,
  matchFixture,
} from 'ee_jest/integration/core/fixture_utils';
import { getActiveVariant } from 'ee_jest/integration/core/fixture_variant_schema';
import './fixture_variants/get_blob_controls';
import './fixture_variants/get_paginated_tree';
import './fixture_variants/get_project_info';
import './fixture_variants/get_workspaces_namespace_cluster_agents';
import './fixture_variants/user_workspaces_list';

const FIXTURES_PATH = join('tmp/tests/frontend/fixtures-ee/graphql/repository/integration/');
const fixtures = loadFixturesMap(FIXTURES_PATH);

// toggleLock flips this so the projectInfo refetch returns the new lock state.
// The locked fixture holds both paths the specs lock (VERSION and encoding).
let isLocked = false;

// Called by the domain mount helper, so every mounted page starts unlocked.
export function resetPathLockState() {
  isLocked = false;
}

function toggleLockResponse({ lock }) {
  isLocked = lock;
  return lock ? fixtures.toggleLock : fixtures.toggleLockUnlock;
}

function projectInfoResponse() {
  return (
    getActiveVariant('getProjectInfoEE') ??
    (isLocked ? fixtures.getProjectInfoLocked : fixtures.getProjectInfo)
  );
}

const blobControlsFixtureTable = [
  {
    matches: ({ filePath }) => filePath === 'VERSION',
    fixture: () => fixtures.getBlobControls,
  },
  {
    matches: ({ filePath }) => filePath === 'encoding/test.txt',
    fixture: () => fixtures.getBlobControlsNested,
  },
  {
    matches: ({ filePath }) => filePath === 'files/images/logo-black.png',
    fixture: () => fixtures.getBlobControlsBinary,
  },
  {
    matches: ({ filePath }) => filePath === 'files/ruby/popen.rb',
    fixture: () => fixtures.getBlobControlsPopen,
  },
  {
    matches: ({ filePath }) => filePath === 'files/ruby/regex.rb',
    fixture: () => fixtures.getBlobControlsRegex,
  },
  {
    matches: ({ filePath }) => filePath === 'LICENSE',
    fixture: () => fixtures.getBlobControlsLicense,
  },
  {
    matches: ({ filePath }) => filePath === 'CHANGELOG',
    fixture: () => fixtures.getBlobControlsChangelog,
  },
  {
    matches: ({ filePath }) => filePath === 'MAINTENANCE.md',
    fixture: () => fixtures.getBlobControlsMaintenance,
  },
  {
    matches: ({ filePath }) => filePath === 'PROCESS.md',
    fixture: () => fixtures.getBlobControlsProcess,
  },
];

const blobInfoFixtureTable = [
  {
    matches: ({ filePath }) => filePath[0] === 'encoding/test.txt',
    fixture: () => fixtures.getBlobInfoEncodingTest,
  },
  {
    matches: ({ filePath }) => filePath[0] === 'files/images/logo-black.png',
    fixture: () => fixtures.getBlobInfoLogoBlack,
  },
  {
    matches: ({ filePath }) => filePath[0] === 'files/ruby/popen.rb',
    fixture: () => fixtures.getBlobInfoPopen,
  },
  {
    matches: ({ filePath }) => filePath[0] === 'files/ruby/regex.rb',
    fixture: () => fixtures.getBlobInfoRegex,
  },
  {
    matches: ({ filePath }) => filePath[0] === 'VERSION',
    fixture: () => fixtures.getBlobInfoVersion,
  },
  {
    matches: ({ filePath }) => filePath[0] === 'LICENSE',
    fixture: () => fixtures.getBlobInfoLicense,
  },
  {
    matches: ({ filePath }) => filePath[0] === 'CHANGELOG',
    fixture: () => fixtures.getBlobInfoChangelog,
  },
  {
    matches: ({ filePath }) => filePath[0] === 'MAINTENANCE.md',
    fixture: () => fixtures.getBlobInfoMaintenance,
  },
  {
    matches: ({ filePath }) => filePath[0] === 'PROCESS.md',
    fixture: () => fixtures.getBlobInfoProcess,
  },
];

const blobAuxiliaryViewerFixtureTable = [
  {
    matches: ({ filePath }) => filePath === 'LICENSE',
    fixture: () => fixtures.getBlobAuxiliaryViewerLicense,
  },
  {
    matches: ({ filePath }) => filePath === 'CHANGELOG',
    fixture: () => fixtures.getBlobAuxiliaryViewerChangelog,
  },
  // Recorded for popen.rb. None of these files has an auxiliary viewer.
  {
    matches: ({ filePath }) =>
      [
        'files/ruby/popen.rb',
        'files/ruby/regex.rb',
        'MAINTENANCE.md',
        'PROCESS.md',
        'VERSION',
        'encoding/test.txt',
        'files/images/logo-black.png',
      ].includes(filePath),
    fixture: () => fixtures.getBlobAuxiliaryViewer,
  },
];

const paginatedTreeFixtureTable = [
  {
    // Locked by the path lock specs, and the file tree browser loads it for blobs inside it.
    matches: ({ path }) => path === 'encoding',
    fixture: () => fixtures.getPaginatedTreeEncoding,
  },
  {
    // The file tree browser loads the root.
    matches: ({ path }) => path === '/',
    fixture: () => fixtures.getPaginatedTreeRoot,
  },
  {
    matches: ({ path }) => path === 'files',
    fixture: () => fixtures.getPaginatedTreeFiles,
  },
  {
    matches: ({ path }) => path === 'files/ruby',
    fixture: () => fixtures.getPaginatedTreeFilesRuby,
  },
];

const codeOwnersInfoFixtureTable = [
  {
    matches: ({ filePath }) => filePath === 'files/ruby/popen.rb',
    fixture: () => fixtures.getCodeOwnersInfoPopen,
  },
  {
    matches: ({ filePath }) => filePath === 'files/ruby/regex.rb',
    fixture: () => fixtures.getCodeOwnersInfoRegex,
  },
  {
    matches: ({ filePath }) => filePath === 'files/ruby',
    fixture: () => fixtures.getCodeOwnersInfoFilesRuby,
  },
];

// The project overview asks for the root as an empty path; every other path gets the
// files/ruby recording.
const pathLastCommitResponse = ({ path }) =>
  path === '' ? fixtures.pathLastCommitRoot : fixtures.pathLastCommit;

// The recording comes from the fork, whose project id differs from the one every other
// repository query returns for the same `project(fullPath:)` field. Apollo would swap the
// cached project for the fork and drop the fields the page already loaded.
function forkDetailsResponse() {
  const { project } = fixtures.getForkDetails.data;

  return {
    ...fixtures.getForkDetails,
    data: { project: { ...project, id: fixtures.getProjectInfo.data.project.id } },
  };
}

// getBlobInfo and getBlobControls return the same normalized blob, so whichever lands last wins in
// the Apollo cache. Carry an active getBlobControls variant over, as the server answers both alike.
const BLOB_PERMISSION_FIELDS = [
  'archived',
  'canCurrentUserPushToBranch',
  'canModifyBlob',
  'canModifyBlobWithWebIde',
  'forkAndViewPath',
];

function withBlobControlsVariant(blobInfo) {
  const variant = getActiveVariant('getBlobControls');
  if (!variant) return blobInfo;

  const [info] = blobInfo.data.project.repository.blobs.nodes;
  const controls = variant.data.project.repository.blobs.nodes.find(({ id }) => id === info.id);
  if (!controls) return blobInfo;

  const merged = { ...info };
  BLOB_PERMISSION_FIELDS.forEach((field) => {
    merged[field] = controls[field];
  });

  return {
    ...blobInfo,
    data: {
      ...blobInfo.data,
      project: {
        ...blobInfo.data.project,
        repository: {
          ...blobInfo.data.project.repository,
          blobs: { ...blobInfo.data.project.repository.blobs, nodes: [merged] },
        },
      },
    },
  };
}

const DYNAMIC_OPERATION_HANDLERS = {
  getForkDetails: forkDetailsResponse,
  getProjectInfoEE: projectInfoResponse,
  getBlobControls: ({ variables }) =>
    getActiveVariant('getBlobControls') ??
    matchFixture(variables, blobControlsFixtureTable, {
      guard: () => true,
      label: 'getBlobControls',
    }).fixture(),
  getBlobInfo: ({ variables }) =>
    withBlobControlsVariant(
      matchFixture(variables, blobInfoFixtureTable, {
        guard: () => true,
        label: 'getBlobInfo',
      }).fixture(),
    ),
  getBlobAuxiliaryViewer: ({ variables }) =>
    matchFixture(variables, blobAuxiliaryViewerFixtureTable, 'getBlobAuxiliaryViewer').fixture(),
  getPaginatedTree: ({ variables }) =>
    getActiveVariant('getPaginatedTree') ??
    matchFixture(variables, paginatedTreeFixtureTable, {
      guard: () => true,
      label: 'getPaginatedTree',
    }).fixture(),
  getCodeOwnersInfo: ({ variables }) =>
    matchFixture(variables, codeOwnersInfoFixtureTable, {
      guard: () => true,
      label: 'getCodeOwnersInfo',
    }).fixture(),
  pathLastCommit: ({ variables }) => pathLastCommitResponse(variables),
  toggleLock: ({ variables }) => toggleLockResponse(variables),
};

// Fixture names match operation names, so every recorded fixture is served
// as-is unless a dynamic handler above overrides it.
const OPERATION_HANDLERS = {
  ...mapStaticOperationHandlers(fixtures),
  ...DYNAMIC_OPERATION_HANDLERS,
};

export function handleRepositoryOperation({ operationName, variables }) {
  const handler = OPERATION_HANDLERS[operationName];

  if (!handler) {
    return null;
  }

  return HttpResponse.json(handler({ variables }));
}

// The lock disclosure fetches extra details of the locking user when it opens.
export const repositoryRestEndpoints = [
  // The tree table loads each visible row's last commit.
  {
    name: 'logsTreeRoot',
    method: 'get',
    path: '/gitlab-org/gitlab-test/-/refs/master/logs_tree/',
    response: fixtures.restLogsTreeRoot,
  },
  {
    name: 'logsTreeFiles',
    method: 'get',
    path: '/gitlab-org/gitlab-test/-/refs/master/logs_tree/files',
    response: fixtures.restLogsTreeFiles,
  },
  {
    name: 'logsTreeFilesRuby',
    method: 'get',
    path: '/gitlab-org/gitlab-test/-/refs/master/logs_tree/files/ruby',
    response: fixtures.restLogsTreeFilesRuby,
  },
  // The project overview fetches the README through the blob's `webPath`, which holds the
  // fixture project's path, so match on the suffix.
  {
    name: 'readmeRichViewer',
    method: 'get',
    path: /\/-\/blob\/master\/README\.md$/,
    response: fixtures.restReadmeRichViewer,
  },
  // The auxiliary viewer notices and the rendered Markdown come from the blob's JSON. Its
  // `webPath` holds the fixture project's path, so match on the suffix.
  {
    name: 'licenseAuxiliaryViewer',
    method: 'get',
    path: /\/-\/blob\/master\/LICENSE$/,
    response: fixtures.restLicenseAuxiliaryViewer,
  },
  {
    name: 'changelogAuxiliaryViewer',
    method: 'get',
    path: /\/-\/blob\/master\/CHANGELOG$/,
    response: fixtures.restChangelogAuxiliaryViewer,
  },
  {
    name: 'maintenanceRichViewer',
    method: 'get',
    path: /\/-\/blob\/master\/MAINTENANCE\.md$/,
    response: fixtures.restMaintenanceRichViewer,
  },
  {
    name: 'processRichViewer',
    method: 'get',
    path: /\/-\/blob\/master\/PROCESS\.md$/,
    response: fixtures.restProcessRichViewer,
  },
  // Fire-and-forget internal event tracking; opening the code dropdown posts one.
  {
    name: 'trackInternalEvent',
    method: 'post',
    path: '/api/v4/usage_data/track_event',
    response: {},
  },
  {
    name: 'userDetails',
    method: 'get',
    path: /\/api\/v4\/users\/\d+$/,
    response: {
      id: 1,
      name: 'Lock Owner',
      username: 'lock-owner',
      job_title: 'Release manager',
      organization: 'GitLab',
      location: 'Terminal 3',
      local_time_iso8601: '2026-11-28T15:30:00',
    },
  },
];

import { joinPaths } from '@gitlab/frontend-utils';
import { TYPENAME_CI_BUILD, TYPENAME_PROJECT, TYPENAME_USER } from '~/graphql_shared/constants';
import { convertToGraphQLId } from '~/graphql_shared/utils';
import { MILLISECONDS_IN_DAY, getStartOfDay } from '~/lib/utils/datetime/date_calculation_utility';
import { observable, resetObservable } from '~/lib/utils/observable';
import {
  REPOSITORY_FORMAT_DEBIAN,
  REPOSITORY_FORMAT_NPM,
  REPOSITORY_FORMAT_RPM,
  TYPENAME_ARTIFACT_REGISTRY_IMAGE,
  TYPENAME_ARTIFACT_REGISTRY_MAVEN_PACKAGE,
  TYPENAME_ARTIFACT_REGISTRY_NPM_PACKAGE,
  TYPENAME_ARTIFACT_REGISTRY_VERSION_DETAILS,
} from 'ee/packages_and_registries/artifact_registry/constants';
import { isContainerFormat } from 'ee/packages_and_registries/artifact_registry/utils';

export const BASE_PATH = '/o/gitlab-org/-/artifact_central/acme/repositories';

export const SLUG = 'acme';

export const ORGANIZATION_GID = 'gid://gitlab/Organizations::Organization/1';

export const CLIENT_BASE_URL = 'https://artifact-registry.example.com';

// The cache keys ArtifactCentralRepository on `name` (graphql/cache_config.js), so a
// normalized repository lands here.
export const REPOSITORY_CACHE_ID = 'ArtifactCentralRepository:{"name":"my-repository"}';

// Deliberately not the route's slug fixture: the settings section reads the slug from the
// registry alone, so a value equal to the route's slug would leave a section rendering the
// wrong one looking right.
export const REGISTRY_HANDLE = 'my-registry';

const REGISTRY_CREATED_AT = '2026-08-06T12:00:00Z';

// Artifact Registry's own UUID for the namespace, not a GitLab global ID.
export const REGISTRY_ID = '01937b2e-0000-7000-8000-00000000000a';

export const REPOSITORY_ID = '01937b2e-0000-7000-8000-000000000401';

const UNTOUCHED_REPOSITORY_ID = '01937b2e-0000-7000-8000-000000000402';

export const mockNamespaceStatistics = (overrides = {}) => ({
  __typename: 'ArtifactCentralNamespaceStatistics',
  repositoriesCount: '7',
  deduplicatedSizeBytes: '987654',
  ...overrides,
});

export const mockRepositoryStatistics = (overrides = {}) => ({
  __typename: 'ArtifactCentralRepositoryStatistics',
  packagesCount: '1',
  imagesCount: null,
  ...overrides,
});

export const mockArtifactRegistry = (overrides = {}) => ({
  __typename: 'ArtifactCentral',
  id: REGISTRY_ID,
  slug: REGISTRY_HANDLE,
  status: 'active',
  createdAt: REGISTRY_CREATED_AT,
  suspensionDate: null,
  statistics: mockNamespaceStatistics(),
  ...overrides,
});

const REPOSITORY_PERMISSION_FIELDS = [
  'readRepository',
  'updateRepository',
  'deleteRepository',
  'createRepositoryUpstream',
  'updateRepositoryUpstream',
  'deleteRepositoryUpstream',
  'readArtifact',
  'createArtifact',
  'deleteArtifact',
  'readRoleAssignment',
  'createRoleAssignment',
  'updateRoleAssignment',
  'deleteRoleAssignment',
];

const NAMESPACE_PERMISSION_FIELDS = [
  'readRepository',
  'createRepository',
  'updateRepository',
  'deleteRepository',
  'createRepositoryUpstream',
  'updateRepositoryUpstream',
  'deleteRepositoryUpstream',
  'readRoleAssignment',
  'createRoleAssignment',
  'updateRoleAssignment',
  'deleteRoleAssignment',
];

const mockPermissions = ({ typename, fields, verdict, overrides }) => ({
  __typename: typename,
  ...Object.fromEntries(fields.map((field) => [field, verdict])),
  ...overrides,
});

export const mockRepositoryPermissions = (overrides = {}) =>
  mockPermissions({
    typename: 'ArtifactCentralRepositoryPermissions',
    fields: REPOSITORY_PERMISSION_FIELDS,
    verdict: true,
    overrides,
  });

export const mockDeniedRepositoryPermissions = (overrides = {}) =>
  mockPermissions({
    typename: 'ArtifactCentralRepositoryPermissions',
    fields: REPOSITORY_PERMISSION_FIELDS,
    verdict: false,
    overrides,
  });

export const mockNamespacePermissions = (overrides = {}) =>
  mockPermissions({
    typename: 'ArtifactCentralNamespacePermissions',
    fields: NAMESPACE_PERMISSION_FIELDS,
    verdict: true,
    overrides,
  });

export const mockDeniedNamespacePermissions = (overrides = {}) =>
  mockPermissions({
    typename: 'ArtifactCentralNamespacePermissions',
    fields: NAMESPACE_PERMISSION_FIELDS,
    verdict: false,
    overrides,
  });

// The counters are strings because they reach the browser through GraphQL's BigInt scalar.
export const mockRepository = {
  __typename: 'ArtifactCentralRepository',
  id: REPOSITORY_ID,
  name: 'my-repository',
  format: 'MAVEN',
  kind: 'HOSTED',
  visibility: 'PRIVATE',
  description: 'A hosted Maven repository',
  downloadsCount: '1234',
  sizeBytes: '2048',
  lastUpdatedAt: '2026-06-01T00:00:00Z',
  userPermissions: mockRepositoryPermissions(),
};

const REMOTE_UPSTREAM_URL = 'https://repo.maven.apache.org/maven2';

export const REMOTE_LAST_HEALTH_CHECKED_AT = '2026-07-12T00:00:00Z';

export const mockRemoteSettings = {
  __typename: 'ArtifactCentralRemoteSettings',
  url: REMOTE_UPSTREAM_URL,
  cacheValidityHours: 48,
  metadataCacheValidityHours: 12,
  lastHealthStatus: 'HEALTHY',
  lastHealthCheckedAt: REMOTE_LAST_HEALTH_CHECKED_AT,
};

export const mockWritableRemoteSettings = {
  ...mockRemoteSettings,
  cacheValidityHours: 48,
  metadataCacheValidityHours: 12,
};

// A repository nothing was ever published to: zero counters and a null lastUpdatedAt.
export const mockUntouchedRepository = {
  __typename: 'ArtifactCentralRepositoryDetails',
  id: UNTOUCHED_REPOSITORY_ID,
  name: 'container-images',
  format: 'DOCKER',
  kind: 'VIRTUAL',
  visibility: 'PRIVATE',
  description: null,
  downloadsCount: '0',
  sizeBytes: '0',
  lastUpdatedAt: null,
  userPermissions: mockRepositoryPermissions(),
};

export const mockRepositories = [mockRepository, mockUntouchedRepository];

// Artifact Registry cursors are opaque (ADR-009): nothing may parse these, only hand them back.
export const FIRST_PAGE_END_CURSOR = 'eyJuYW1lIjoibXktcmVwb3NpdG9yeSJ9';

export const SECOND_PAGE_START_CURSOR = 'eyJuYW1lIjoiY29udGFpbmVyLWltYWdlcyJ9';

const mockPageInfo = (overrides = {}) => ({
  __typename: 'PageInfo',
  hasNextPage: false,
  hasPreviousPage: false,
  startCursor: null,
  endCursor: null,
  ...overrides,
});

export const mockRepositoryPage = {
  __typename: 'ArtifactCentralRepositoryConnection',
  nodes: mockRepositories,
  pageInfo: mockPageInfo(),
};

export const mockEmptyRepositoryPage = {
  __typename: 'ArtifactCentralRepositoryConnection',
  nodes: [],
  pageInfo: mockPageInfo(),
};

const ARTIFACT_IDS = {
  'payment-service': '01937b2e-0000-7000-8000-000000000001',
  'api-gateway': '01937b2e-0000-7000-8000-000000000002',
  'auth-service': '01937b2e-0000-7000-8000-000000000003',
  'helm-charts': '01937b2e-0000-7000-8000-000000000004',
  'com.company.payment:core': '01937b2e-0000-7000-8000-000000000005',
  '@company/payment-core': '01937b2e-0000-7000-8000-000000000006',
  'design-tokens': '01937b2e-0000-7000-8000-000000000007',
  '@company/design-system': '01937b2e-0000-7000-8000-000000000008',
  'payment-agent': '01937b2e-0000-7000-8000-000000000009',
  'payment-cli': '01937b2e-0000-7000-8000-000000000010',
};

const mockImage = (name, lastDownloadedAt = null) => ({
  __typename: 'ArtifactCentralImage',
  id: ARTIFACT_IDS[name],
  name,
  lastDownloadedAt,
});

export const mockImagePage = {
  __typename: 'ArtifactCentralImageConnection',
  nodes: [mockImage('payment-service'), mockImage('api-gateway')],
  pageInfo: mockPageInfo(),
};

// A pair of single-row pages, so which page is rendered is legible from the row itself.
export const mockFirstImagePage = {
  __typename: 'ArtifactCentralImageConnection',
  nodes: [mockImage('payment-service')],
  pageInfo: mockPageInfo({ hasNextPage: true, endCursor: FIRST_PAGE_END_CURSOR }),
};

export const mockSecondImagePage = {
  __typename: 'ArtifactCentralImageConnection',
  nodes: [mockImage('auth-service')],
  pageInfo: mockPageInfo({ hasPreviousPage: true, startCursor: SECOND_PAGE_START_CURSOR }),
};

const mockMavenPackage = (groupId, artifactId, lastDownloadedAt = null) => ({
  __typename: 'ArtifactCentralMavenPackage',
  id: ARTIFACT_IDS[`${groupId}:${artifactId}`],
  groupId,
  artifactId,
  lastDownloadedAt,
});

const mockRpmPackage = (name, versionsCount, lastDownloadedAt = null) => ({
  __typename: 'ArtifactCentralRpmPackage',
  id: ARTIFACT_IDS[name],
  name,
  versionsCount,
  lastDownloadedAt,
});

const mockDebianPackage = (name, versionsCount, lastDownloadedAt = null) => ({
  __typename: 'ArtifactCentralDebianPackage',
  id: ARTIFACT_IDS[name],
  name,
  versionsCount,
  lastDownloadedAt,
});

const mockNpmPackage = ({ scope = null, name, versionsCount, lastDownloadedAt = null }) => ({
  __typename: 'ArtifactCentralNpmPackage',
  id: ARTIFACT_IDS[name],
  name,
  scope,
  versionsCount,
  lastDownloadedAt,
});

export const mockMavenPackagePage = {
  __typename: 'ArtifactCentralPackageConnection',
  nodes: [mockMavenPackage('com.company.payment', 'core')],
  pageInfo: mockPageInfo(),
};

const mockDebianPackagePage = {
  __typename: 'ArtifactCentralPackageConnection',
  nodes: [mockDebianPackage('payment-agent', 4), mockDebianPackage('payment-cli', 1)],
  pageInfo: mockPageInfo(),
};

export const mockRpmPackagePage = {
  __typename: 'ArtifactCentralPackageConnection',
  nodes: [mockRpmPackage('payment-agent', 2), mockRpmPackage('payment-cli', 1)],
  pageInfo: mockPageInfo(),
};

export const mockSearchedRpmPackagePage = {
  __typename: 'ArtifactCentralPackageConnection',
  nodes: [mockRpmPackage('payment-agent', 2)],
  pageInfo: mockPageInfo(),
};

export const mockNpmPackagePage = {
  __typename: 'ArtifactCentralPackageConnection',
  nodes: [
    mockNpmPackage({ scope: '@company', name: '@company/payment-core', versionsCount: 5 }),
    mockNpmPackage({ name: 'design-tokens', versionsCount: 12 }),
  ],
  pageInfo: mockPageInfo(),
};

// The moment a remote row's Last downloaded column dates. Behind the fake date the table specs
// pin, so it reads as a download that already happened.
export const REMOTE_LAST_DOWNLOADED_AT = '2026-06-10T00:00:00Z';

// Whether a cached artifact carries the timestamp depends on which format's read path bumps
// it, so a page of them pairs a downloaded row with one nothing has pulled yet.
export const mockRemoteImagePage = {
  __typename: 'ArtifactCentralImageConnection',
  nodes: [mockImage('payment-service', REMOTE_LAST_DOWNLOADED_AT), mockImage('api-gateway')],
  pageInfo: mockPageInfo(),
};

export const mockRemoteMavenPackagePage = {
  __typename: 'ArtifactCentralPackageConnection',
  nodes: [mockMavenPackage('com.company.payment', 'core', REMOTE_LAST_DOWNLOADED_AT)],
  pageInfo: mockPageInfo(),
};

// The counters stay null here: the remote table has no Versions column to render them in.
export const mockRemoteNpmPackagePage = {
  __typename: 'ArtifactCentralPackageConnection',
  nodes: [
    mockNpmPackage({
      scope: '@company',
      name: '@company/payment-core',
      versionsCount: null,
      lastDownloadedAt: REMOTE_LAST_DOWNLOADED_AT,
    }),
    mockNpmPackage({ name: 'design-tokens', versionsCount: null }),
  ],
  pageInfo: mockPageInfo(),
};

export const mockEmptyImagePage = {
  __typename: 'ArtifactCentralImageConnection',
  nodes: [],
  pageInfo: mockPageInfo(),
};

export const mockEmptyPackagePage = {
  __typename: 'ArtifactCentralPackageConnection',
  nodes: [],
  pageInfo: mockPageInfo(),
};

export const mockCiPublisher = {
  __typename: 'UserCore',
  id: 'gid://gitlab/User/1',
  name: 'Alex Turner',
};

export const mockCiPublisherWithAvatar = {
  ...mockCiPublisher,
  avatarUrl: '/uploads/-/system/user/avatar/1/avatar.png',
};

const mockCommitlessPublisher = {
  __typename: 'UserCore',
  id: 'gid://gitlab/User/2',
  name: 'Maria Santos',
};

export const mockPublishingProject = {
  __typename: 'Project',
  id: 'gid://gitlab/Project/1',
  name: 'payments-svc',
  fullPath: 'gitlab-org/payments-svc',
  webPath: '/gitlab-org/payments-svc',
};

export const MOCK_COMMIT_SHA = 'f19ac02a8d3b41e57c9f0a4d2b8e6135ac97d40e';

// Distinct per row, so an assertion about one row's sha cannot pass on another row's.
const MOCK_MERGE_REQUEST_COMMIT_SHA = 'ecea89714d0b62ae3f8c15d79b2e604ac8d1735f';

const MOCK_JOBLESS_COMMIT_SHA = 'b7d4e9206a3f81cd5e0b7942df1c8a3640e29b57';

export const MOCK_JOB_ID = 4521;

export const mockJob = ({
  id = MOCK_JOB_ID,
  refName = 'main',
  refPath = '/gitlab-org/payments-svc/-/commits/main',
} = {}) => ({
  __typename: 'CiJob',
  id: `gid://gitlab/Ci::Build/${id}`,
  webPath: `/gitlab-org/payments-svc/-/jobs/${id}`,
  refName,
  refPath,
});

export const mockMergeRequestJob = mockJob({
  id: 4522,
  refName: 'refs/merge-requests/42/head',
  refPath: '/gitlab-org/payments-svc/-/commits/refs/merge-requests/42/head',
});

const VERSION_IDS = {
  '3.2.1': '01937b2e-0000-7000-8000-000000000101',
  '2.0.0': '01937b2e-0000-7000-8000-000000000102',
  '3.2.0': '01937b2e-0000-7000-8000-000000000103',
  '3.1.0': '01937b2e-0000-7000-8000-000000000104',
  '1.0.0': '01937b2e-0000-7000-8000-000000000105',
  '4.1.0': '01937b2e-0000-7000-8000-000000000106',
  '4.0.2': '01937b2e-0000-7000-8000-000000000107',
};

const mockVersion = (version, createdAt, source = {}) => ({
  __typename: 'ArtifactCentralVersion',
  id: VERSION_IDS[version],
  version,
  createdAt,
  createdBy: source.createdBy ?? null,
  project: source.project ?? null,
  gitCommitSha: source.gitCommitSha ?? null,
  job: source.job ?? null,
  distTags: source.distTags ?? [],
  suite: source.suite ?? null,
  component: source.component ?? null,
  epoch: source.epoch ?? null,
  release: source.release ?? null,
  architecture: source.architecture ?? null,
  sizeBytes: source.sizeBytes ?? null,
});

export const mockVersions = [
  mockVersion('3.2.1', '2026-06-10T00:00:00Z', {
    createdBy: mockCiPublisher,
    project: mockPublishingProject,
    gitCommitSha: MOCK_COMMIT_SHA,
    job: mockJob(),
    distTags: ['latest', 'stable'],
    sizeBytes: '16400000',
  }),
  mockVersion('2.0.0', '2026-04-02T00:00:00Z', { createdBy: mockCommitlessPublisher }),
];

export const mockAttributedVersions = [
  mockVersions[0],
  mockVersion('3.2.0', '2026-05-20T00:00:00Z', {
    createdBy: mockCiPublisher,
    project: mockPublishingProject,
    gitCommitSha: MOCK_MERGE_REQUEST_COMMIT_SHA,
    job: mockMergeRequestJob,
  }),
  mockVersion('3.1.0', '2026-05-01T00:00:00Z', {
    createdBy: mockCiPublisher,
    project: mockPublishingProject,
    gitCommitSha: MOCK_JOBLESS_COMMIT_SHA,
  }),
  mockVersions[1],
  mockVersion('1.0.0', '2026-01-05T00:00:00Z'),
];

export const mockRpmVersions = [
  mockVersion('4.1.0', '2026-06-12T00:00:00Z', {
    createdBy: mockCiPublisher,
    project: mockPublishingProject,
    gitCommitSha: MOCK_COMMIT_SHA,
    job: mockJob(),
    epoch: 2,
    release: '1.el9',
    architecture: 'x86_64',
    sizeBytes: '524288',
  }),
  mockVersion('4.0.2', '2026-05-08T00:00:00Z', {
    release: '3.el9',
    architecture: 'noarch',
  }),
];

// One version published for two architectures lists one build per architecture, each with an
// id of its own.
export const mockDebianVersions = [
  {
    ...mockVersion('4.1.0', '2026-06-12T00:00:00Z', {
      createdBy: mockCiPublisher,
      project: mockPublishingProject,
      gitCommitSha: MOCK_COMMIT_SHA,
      job: mockJob(),
      suite: 'bookworm',
      component: 'main',
      architecture: 'amd64',
      sizeBytes: '524288',
    }),
    id: '01937b2e-0000-7000-8000-000000000108',
  },
  {
    ...mockVersion('4.1.0', '2026-06-12T00:00:00Z', {
      suite: 'bookworm',
      component: 'main',
      architecture: 'arm64',
      sizeBytes: '491520',
    }),
    id: '01937b2e-0000-7000-8000-000000000109',
  },
];

export const mockVersionPage = {
  __typename: 'ArtifactCentralVersionConnection',
  nodes: mockVersions,
  pageInfo: mockPageInfo(),
};

export const mockFirstVersionPage = {
  __typename: 'ArtifactCentralVersionConnection',
  nodes: [mockVersions[0]],
  pageInfo: mockPageInfo({ hasNextPage: true, endCursor: FIRST_PAGE_END_CURSOR }),
};

export const mockSecondVersionPage = {
  __typename: 'ArtifactCentralVersionConnection',
  nodes: [mockVersions[1]],
  pageInfo: mockPageInfo({ hasPreviousPage: true, startCursor: SECOND_PAGE_START_CURSOR }),
};

const MOCK_VERSION_SIZE_BYTES = '16400384';

const mockMavenFile = ({ marker, fileName, md5 = 'd41d8cd98f00b204e9800998ecf8427e' }) => ({
  __typename: 'ArtifactCentralMavenVersionFile',
  id: `01937b2e-0000-7000-8000-0000000003${String(marker).padStart(2, '0')}`,
  fileName,
  sizeBytes: '1048576',
  sha256: 'a'.repeat(64),
  sha1: 'b'.repeat(40),
  sha512: 'c'.repeat(128),
  md5,
  createdAt: null,
});

const mockMavenFiles = [
  { fileName: 'core-3.2.1.jar' },
  { fileName: 'core-3.2.1.pom' },
  { fileName: 'core-3.2.1-sources.jar' },
  { fileName: 'core-3.2.1-javadoc.jar', md5: null },
  { fileName: 'maven-metadata.xml' },
].map((file, index) => mockMavenFile({ ...file, marker: index + 1 }));

export const mockVersionDetails = (overrides = {}) => ({
  __typename: 'ArtifactCentralVersionDetails',
  id: VERSION_IDS['3.2.1'],
  version: '3.2.1',
  createdAt: '2026-06-10T00:00:00Z',
  sizeBytes: MOCK_VERSION_SIZE_BYTES,
  createdBy: mockCiPublisherWithAvatar,
  project: mockPublishingProject,
  gitCommitSha: MOCK_COMMIT_SHA,
  job: mockJob(),
  ...overrides,
});

export const mockDebianVersionRepository = (versionOverrides = {}) => ({
  __typename: 'ArtifactCentralRepositoryDetails',
  id: mockRepository.id,
  name: 'debian-releases',
  format: 'DEBIAN',
  kind: 'HOSTED',
  package: {
    __typename: 'ArtifactCentralDebianPackageDetails',
    id: '01937b2e-0000-7000-8000-0000000004c1',
    name: 'acme-tools',
  },
  version: {
    __typename: 'ArtifactCentralVersionDetails',
    id: '01937b2e-0000-7000-8000-0000000004d1',
    version: '1.4.2-1',
    distTags: [],
    zipH1: null,
    modH1: null,
    suite: 'bookworm',
    component: 'main',
    epoch: null,
    release: null,
    architecture: 'amd64',
    fileName: 'acme-tools_1.4.2-1_amd64.deb',
    summary: null,
    sha256: 'a1b2c3d4'.repeat(8),
    createdAt: '2026-06-10T00:00:00Z',
    sizeBytes: '262144',
    createdBy: null,
    project: null,
    gitCommitSha: null,
    job: null,
    statistics: { __typename: 'ArtifactCentralVersionStatistics', filesCount: '0' },
    ...versionOverrides,
  },
});

const mockFilePage = (nodes, pageInfo = {}) => ({
  __typename: 'ArtifactCentralVersionFileConnection',
  nodes,
  pageInfo: mockPageInfo(pageInfo),
});

export const mockFirstFilePage = mockFilePage(mockMavenFiles.slice(0, 2), {
  hasNextPage: true,
  endCursor: FIRST_PAGE_END_CURSOR,
});

export const mockSecondFilePage = mockFilePage(mockMavenFiles.slice(2), {
  hasPreviousPage: true,
  startCursor: SECOND_PAGE_START_CURSOR,
});

export const MOCK_INDEX_MEDIA_TYPE = 'application/vnd.oci.image.index.v1+json';

export const MOCK_IMAGE_MEDIA_TYPE = 'application/vnd.oci.image.manifest.v1+json';

export const MOCK_RAW_ARTIFACT_TYPE = 'application/vnd.example.custom.v1+json';

const mockManifest = ({ marker, size, createdAt, ...overrides }) => ({
  __typename: 'ArtifactCentralManifest',
  id: `01937b2e-0000-7000-8000-00000000020${marker}`,
  digest: `sha256:${String(marker).repeat(64)}`,
  mediaType: MOCK_IMAGE_MEDIA_TYPE,
  artifactType: null,
  subjectDigest: null,
  size,
  createdAt,
  architecture: null,
  os: null,
  osVariant: null,
  childrenCount: 0,
  referrersCount: 0,
  tagsPreview: [],
  tagsCount: 0,
  parentsPreview: [],
  createdBy: null,
  project: null,
  gitCommitSha: null,
  job: null,
  ...overrides,
});

const MOCK_SUBJECT_MANIFESTS = [
  mockManifest({
    marker: 1,
    size: '3221225',
    createdAt: '2026-06-10T00:00:00Z',
    mediaType: MOCK_INDEX_MEDIA_TYPE,
    childrenCount: 3,
    referrersCount: 1,
    tagsPreview: ['trixie'],
    tagsCount: 1,
    createdBy: mockCiPublisher,
    project: mockPublishingProject,
    gitCommitSha: MOCK_COMMIT_SHA,
    job: mockJob(),
  }),
  mockManifest({
    marker: 2,
    size: '2097152',
    createdAt: '2026-04-02T00:00:00Z',
    architecture: 'amd64',
    os: 'linux',
    referrersCount: 4,
    parentsPreview: [`sha256:${'1'.repeat(64)}`],
    createdBy: mockCommitlessPublisher,
  }),
];

const mockReferrer = (marker, artifactType, subject) =>
  mockManifest({
    marker,
    size: '3452',
    createdAt: subject.createdAt,
    artifactType,
    subjectDigest: subject.digest,
  });

// An image Artifact Registry holds carries referrers alongside the manifests they attach to, so
// the one page every manifest read answers with carries both: a subject of each media type, and a
// referrer of each kind the Type column labels plus the two it has no label for.
export const mockManifests = [
  ...MOCK_SUBJECT_MANIFESTS,
  mockReferrer(3, 'application/vnd.dev.cosign.artifact.sig.v1+json', MOCK_SUBJECT_MANIFESTS[0]),
  mockReferrer(4, 'application/spdx+json', MOCK_SUBJECT_MANIFESTS[1]),
  mockReferrer(5, 'application/vnd.in-toto.provenance+json', MOCK_SUBJECT_MANIFESTS[1]),
  mockReferrer(6, MOCK_RAW_ARTIFACT_TYPE, MOCK_SUBJECT_MANIFESTS[1]),
  mockReferrer(7, null, MOCK_SUBJECT_MANIFESTS[1]),
];

// The rows the table labels without falling back to a raw artifact type, which is every row but
// the unrecognized referrer and the one carrying no artifact type at all.
export const mockLabelledManifests = mockManifests.slice(0, -2);

export const mockManifestPage = {
  __typename: 'ArtifactCentralManifestConnection',
  nodes: mockManifests,
  pageInfo: mockPageInfo(),
};

export const mockFirstManifestPage = {
  __typename: 'ArtifactCentralManifestConnection',
  nodes: [MOCK_SUBJECT_MANIFESTS[0]],
  pageInfo: mockPageInfo({ hasNextPage: true, endCursor: FIRST_PAGE_END_CURSOR }),
};

export const mockSecondManifestPage = {
  __typename: 'ArtifactCentralManifestConnection',
  nodes: [MOCK_SUBJECT_MANIFESTS[1]],
  pageInfo: mockPageInfo({ hasPreviousPage: true, startCursor: SECOND_PAGE_START_CURSOR }),
};

export const mockEmptyManifestPage = {
  __typename: 'ArtifactCentralManifestConnection',
  nodes: [],
  pageInfo: mockPageInfo(),
};

export const mockEmptyVersionPage = {
  __typename: 'ArtifactCentralVersionConnection',
  nodes: [],
  pageInfo: mockPageInfo(),
};

export const mockUser = {
  __typename: 'UserCore',
  id: 'gid://gitlab/User/1',
  name: 'Alex Turner',
  avatarUrl: '/uploads/-/system/user/avatar/1/avatar.png',
  webPath: '/alex-turner',
};

const ARTIFACT_CONNECTIONS = {
  DEBIAN: { images: null, packages: mockDebianPackagePage },
  DOCKER: { images: mockImagePage, packages: null },
  OCI: { images: mockImagePage, packages: null },
  MAVEN: { images: null, packages: mockMavenPackagePage },
  NPM: { images: null, packages: mockNpmPackagePage },
};

const DETAIL_FIELDS = {
  artifactsCount: '3',
  createdAt: '2026-05-12T09:24:00Z',
  createdBy: mockUser,
  updatedBy: mockUser,
  rpmSettings: null,
  debianSettings: null,
};

export const mockDetailRepository = (format = 'MAVEN', overrides = {}) => ({
  ...mockRepository,
  ...DETAIL_FIELDS,
  format,
  ...ARTIFACT_CONNECTIONS[format],
  ...overrides,
});

// The single-package read (`get_version`, `get_artifact`, `get_artifact_versions`) returns the
// detail union, so a package reached through it carries the detail typename. The list pages above
// keep the plain typename their `packages` connection returns.
const asDetailPackage = (artifactPackage, typename) => ({
  ...artifactPackage,
  __typename: typename,
});

const DEBIAN_PACKAGE_ID = '01937b2e-0000-7000-8000-000000000011';

const ARTIFACTS = {
  DOCKER: { image: mockImage('payment-service'), package: null },
  OCI: { image: mockImage('helm-charts'), package: null },
  MAVEN: {
    image: null,
    package: asDetailPackage(
      mockMavenPackage('com.company.payment', 'core'),
      'ArtifactCentralMavenPackageDetails',
    ),
  },
  NPM: {
    image: null,
    package: asDetailPackage(
      mockNpmPackage({ scope: '@company', name: '@company/design-system' }),
      'ArtifactCentralNpmPackageDetails',
    ),
  },
  DEBIAN: {
    image: null,
    package: asDetailPackage(
      { ...mockDebianPackage('payment-agent', 2), id: DEBIAN_PACKAGE_ID },
      'ArtifactCentralDebianPackageDetails',
    ),
  },
  RPM: {
    image: null,
    package: asDetailPackage(
      mockRpmPackage('payment-agent', 2),
      'ArtifactCentralRpmPackageDetails',
    ),
  },
};

export const ARTIFACT_ID_FOR = {
  DEBIAN: DEBIAN_PACKAGE_ID,
  DOCKER: ARTIFACT_IDS['payment-service'],
  OCI: ARTIFACT_IDS['helm-charts'],
  MAVEN: ARTIFACT_IDS['com.company.payment:core'],
  NPM: ARTIFACT_IDS['@company/design-system'],
  RPM: ARTIFACT_IDS['payment-agent'],
};

// The repository the artifact read resolves: its identity and the format that decides which of
// the two artifact fields answers.
export const mockArtifactRepository = (format = 'MAVEN', overrides = {}) => ({
  __typename: 'ArtifactCentralRepositoryDetails',
  id: mockRepository.id,
  name: mockRepository.name,
  kind: mockRepository.kind,
  format,
  ...overrides,
});

// An image for the container formats and a package for the rest, with null for whichever the
// format does not hold.
export const mockRepositoryArtifacts = (format) => ARTIFACTS[format];

export const MANIFEST_ID = '01937b2e-0000-7000-8000-000000000301';

export const MANIFEST_DIGEST = `sha256:${'a1b2c3d4'.repeat(8)}`;

export const MANIFEST_PARENT_DIGEST = `sha256:${'b2c3d4e5'.repeat(8)}`;

const mockManifestPlatform = ({ marker, ...overrides } = {}) => ({
  __typename: 'ArtifactCentralManifestPlatform',
  digest: `sha256:${String(marker).repeat(64)}`,
  architecture: 'amd64',
  os: 'linux',
  osVariant: null,
  ...overrides,
});

const mockManifestChildren = [
  mockManifestPlatform({ marker: 1 }),
  mockManifestPlatform({ marker: 2, architecture: 'arm64', osVariant: 'v8' }),
  mockManifestPlatform({ marker: 3, architecture: '386' }),
];

export const mockManifestDetails = ({
  childrenCount = 3,
  tags = ['latest', 'rc1', 'v1'],
  children = mockManifestChildren,
  parentDigests = [],
  size = '3221225',
  createdAt = '2026-06-10T00:00:00Z',
  architecture = null,
  os = null,
  osVariant = null,
  referrersCount = 2,
  ...overrides
} = {}) => ({
  __typename: 'ArtifactCentralManifestDetails',
  id: MANIFEST_ID,
  digest: MANIFEST_DIGEST,
  mediaType: MOCK_INDEX_MEDIA_TYPE,
  artifactType: null,
  subjectDigest: null,
  childrenCount,
  tags,
  children,
  parentDigests,
  size,
  createdAt,
  architecture,
  os,
  osVariant,
  referrersCount,
  createdBy: null,
  project: null,
  gitCommitSha: null,
  job: null,
  ...overrides,
});

export const mockManifestImageDetails = (overrides = {}) =>
  mockManifestDetails({
    mediaType: MOCK_IMAGE_MEDIA_TYPE,
    childrenCount: 0,
    children: [],
    parentDigests: [MANIFEST_PARENT_DIGEST],
    architecture: 'amd64',
    os: 'linux',
    ...overrides,
  });

export const MOCK_SIGNATURE_ARTIFACT_TYPE = 'application/vnd.dev.cosign.artifact.sig.v1+json';

export const mockManifestReferrer = ({ marker = 'c', ...overrides } = {}) => ({
  __typename: 'ArtifactCentralManifest',
  id: `01937b2e-0000-7000-8000-0000000004${String(marker).charCodeAt(0)}`,
  digest: `sha256:${String(marker).repeat(64).slice(0, 64)}`,
  mediaType: MOCK_IMAGE_MEDIA_TYPE,
  artifactType: MOCK_SIGNATURE_ARTIFACT_TYPE,
  subjectDigest: MANIFEST_DIGEST,
  createdAt: '2026-06-12T00:00:00Z',
  ...overrides,
});

export const mockManifestReferrers = (nodes = [mockManifestReferrer()], pageInfo = {}) => ({
  __typename: 'ArtifactCentralManifestConnection',
  nodes,
  pageInfo: {
    __typename: 'PageInfo',
    hasNextPage: false,
    hasPreviousPage: false,
    startCursor: null,
    endCursor: null,
    ...pageInfo,
  },
});

export const mockManifestReferrersRepository = ({
  format = 'DOCKER',
  referrers = mockManifestReferrers(),
  manifest = {
    __typename: 'ArtifactCentralManifestDetails',
    id: MANIFEST_ID,
    referrers,
  },
  ...overrides
} = {}) => ({
  __typename: 'ArtifactCentralRepositoryDetails',
  id: mockRepository.id,
  name: mockRepository.name,
  format,
  manifest,
  ...overrides,
});

// Pretty-printed with a trailing newline, so a view that trims or re-indents it no longer matches.
export const MOCK_MANIFEST_PAYLOAD = `{
   "schemaVersion": 2,
   "mediaType": "${MOCK_INDEX_MEDIA_TYPE}",
   "manifests": []
}
`;

// The Manifest tab's read: the repository and the manifest identities, and the payload alone.
export const mockManifestPayloadRepository = ({
  payload = MOCK_MANIFEST_PAYLOAD,
  manifest = { __typename: 'ArtifactCentralManifestDetails', id: MANIFEST_ID, payload },
  ...overrides
} = {}) => ({
  __typename: 'ArtifactCentralRepositoryDetails',
  id: mockRepository.id,
  name: mockRepository.name,
  manifest,
  ...overrides,
});

export const mockManifestRepository = ({
  format = 'DOCKER',
  kind = 'HOSTED',
  manifest = mockManifestDetails(),
  image = mockImage('payment-service'),
  ...overrides
} = {}) => ({
  __typename: 'ArtifactCentralRepositoryDetails',
  id: mockRepository.id,
  name: mockRepository.name,
  format,
  kind,
  image,
  manifest,
  ...overrides,
});

export const mockArtifactRegistryResponse = (registry = mockArtifactRegistry()) => ({
  data: {
    organization: {
      __typename: 'Organization',
      id: ORGANIZATION_GID,
      artifactCentral: registry,
    },
  },
});

export const mockRpmSigningKey = (overrides = {}) => ({
  __typename: 'ArtifactCentralRpmSigningKey',
  id: '01937b2e-0000-7000-8000-000000000901',
  name: 'release-key',
  algorithm: 'RSA4096',
  fingerprint: '0123456789ABCDEF0123456789ABCDEF01234567',
  default: true,
  repositoriesCount: 0,
  ...overrides,
});

export const mockRpmSigningKeysResponse = ({
  nodes = [
    mockRpmSigningKey({
      publicKey:
        '-----BEGIN PGP PUBLIC KEY BLOCK-----\n\nmQINBGrelease\n-----END PGP PUBLIC KEY BLOCK-----\n',
    }),
    mockRpmSigningKey({
      id: '01937b2e-0000-7000-8000-000000000902',
      name: 'legacy-key',
      algorithm: 'RSA3072',
      fingerprint: 'FEDCBA9876543210FEDCBA9876543210FEDCBA98',
      publicKey:
        '-----BEGIN PGP PUBLIC KEY BLOCK-----\n\nmQINBGlegacy\n-----END PGP PUBLIC KEY BLOCK-----\n',
      default: false,
    }),
  ],
  hasNextPage = false,
  hasPreviousPage = false,
} = {}) =>
  mockArtifactRegistryResponse({
    __typename: 'ArtifactCentral',
    id: REGISTRY_ID,
    rpmSigningKeys: {
      __typename: 'ArtifactCentralRpmSigningKeyConnection',
      // The list query selects publicKey and mockRpmSigningKey() (the create mutation shape) has none.
      nodes: nodes.map((node) => ({ publicKey: null, ...node })),
      pageInfo: {
        __typename: 'PageInfo',
        hasNextPage,
        hasPreviousPage,
        startCursor: 'start-cursor',
        endCursor: 'end-cursor',
      },
    },
  });

export const mockCreateRpmSigningKeyResponse = ({
  signingKey = mockRpmSigningKey(),
  errors = [],
} = {}) => ({
  data: {
    createSigningKey: {
      __typename: 'ArtifactCentralRpmSigningKeyCreatePayload',
      signingKey,
      errors,
    },
  },
});

export const mockSetDefaultRpmSigningKeyResponse = ({
  signingKey = mockRpmSigningKey(),
  errors = [],
} = {}) => ({
  data: {
    setDefaultSigningKey: {
      __typename: 'ArtifactCentralRpmSigningKeySetDefaultPayload',
      signingKey,
      errors,
    },
  },
});

export const mockDebianSigningKey = (overrides = {}) => ({
  __typename: 'ArtifactCentralDebianSigningKey',
  id: '01937b2e-0000-7000-8000-000000000a01',
  name: 'apt-key',
  algorithm: 'RSA4096',
  fingerprint: 'ABCDEF0123456789ABCDEF0123456789ABCDEF01',
  default: true,
  repositoriesCount: 0,
  ...overrides,
});

export const mockDebianSigningKeysResponse = ({
  nodes = [mockDebianSigningKey()],
  hasNextPage = false,
  hasPreviousPage = false,
} = {}) =>
  mockArtifactRegistryResponse({
    __typename: 'ArtifactCentral',
    id: REGISTRY_ID,
    debianSigningKeys: {
      __typename: 'ArtifactCentralDebianSigningKeyConnection',
      nodes: nodes.map((node) => ({ publicKey: null, ...node })),
      pageInfo: {
        __typename: 'PageInfo',
        hasNextPage,
        hasPreviousPage,
        startCursor: 'start-cursor',
        endCursor: 'end-cursor',
      },
    },
  });

export const mockCreateDebianSigningKeyResponse = ({
  signingKey = mockDebianSigningKey(),
  errors = [],
} = {}) => ({
  data: {
    createSigningKey: {
      __typename: 'ArtifactCentralDebianSigningKeyCreatePayload',
      signingKey,
      errors,
    },
  },
});

export const mockSetDefaultDebianSigningKeyResponse = ({
  signingKey = mockDebianSigningKey(),
  errors = [],
} = {}) => ({
  data: {
    setDefaultSigningKey: {
      __typename: 'ArtifactCentralDebianSigningKeySetDefaultPayload',
      signingKey,
      errors,
    },
  },
});

export const mockDeleteRpmSigningKeyResponse = ({ deleted = true, errors = [] } = {}) => ({
  data: {
    deleteSigningKey: {
      __typename: 'ArtifactCentralRpmSigningKeyDeletePayload',
      deleted,
      errors,
    },
  },
});

export const mockDeleteDebianSigningKeyResponse = ({ deleted = true, errors = [] } = {}) => ({
  data: {
    deleteSigningKey: {
      __typename: 'ArtifactCentralDebianSigningKeyDeletePayload',
      deleted,
      errors,
    },
  },
});

export const mockRegistryPermissionsResponse = (userPermissions = mockNamespacePermissions()) =>
  mockArtifactRegistryResponse({
    __typename: 'ArtifactCentral',
    id: REGISTRY_ID,
    userPermissions,
  });

// `statistics: null` models an unresolved read the registry parent reports as no figures.
export const mockNamespaceStatisticsResponse = (statistics = mockNamespaceStatistics()) => ({
  data: {
    organization: {
      __typename: 'Organization',
      id: ORGANIZATION_GID,
      artifactCentral: { __typename: 'ArtifactCentral', id: REGISTRY_ID, statistics },
    },
  },
});

export const mockRepositoriesResponse = (connection) => ({
  data: {
    organization: {
      __typename: 'Organization',
      id: ORGANIZATION_GID,
      artifactCentralRepositories: connection,
    },
  },
});

// The connection caches under a filter-keyed field, so these match the field rather than a
// bare key, which would report it absent whether or not the eviction ran.
export const cachedRepositoriesConnections = (cache) =>
  Object.keys(
    cache.extract()[cache.identify({ __typename: 'Organization', id: ORGANIZATION_GID })] ?? {},
  ).filter((key) => /^artifactCentralRepositories[:(]/.test(key));

export const hasCachedRepositoriesConnection = (cache) =>
  cachedRepositoriesConnections(cache).length > 0;

export const mockRepositoryResponse = (repository) => ({
  data: {
    organization: {
      __typename: 'Organization',
      id: ORGANIZATION_GID,
      artifactCentralRepository: repository,
    },
  },
});

const MANIFEST_PAYLOAD_PATH = ['organization', 'artifactCentralRepository', 'manifest', 'payload'];

// The raw read failing alone, on a 429 or a 5xx: the manifest resolves with a null payload beside a
// field error.
export const mockManifestPayloadReadFailure = () => ({
  errors: [
    { message: 'The Artifact Registry service is unavailable.', path: MANIFEST_PAYLOAD_PATH },
  ],
  data: mockRepositoryResponse(mockManifestPayloadRepository({ payload: null })).data,
});

// A raw read AR refuses for the namespace's state: a 403 with a reason code, which GraphQL passes on
// as the error's code.
export const mockManifestNamespaceStateFailure = (code = 'namespace_disabled') => ({
  errors: [
    {
      message: 'The namespace is disabled.',
      path: MANIFEST_PAYLOAD_PATH,
      extensions: { code, request_id: 'req-namespace-state' },
    },
  ],
  data: mockRepositoryResponse(mockManifestPayloadRepository({ payload: null })).data,
});

// The tab's own manifest read failing: the manifest resolves null beside the error.
export const mockManifestReadFailure = () => ({
  errors: [
    {
      message: 'The Artifact Registry service is unavailable.',
      path: MANIFEST_PAYLOAD_PATH.slice(0, -1),
    },
  ],
  data: mockRepositoryResponse(mockManifestPayloadRepository({ manifest: null })).data,
});

// The repository the create and update payloads select, which is also the field set the edit
// prefill reads.
export const mockWrittenRepository = (overrides = {}) => ({
  __typename: 'ArtifactCentralRepository',
  id: mockRepository.id,
  name: mockRepository.name,
  format: mockRepository.format,
  kind: mockRepository.kind,
  visibility: mockRepository.visibility,
  description: mockRepository.description,
  settings: null,
  rpmSettings: null,
  debianSettings: null,
  ...overrides,
});

export const mockPrefilledRepository = (overrides = {}) => ({
  ...mockWrittenRepository(overrides),
  __typename: 'ArtifactCentralRepositoryDetails',
});

// A GraphQL response keys its data by the alias the document declares, which is why these
// carry `createRepository` rather than the schema's field name.
export const mockCreateRepositoryResponse = ({
  repository = mockWrittenRepository(),
  errors = [],
  refusedUpstreamRepositoryId = null,
} = {}) => ({
  data: {
    createRepository: {
      __typename: 'ArtifactCentralRepositoryCreatePayload',
      repository,
      errors,
      refusedUpstreamRepositoryId,
    },
  },
});

export const mockUpdateRepositoryResponse = ({
  repository = mockWrittenRepository(),
  errors = [],
  refusedUpstreamRepositoryId = null,
} = {}) => ({
  data: {
    updateRepository: {
      __typename: 'ArtifactCentralRepositoryUpdatePayload',
      repository,
      errors,
      refusedUpstreamRepositoryId,
    },
  },
});

export const mockDeleteRepositoryResponse = ({ errors = [] } = {}) => ({
  data: {
    deleteRepository: {
      __typename: 'ArtifactCentralRepositoryDeletePayload',
      errors,
    },
  },
});

export const mockClearRepositoryCacheResponse = ({ errors = [] } = {}) => ({
  data: {
    clearRepositoryCache: {
      __typename: 'ArtifactCentralRepositoryArtifactsDeletePayload',
      errors,
    },
  },
});

export const mockDissociateUpstreamRepositoryResponse = ({ errors = [] } = {}) => ({
  data: {
    dissociateUpstreamRepository: {
      __typename: 'ArtifactCentralUpstreamRepositoryDissociatePayload',
      errors,
    },
  },
});

export const mockDeleteArtifactResponse = ({ errors = [] } = {}) => ({
  data: {
    deleteArtifact: {
      __typename: 'ArtifactCentralArtifactDeletePayload',
      errors,
    },
  },
});

export const mockDeleteVersionResponse = ({ errors = [] } = {}) => ({
  data: {
    deleteVersion: {
      __typename: 'ArtifactCentralVersionDeletePayload',
      errors,
    },
  },
});

export const mockDeleteManifestResponse = ({ errors = [] } = {}) => ({
  data: {
    deleteManifest: {
      __typename: 'ArtifactCentralManifestDeletePayload',
      errors,
    },
  },
});

export const mockUpstreamSettings = ({
  url = REMOTE_UPSTREAM_URL,
  lastHealthStatus = 'HEALTHY',
} = {}) => ({
  __typename: 'ArtifactCentralUpstreamRepositorySummarySettings',
  url,
  lastHealthStatus,
});

export const mockUpstreamSummary = ({
  id = 'd1000000-0000-4000-8000-000000000001',
  name = 'maven-central-proxy',
  format = 'MAVEN',
  kind = 'REMOTE',
  userPermissions = mockRepositoryPermissions(),
  sizeBytes = '0',
  settings = kind === 'REMOTE' ? mockUpstreamSettings() : null,
} = {}) => ({
  __typename: 'ArtifactCentralUpstreamRepositorySummary',
  id,
  name,
  format,
  kind,
  userPermissions,
  sizeBytes,
  settings,
});

export const mockUpstreamAssociation = ({
  id,
  position,
  upstreamId,
  name,
  format,
  kind,
  sizeBytes,
  settings,
}) => ({
  __typename: 'ArtifactCentralUpstreamRepositoryAssociation',
  id,
  position,
  upstreamRepository: mockUpstreamSummary({
    id: upstreamId,
    name,
    format,
    kind,
    sizeBytes,
    settings,
  }),
});

export const mockUpstreamRepositories = [
  mockUpstreamAssociation({
    id: 'a1000000-0000-4000-8000-000000000001',
    upstreamId: 'd1000000-0000-4000-8000-000000000001',
    position: 1,
    name: 'maven-central-proxy',
    format: 'MAVEN',
    kind: 'REMOTE',
    sizeBytes: '1536000',
  }),
  mockUpstreamAssociation({
    id: 'a1000000-0000-4000-8000-000000000002',
    upstreamId: 'd1000000-0000-4000-8000-000000000002',
    position: 2,
    name: 'payments-releases',
    format: 'MAVEN',
    kind: 'HOSTED',
  }),
  mockUpstreamAssociation({
    id: 'a1000000-0000-4000-8000-000000000003',
    upstreamId: 'd1000000-0000-4000-8000-000000000003',
    position: 3,
    name: 'platform-snapshots',
    format: 'MAVEN',
    kind: 'HOSTED',
    sizeBytes: '2048',
  }),
];

export const mockPartlyReadableUpstreamRepositories = [
  mockUpstreamAssociation({
    id: 'a2000000-0000-4000-8000-000000000001',
    upstreamId: 'd2000000-0000-4000-8000-000000000001',
    position: 1,
    name: 'maven-central-proxy',
    format: 'MAVEN',
    kind: 'REMOTE',
    sizeBytes: '1536000',
  }),
  mockUpstreamAssociation({
    id: 'a2000000-0000-4000-8000-000000000002',
    upstreamId: 'd2000000-0000-4000-8000-000000000002',
    position: 2,
    name: 'vendor-mirror',
    format: 'MAVEN',
    kind: 'REMOTE',
    sizeBytes: null,
    settings: null,
  }),
  mockUpstreamAssociation({
    id: 'a2000000-0000-4000-8000-000000000003',
    upstreamId: 'd2000000-0000-4000-8000-000000000003',
    position: 3,
    name: 'payments-releases',
    format: 'MAVEN',
    kind: 'HOSTED',
  }),
];

export const mockMixedContainerUpstreamRepositories = [
  mockUpstreamAssociation({
    id: 'b1000000-0000-4000-8000-000000000001',
    upstreamId: 'e1000000-0000-4000-8000-000000000001',
    position: 1,
    name: 'docker-hub-proxy',
    format: 'DOCKER',
    kind: 'REMOTE',
    sizeBytes: '52428800',
    settings: mockUpstreamSettings({
      url: 'https://registry-1.docker.io',
      lastHealthStatus: 'UNHEALTHY',
    }),
  }),
  mockUpstreamAssociation({
    id: 'b1000000-0000-4000-8000-000000000002',
    upstreamId: 'e1000000-0000-4000-8000-000000000002',
    position: 2,
    name: 'base-images',
    format: 'OCI',
    kind: 'HOSTED',
  }),
];

export const mockFullUpstreamRepositories = Array.from({ length: 20 }, (_, index) =>
  mockUpstreamAssociation({
    id: `c1000000-0000-4000-8000-${String(index + 1).padStart(12, '0')}`,
    upstreamId: `f1000000-0000-4000-8000-${String(index + 1).padStart(12, '0')}`,
    position: index + 1,
    name: `source-${String(index + 1).padStart(2, '0')}`,
    format: 'MAVEN',
    kind: index % 2 === 0 ? 'HOSTED' : 'REMOTE',
    sizeBytes: String((index + 1) * 1024),
    settings:
      index % 2 === 0
        ? null
        : mockUpstreamSettings({
            lastHealthStatus: ['HEALTHY', 'UNHEALTHY', 'UNKNOWN'][((index - 1) / 2) % 3],
          }),
  }),
);

export const mockUpstreamRepositoriesResponse = ({
  name,
  kind = 'VIRTUAL',
  upstreamRepositories = mockUpstreamRepositories,
}) => ({
  data: {
    organization: {
      __typename: 'Organization',
      id: ORGANIZATION_GID,
      artifactCentralRepository: {
        __typename: 'ArtifactCentralRepositoryDetails',
        id: REPOSITORY_ID,
        name,
        kind,
        upstreamRepositories,
      },
    },
  },
});

export const mockUpstreamSources = [
  {
    id: 'd1000000-0000-4000-8000-000000000001',
    name: 'maven-central-proxy',
    kind: 'REMOTE',
    url: 'https://repo.maven.apache.org/maven2',
    sizeBytes: '2048',
  },
  {
    id: 'd1000000-0000-4000-8000-000000000002',
    name: 'payments-releases',
    kind: 'HOSTED',
    url: null,
    sizeBytes: '1048576',
  },
  {
    id: 'd1000000-0000-4000-8000-000000000003',
    name: 'platform-snapshots',
    kind: 'HOSTED',
    url: null,
    sizeBytes: null,
  },
];

const mockCandidate = ({ id, name, format, kind, sizeBytes = null, url = null }) => ({
  __typename: 'ArtifactCentralRepository',
  id,
  name,
  format,
  kind,
  sizeBytes,
  settings: url ? { __typename: 'ArtifactCentralRemoteSettings', url } : null,
});

export const mockUpstreamRepositoryCandidatePages = [
  {
    __typename: 'ArtifactCentralRepositoryConnection',
    nodes: [
      mockCandidate({
        id: 'c1000000-0000-4000-8000-000000000001',
        name: 'platform-libs',
        format: 'MAVEN',
        kind: 'HOSTED',
        sizeBytes: '4096',
      }),
      mockCandidate({
        id: 'c1000000-0000-4000-8000-000000000002',
        name: 'maven-central',
        format: 'MAVEN',
        kind: 'REMOTE',
        url: 'https://repo1.maven.org/maven2',
      }),
      mockCandidate({
        id: 'd1000000-0000-4000-8000-000000000001',
        name: 'maven-central-proxy',
        format: 'MAVEN',
        kind: 'REMOTE',
        url: 'https://repo.maven.apache.org/maven2',
      }),
    ],
    pageInfo: mockPageInfo({ hasNextPage: true, endCursor: 'Y2FuZGlkYXRlcy1wYWdlLTE=' }),
  },
  {
    __typename: 'ArtifactCentralRepositoryConnection',
    nodes: [
      mockCandidate({
        id: 'c1000000-0000-4000-8000-000000000004',
        name: 'spring-releases',
        format: 'MAVEN',
        kind: 'REMOTE',
        url: 'https://repo.spring.io/release',
      }),
    ],
    pageInfo: mockPageInfo(),
  },
];

export const mockEmptyUpstreamRepositoryCandidatePage = {
  __typename: 'ArtifactCentralRepositoryConnection',
  nodes: [],
  pageInfo: mockPageInfo(),
};

export const mockUpstreamRepositoryCandidatesResponse = (connection) => ({
  data: {
    organization: {
      __typename: 'Organization',
      id: ORGANIZATION_GID,
      artifactCentralRepositories: connection,
    },
  },
});

const BREADCRUMB_STATE_KEY = 'artifact_registry_breadcrumb';

export const createBreadCrumbState = () =>
  observable(BREADCRUMB_STATE_KEY, {
    artifactName: '',
    versionName: '',
    manifestName: '',
    updateArtifactName(value) {
      this.artifactName = value;
    },
    updateVersionName(value) {
      this.versionName = value;
    },
    updateManifestName(value) {
      this.manifestName = value;
    },
  });

export const resetBreadCrumbState = () => resetObservable(BREADCRUMB_STATE_KEY);

const COMPONENTS = [
  'core',
  'api',
  'gateway',
  'auth',
  'billing',
  'catalog',
  'checkout',
  'client',
  'common',
  'config',
  'crypto',
  'dashboard',
  'events',
  'hooks',
  'icons',
  'ledger',
  'logging',
  'metrics',
  'notifier',
  'parser',
  'runtime',
  'scheduler',
  'storage',
  'telemetry',
  'utils',
];

const MAVEN_GROUP_PREFIX = 'com.example';

const NPM_SCOPE = '@company';

const MIN_ARTIFACTS = 3;

const MAX_ARTIFACTS = COMPONENTS.length;

// Every third npm package is unscoped, so a browser shows both the scoped and the unscoped
// display name.
const UNSCOPED_EVERY = 3;

const MIN_VERSIONS = 2;

const MAX_VERSIONS = 40;

const PATCHES_PER_MINOR = 5;

const MIN_VERSION_BYTES = 4096;

const MAX_VERSION_BYTES = 104857600;

const UNSIZED_EVERY = 4;

const ZERO_SIZED_POSITION = 1;

const MAVEN_SNAPSHOT_SUFFIX = '-SNAPSHOT';

const MAVEN_SNAPSHOT_POSITION = 0;

const PRERELEASE = '-rc.1';

const publisher = (id, name) => ({
  __typename: 'UserCore',
  id: convertToGraphQLId(TYPENAME_USER, id),
  name,
  avatarUrl: null,
});

const CI_PUBLISHER = publisher(1, 'Alex Turner');

const MANUAL_PUBLISHER = publisher(2, 'Maria Santos');

const PUBLISHING_PROJECT_FULL_PATH = 'gitlab-org/payments-svc';

const PUBLISHING_PROJECT = {
  __typename: TYPENAME_PROJECT,
  id: convertToGraphQLId(TYPENAME_PROJECT, 1),
  name: 'payments-svc',
  fullPath: PUBLISHING_PROJECT_FULL_PATH,
  webPath: joinPaths('/', PUBLISHING_PROJECT_FULL_PATH),
};

// Artifact Registry makes the commit, the project, and the publisher nullable independently of one
// another, so the ladder walks every shape the version sidebar has to degrade through rather than
// attributing every version the same way.
const PUBLISH_SHAPES = [
  { fromCommit: true, project: PUBLISHING_PROJECT, createdBy: CI_PUBLISHER, ref: 'main' },
  { fromCommit: false, project: null, createdBy: MANUAL_PUBLISHER },
  { fromCommit: true, project: PUBLISHING_PROJECT, createdBy: null },
  {
    fromCommit: true,
    project: PUBLISHING_PROJECT,
    createdBy: CI_PUBLISHER,
    ref: 'refs/merge-requests/42/head',
  },
  { fromCommit: false, project: null, createdBy: null },
];

const PUBLISH_INTERVAL_DAYS = 2;

// How long ago a package's newest release can fall, so two packages' versions are not dated alike.
const PUBLISH_SPREAD_DAYS = 30;

// Pick a replacement pair only if every `hash * MULTIPLIER` stays exactly representable:
// past that, float rounding makes the hash non-deterministic and ids start colliding.
const hashOf = (seed) => {
  const MODULUS = 2147483647;
  const MULTIPLIER = 16807;

  return [...seed].reduce(
    (hash, character) => (hash * MULTIPLIER + character.codePointAt(0)) % MODULUS,
    1,
  );
};

const HEX_DIGITS_PER_HASH = 8;

const UUID_HEX_DIGITS = 32;

const hexFrom = (seed) => hashOf(seed).toString(16).padStart(HEX_DIGITS_PER_HASH, '0');

const hexOfWidth = (seed, digits) =>
  Array.from({ length: digits / HEX_DIGITS_PER_HASH }, (_, chunk) =>
    hexFrom(`${seed}$${chunk}`),
  ).join('');

const SHA_HEX_DIGITS = 40;

// A git sha at its full hex width, since the table shortens it for display and addresses the
// commit with the whole string.
const shaFrom = (seed) => hexOfWidth(seed, SHA_HEX_DIGITS);

const uuidFrom = (seed) => {
  const digits = Array.from({ length: UUID_HEX_DIGITS / HEX_DIGITS_PER_HASH }, (_, chunk) =>
    hexFrom(`${seed}#${chunk}`),
  ).join('');

  return [
    digits.slice(0, 8),
    digits.slice(8, 12),
    digits.slice(12, 16),
    digits.slice(16, 20),
    digits.slice(20),
  ].join('-');
};

const artifactId = (name, index) => uuidFrom(`${name}#${index}`);

// Dated back from midnight rather than from the moment of the call, so two reads a moment apart
// date one ladder identically, and read per ladder rather than captured once, so a ladder follows
// the clock in force when it is generated. Nothing it dates falls after midnight, so every release
// reads as published already.
const publishedAt = (daysAgo) => {
  const midnight = getStartOfDay(new Date(), { utc: true }).getTime();

  return new Date(midnight - daysAgo * MILLISECONDS_IN_DAY).toISOString();
};

// The major follows the package's position, so two packages of one repository do not both read as
// one ladder; the minor and the patch follow the release's, so no two releases of one package read
// as one version.
const versionNumber = (index, position) =>
  `${index + 1}.${Math.floor(position / PATCHES_PER_MINOR)}.${position % PATCHES_PER_MINOR}`;

// A String, which is what the BigInt scalar the schema carries for a size serializes to.
const sizedBetween = (seed, minBytes, maxBytes) =>
  String(minBytes + (hashOf(seed) % (maxBytes - minBytes + 1)));

const versionSize = (seed, position) => {
  if (position === ZERO_SIZED_POSITION) return '0';

  if (hashOf(`${seed}#sized`) % UNSIZED_EVERY === 0) return null;

  return sizedBetween(`${seed}#size`, MIN_VERSION_BYTES, MAX_VERSION_BYTES);
};

const JOB_ID_BASE = 1000;

const JOB_ID_SPAN = 9000;

const ladderJob = (seed, refName) => {
  if (!refName) return null;

  const id = JOB_ID_BASE + (hashOf(`${seed}#job`) % JOB_ID_SPAN);

  return {
    __typename: 'CiJob',
    id: convertToGraphQLId(TYPENAME_CI_BUILD, id),
    webPath: joinPaths('/', PUBLISHING_PROJECT_FULL_PATH, '-/jobs', String(id)),
    refName,
    refPath: joinPaths('/', PUBLISHING_PROJECT_FULL_PATH, '-/commits', refName),
  };
};

// Seeded on the artifact's position rather than on the format, so the ladder under an artifact id
// is the same ladder whichever shape a read renders that artifact as.
const versionLadder = (name, index) => {
  const count =
    MIN_VERSIONS + (hashOf(`${name}#${index}#versions`) % (MAX_VERSIONS - MIN_VERSIONS + 1));
  const newestDaysAgo = hashOf(`${name}#${index}#published`) % PUBLISH_SPREAD_DAYS;

  return Array.from({ length: count }, (_, position) => {
    const seed = `${name}#${index}#version#${position}`;
    const { fromCommit, project, createdBy, ref } =
      PUBLISH_SHAPES[position % PUBLISH_SHAPES.length];

    return {
      __typename: TYPENAME_ARTIFACT_REGISTRY_VERSION_DETAILS,
      id: uuidFrom(seed),
      version: `${versionNumber(index, position)}${position === count - 1 ? PRERELEASE : ''}`,
      createdAt: publishedAt(newestDaysAgo + (count - 1 - position) * PUBLISH_INTERVAL_DAYS),
      createdBy,
      project,
      gitCommitSha: fromCommit ? shaFrom(seed) : null,
      job: ladderJob(seed, ref),
      distTags: [],
      sizeBytes: versionSize(seed, position),
    };
  });
};

const NPM_DIST_TAGS_BY_OFFSET_FROM_NEWEST = [['next'], ['latest']];

const withNpmDistTags = (versions) =>
  versions.map((version, position) => ({
    ...version,
    distTags: NPM_DIST_TAGS_BY_OFFSET_FROM_NEWEST[versions.length - 1 - position] ?? [],
  }));

// The Maven snapshot suffix follows the format, which the format-blind ladder above cannot
// seed. Layered on afterwards, alongside the npm dist-tags.
const withFormatDetail = (versions, format) => {
  if (!format) return versions;

  if (format === REPOSITORY_FORMAT_NPM) return withNpmDistTags(versions);

  return versions.map((version, position) =>
    position === MAVEN_SNAPSHOT_POSITION
      ? { ...version, version: `${version.version}${MAVEN_SNAPSHOT_SUFFIX}` }
      : version,
  );
};

const ladderPosition = (id) => hashOf(id) % MAX_ARTIFACTS;

export const versionLadderFor = (id, format) =>
  withFormatDetail(versionLadder(id, ladderPosition(id)), format);

// The repository name leads every readable name below, so a browser can tell which repository
// it is looking at.
const image = (name, index) => ({
  __typename: TYPENAME_ARTIFACT_REGISTRY_IMAGE,
  id: artifactId(name, index),
  name: `${name}/${COMPONENTS[index]}`,
});

const mavenPackage = (name, index) => ({
  __typename: TYPENAME_ARTIFACT_REGISTRY_MAVEN_PACKAGE,
  id: artifactId(name, index),
  groupId: `${MAVEN_GROUP_PREFIX}.${name}`,
  artifactId: COMPONENTS[index],
});

const debianPackage = (name, index) => ({
  __typename: 'ArtifactCentralDebianPackage',
  id: artifactId(name, index),
  name: `${name}-${COMPONENTS[index]}`,
});

const rpmPackage = (name, index) => ({
  __typename: 'ArtifactCentralRpmPackage',
  id: artifactId(name, index),
  name: `${name}-${COMPONENTS[index]}`,
});

const npmPackage = (name, index) => {
  const id = artifactId(name, index);
  const scope = index % UNSCOPED_EVERY === 0 ? null : NPM_SCOPE;
  const bareName = `${name}-${COMPONENTS[index]}`;

  return {
    __typename: TYPENAME_ARTIFACT_REGISTRY_NPM_PACKAGE,
    id,
    name: scope ? `${scope}/${bareName}` : bareName,
    scope,
  };
};

// The container formats share the image shape because a repository of either holds images,
// which is also why one set of OCI Distribution Spec endpoints serves both.
const artifactBuilder = (format) => {
  if (isContainerFormat(format)) return image;

  if (format === REPOSITORY_FORMAT_DEBIAN) return debianPackage;
  if (format === REPOSITORY_FORMAT_NPM) return npmPackage;
  if (format === REPOSITORY_FORMAT_RPM) return rpmPackage;

  return mavenPackage;
};

const artifactCount = (name) =>
  MIN_ARTIFACTS + (hashOf(name) % (MAX_ARTIFACTS - MIN_ARTIFACTS + 1));

export const mockArtifacts = (name, format) => {
  const build = artifactBuilder(format);

  return Array.from({ length: artifactCount(name) }, (_, index) => build(name, index));
};

export const mockRoleAssignmentsLastPage = {
  __typename: 'ArtifactCentralRoleAssignmentConnection',
  nodes: [
    {
      __typename: 'ArtifactCentralRoleAssignment',
      role: 'ARTIFACT_MANAGER',
      inheritedRole: null,
      assignee: {
        __typename: 'UserCore',
        id: convertToGraphQLId(TYPENAME_USER, 901),
        name: 'Morgan Manager',
        username: 'morgan-manager',
        avatarUrl: null,
        webPath: '/morgan-manager',
      },
      grantedBy: {
        __typename: 'UserCore',
        id: convertToGraphQLId(TYPENAME_USER, 900),
        name: 'Avery Admin',
        webPath: '/avery-admin',
      },
    },
  ],
  pageInfo: { __typename: 'PageInfo', hasNextPage: false, endCursor: null },
};

export const mockRoleAssignmentsTwoMembers = {
  ...mockRoleAssignmentsLastPage,
  nodes: [
    ...mockRoleAssignmentsLastPage.nodes,
    {
      __typename: 'ArtifactCentralRoleAssignment',
      role: 'ARTIFACT_VIEWER',
      inheritedRole: null,
      assignee: {
        __typename: 'UserCore',
        id: convertToGraphQLId(TYPENAME_USER, 902),
        name: 'Val Viewer',
        username: 'val-viewer',
        avatarUrl: null,
        webPath: '/val-viewer',
      },
      grantedBy: null,
    },
  ],
};

export const mockRoleAssignmentsErrorResponse = (code) => ({
  errors: [
    {
      message: 'The role assignment lookup could not be completed.',
      extensions: code ? { code } : {},
    },
  ],
});

export const mockInheritedRoleErrorResponse = (connection) => ({
  data: { artifactCentralRoleAssignments: connection },
  errors: connection.nodes.map((_, index) => ({
    message: 'The role assignment lookup could not be completed.',
    path: ['artifactCentralRoleAssignments', 'nodes', index, 'inheritedRole'],
    extensions: { code: 'unavailable' },
  })),
});

export const mockCurrentUserAccessResponse = (access = {}) => ({
  data: {
    organization: {
      __typename: 'Organization',
      id: ORGANIZATION_GID,
      artifactCentralRepository: {
        __typename: 'ArtifactCentralRepositoryDetails',
        id: REPOSITORY_ID,
        name: 'payment-core',
        currentUserAccess: {
          __typename: 'ArtifactCentralCurrentUserAccess',
          retainsAccess: false,
          remainsAdmin: false,
          canReadInheritedRoles: false,
          ...access,
        },
      },
    },
  },
});

export const mockAssignableUser = ({ id, name, username, inheritedRole = null }) => ({
  __typename: 'ArtifactCentralAssignableUser',
  user: {
    __typename: 'UserCore',
    id: convertToGraphQLId(TYPENAME_USER, id),
    name,
    username,
    avatarUrl: `/uploads/avatar-${id}.png`,
  },
  inheritedRole,
});

export const mockAssignableUsers = [
  mockAssignableUser({
    id: 901,
    name: 'Morgan Manager',
    username: 'morgan-manager',
    inheritedRole: 'ARTIFACT_VIEWER',
  }),
  mockAssignableUser({ id: 902, name: 'Alix Archer', username: 'alix-archer' }),
  mockAssignableUser({ id: 903, name: 'Ali Ahmed', username: 'ali-ahmed' }),
];

export const mockAssignableUsersPageInfo = (endCursor = null) => ({
  __typename: 'PageInfo',
  hasNextPage: Boolean(endCursor),
  endCursor,
});

export const mockAssignableUsersResponse = (
  users = mockAssignableUsers,
  errors,
  pageInfo = mockAssignableUsersPageInfo(),
) => ({
  data: {
    organization: {
      __typename: 'Organization',
      id: ORGANIZATION_GID,
      artifactCentralRepository: {
        __typename: 'ArtifactCentralRepositoryDetails',
        id: REPOSITORY_ID,
        name: 'payment-core',
        assignableUsers: users && {
          __typename: 'ArtifactCentralAssignableUserConnection',
          nodes: users,
          pageInfo,
        },
      },
    },
  },
  ...(errors && { errors }),
});

export const mockAssignableUsersErrorResponse = (code) =>
  mockAssignableUsersResponse(null, [
    {
      message: 'The role assignment lookup could not be completed.',
      path: ['organization', 'artifactCentralRepository', 'assignableUsers'],
      ...(code && { extensions: { code } }),
    },
  ]);

export const mockAssignableUsersInheritedRoleErrorResponse = (code, pageInfo) =>
  mockAssignableUsersResponse(
    mockAssignableUsers.map((node) => ({ ...node, inheritedRole: null })),
    mockAssignableUsers.map((_, index) => ({
      message: 'The role assignment lookup could not be completed.',
      path: [
        'organization',
        'artifactCentralRepository',
        'assignableUsers',
        'nodes',
        index,
        'inheritedRole',
      ],
      extensions: { code },
    })),
    pageInfo,
  );

export const mockBulkGrantRolesResponse = (errors = []) => ({
  data: {
    bulkGrantRoles: {
      __typename: 'ArtifactCentralRoleBulkGrantPayload',
      errors,
    },
  },
});

export const mockRevokeRoleResponse = (errors = []) => ({
  data: {
    revokeRole: {
      __typename: 'ArtifactCentralRoleRevokePayload',
      errors,
    },
  },
});

export const mockGrantRoleResponse = (errors = []) => ({
  data: {
    grantRole: {
      __typename: 'ArtifactCentralRoleGrantPayload',
      errors,
    },
  },
});

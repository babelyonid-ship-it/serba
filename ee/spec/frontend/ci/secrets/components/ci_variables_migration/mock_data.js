export const mockCandidate = ({
  id,
  key,
  environmentScope = '*',
  isProtected = false,
  kind = 'MASKED',
  kinds = [kind],
  defaultBranch = '*',
  jobNames = [],
}) => ({
  __typename: 'CiVariableSecretsMigrationCandidate',
  defaultBranch,
  jobNames,
  reasons: kinds.map((reasonKind) => ({
    __typename: 'CiVariablePotentialSecretReason',
    kind: reasonKind,
  })),
  variable: {
    __typename: 'CiProjectVariable',
    id: `gid://gitlab/Ci::Variable/${id}`,
    key,
    environmentScope,
    protected: isProtected,
  },
});

// Newest first, like the API.
export const mockCandidates = [
  mockCandidate({ id: 12, key: 'SIGNING_CERT', kind: 'HIDDEN' }),
  mockCandidate({ id: 11, key: 'API_KEY', environmentScope: 'staging' }),
  mockCandidate({
    id: 10,
    key: 'DEPLOY_PASSWORD',
    environmentScope: 'production',
    isProtected: true,
    defaultBranch: 'main',
  }),
  mockCandidate({ id: 9, key: 'API_KEY' }),
];

export const mockMigration = ({
  nodes = mockCandidates,
  count = nodes.length,
  scanStatus = 'FINISHED',
  remainingSecrets = null,
  endCursor = null,
  duoAvailable = false,
} = {}) => ({
  __typename: 'CiVariablesSecretsMigration',
  branchOptions: ['main', 'release'],
  duoAvailable,
  remainingSecrets,
  scanStatus,
  potentialSecrets: {
    __typename: 'CiVariableSecretsMigrationCandidateConnection',
    count,
    pageInfo: { __typename: 'PageInfo', hasNextPage: Boolean(endCursor), endCursor },
    nodes,
  },
});

export const mockMigrationResponse = (migration = mockMigration()) => ({
  data: {
    secretsManager: {
      __typename: 'ProjectSecretsManager',
      ciVariablesSecretsMigration: migration,
    },
  },
});

export const mockScanStatusResponse = (scanStatus) => ({
  data: {
    secretsManager: {
      __typename: 'ProjectSecretsManager',
      ciVariablesSecretsMigration: { __typename: 'CiVariablesSecretsMigration', scanStatus },
    },
  },
});

export const mockRunId = 'gid://gitlab/SecretsManagement::CiVariablesMigration::Run/1';

export const mockStartResponse = ({
  errors = [],
  errorReason = null,
  reason = null,
  run = { __typename: 'CiVariablesSecretsMigrationRun', id: mockRunId, state: 'RUNNING' },
  withDuo = false,
} = {}) => ({
  data: {
    [withDuo ? 'ciVariablesSecretsMigrationStartWithDuo' : 'ciVariablesSecretsMigrationStart']: {
      __typename: withDuo
        ? 'CiVariablesSecretsMigrationStartWithDuoPayload'
        : 'CiVariablesSecretsMigrationStartPayload',
      errors,
      errorReason,
      reason,
      run,
    },
  },
});

export const mockRunItem = ({
  id,
  state = 'WAITING',
  variableKey,
  variableType = 'ENV_VAR',
  secretName = variableKey,
  failureReason = state === 'FAILED' ? 'CREATE_FAILED' : null,
  updatedAt = '2026-10-13T10:00:00Z',
}) => ({
  __typename: 'CiVariablesSecretsMigrationItem',
  id: `gid://gitlab/SecretsManagement::CiVariablesMigration::Item/${id}`,
  state,
  variableKey,
  variableType,
  secretName,
  failureReason,
  updatedAt,
});

export const mockRun = ({
  id = mockRunId,
  state = 'RUNNING',
  waitingCount = 0,
  createdCount = 0,
  failedCount = 0,
  items,
} = {}) => ({
  __typename: 'CiVariablesSecretsMigrationRun',
  id,
  state,
  waitingCount,
  createdCount,
  failedCount,
  ...(items && {
    items: { __typename: 'CiVariablesSecretsMigrationItemConnection', nodes: items },
  }),
});

export const mockRunResponse = (run = null) => ({
  data: {
    secretsManager: {
      __typename: 'ProjectSecretsManager',
      ciVariablesSecretsMigrationRun: run,
    },
  },
});

export const mockCountResponse = (count, scanStatus = 'FINISHED') => ({
  data: {
    secretsManager: {
      __typename: 'ProjectSecretsManager',
      ciVariablesSecretsMigration: {
        __typename: 'CiVariablesSecretsMigration',
        scanStatus,
        potentialSecrets: { __typename: 'CiVariableSecretsMigrationCandidateConnection', count },
      },
    },
  },
});

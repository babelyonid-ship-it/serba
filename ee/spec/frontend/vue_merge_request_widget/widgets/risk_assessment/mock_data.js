export const makeArea = (overrides = {}) => ({
  __typename: 'MergeRequestRiskAreaResult',
  name: 'db',
  layer: 'PROJECT',
  status: 'ASSESSED',
  riskLevel: 'HIGH',
  assessedRiskLevel: 'HIGH',
  filesCount: 2,
  reason: 'Adds a nullable column.',
  ...overrides,
});

export const makeRiskAssessment = (overrides = {}) => ({
  __typename: 'MergeRequestRiskAssessment',
  id: 'gid://gitlab/MergeRequests::RiskAssessment/1',
  status: 'COMPLETED',
  riskLevel: 'HIGH',
  changedFilesCount: 3,
  assessedFilesCount: 3,
  headSha: 'a1b2c3d4e5f60718293a4b5c6d7e8f9012345678',
  stale: false,
  completedAt: '2026-11-17T10:00:00Z',
  areaResults: [
    makeArea(),
    makeArea({ name: 'docs', riskLevel: 'LOW', assessedRiskLevel: 'LOW', filesCount: 1 }),
  ],
  criteriaFiles: [
    {
      __typename: 'MergeRequestRiskCriteriaFile',
      layer: 'PROJECT',
      commitSha: '89abcdef0123456789abcdef0123456789abcdef',
      webPath:
        '/group/criteria/-/blob/89abcdef0123456789abcdef0123456789abcdef/.gitlab/duo/mr-risk-assessment-criteria.yaml',
    },
  ],
  ...overrides,
});

export const riskAssessmentResponse = (
  riskAssessment = makeRiskAssessment(),
  { canRefresh = false, remoteFlowsEnabled = canRefresh } = {},
) => ({
  data: {
    project: {
      __typename: 'Project',
      id: 'gid://gitlab/Project/1',
      duoWorkflowStatusCheck: {
        __typename: 'DuoWorkflowEnablement',
        createDuoWorkflowForCiAllowed: canRefresh,
        remoteFlowsEnabled,
      },
      mergeRequest: {
        __typename: 'MergeRequest',
        id: 'gid://gitlab/MergeRequest/1',
        sourceBranch: 'feature',
        webPath: '/gitlab-org/gitlab/-/merge_requests/1',
        riskAssessment,
      },
    },
  },
});

export const configuredFlowsResponse = (
  nodes = [{ __typename: 'AiCatalogItemConsumer', id: 'gid://gitlab/Ai::Catalog::ItemConsumer/7' }],
) => ({
  data: { aiCatalogConfiguredItems: { __typename: 'AiCatalogItemConsumerConnection', nodes } },
});

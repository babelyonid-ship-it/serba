const model = ({
  baseModel,
  name,
  family,
  developer,
  developerCountry,
  providers,
  cost = '$',
  status = 'ALLOWED',
  rule = null,
  setBy = null,
}) => ({
  __typename: 'AiModelBoundaryModel',
  baseModel,
  name,
  family,
  developer,
  developerCountry,
  providers,
  cost,
  status,
  rule,
  setBy,
});

export const mockModels = [
  model({
    baseModel: 'claude_opus_5',
    name: 'Claude Opus 5',
    family: 'Claude',
    developer: 'Anthropic',
    developerCountry: 'US',
    providers: ['Anthropic', 'Bedrock'],
    cost: '$$$$',
    status: 'BLOCKED',
    rule: 'boundary.model',
    setBy: 'acme',
  }),
  model({
    baseModel: 'kimi_k3',
    name: 'Kimi K3',
    family: 'Kimi',
    developer: 'Moonshot AI',
    developerCountry: 'CN',
    providers: ['Fireworks'],
    status: 'BLOCKED',
    rule: 'boundary.provenance',
    setBy: 'acme',
  }),
  model({
    baseModel: 'gpt_6_astra',
    name: 'GPT-6 Astra',
    family: 'GPT',
    developer: 'OpenAI',
    developerCountry: 'US',
    providers: ['OpenAI'],
    cost: '$$$',
  }),
  model({
    baseModel: 'glm_5_3',
    name: 'GLM 5.3',
    family: 'GLM',
    developer: 'Zhipu AI',
    developerCountry: 'CN',
    providers: ['Fireworks'],
    status: 'BLOCKED',
    rule: 'boundary.provenance',
    setBy: 'acme',
  }),
  model({
    baseModel: 'gemini_x',
    name: 'Gemini X',
    family: 'Gemini',
    developer: 'Google',
    developerCountry: null,
    providers: ['Gemini Enterprise Agent Platform'],
    cost: null,
    status: 'BLOCKED',
    rule: 'boundary.provenance',
    setBy: 'acme',
  }),
  model({
    baseModel: 'codestral_2501',
    name: 'Codestral 25.01',
    family: 'Codestral',
    developer: 'Mistral AI',
    developerCountry: 'FR',
    providers: ['Fireworks', 'Gemini Enterprise Agent Platform'],
  }),
];

export const mockBoundary = ({
  models = mockModels,
  excludedDeveloperCountries = ['CN'],
  blockedModels = [{ baseModel: 'claude_opus_5', reason: 'COST' }],
  blockedFamilies = [],
  blockedProviders = [],
  allowed = 2,
} = {}) => ({
  __typename: 'AiModelBoundary',
  excludedDeveloperCountries: excludedDeveloperCountries.map((country) => ({
    __typename: 'AiModelBoundaryExcludedCountry',
    country,
  })),
  blockedFamilies: blockedFamilies.map((family) => ({
    __typename: 'AiModelBoundaryBlockedFamily',
    family,
  })),
  blockedProviders: blockedProviders.map((provider) => ({
    __typename: 'AiModelBoundaryBlockedProvider',
    provider,
  })),
  blockedModels: blockedModels.map(({ baseModel, reason }) => ({
    __typename: 'AiModelBoundaryBlockedModel',
    baseModel,
    reason,
  })),
  models: {
    __typename: 'AiModelBoundaryModelConnection',
    nodes: models,
  },
  summary: {
    __typename: 'AiModelBoundarySummary',
    allowed,
  },
});

export const boundaryResponse = (boundary = mockBoundary()) => ({
  data: { aiModelBoundary: boundary },
});

export const updateResponse = ({ boundary = mockBoundary(), errors = [] } = {}) => ({
  data: {
    aiModelBoundaryUpdate: {
      __typename: 'AiModelBoundaryUpdatePayload',
      boundary: errors.length ? null : boundary,
      errors,
    },
  },
});

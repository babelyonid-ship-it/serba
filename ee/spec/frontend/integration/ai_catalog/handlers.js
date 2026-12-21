import { join } from 'node:path';
import { HttpResponse } from 'msw';
import { cloneDeep } from 'lodash-es';
import {
  loadFixturesMap,
  mapStaticOperationHandlers,
} from 'ee_jest/integration/core/fixture_utils';
import { getActiveVariant } from 'ee_jest/integration/core/fixture_variant_schema';
import aiCatalogAgentVariants from './fixture_variants/ai_catalog_agent';
import aiCatalogFlowVariants from './fixture_variants/ai_catalog_flow';

const FIXTURES_PATH = join('tmp/tests/frontend/fixtures-ee/graphql/ai_catalog/integration/');
const fixtures = loadFixturesMap(FIXTURES_PATH);

export const agentResponse = fixtures.aiCatalogAgent;
export const agentPinnedToLatestResponse = fixtures.aiCatalogAgentPinnedToLatest;
export const flowResponse = fixtures.aiCatalogFlow;
export const flowNotEnabledResponse = fixtures.aiCatalogFlowNotEnabled;
export const availableProjectsResponse = fixtures.aiCatalogAvailableProjects;
export const createFlowResponse = fixtures.createAiCatalogFlow;
export const createConsumerResponse = fixtures.createAiCatalogItemConsumer;
export const updateFlowResponse = fixtures.updateAiCatalogFlow;
export const flowPinnedToLatestResponse = fixtures.aiCatalogFlowPinnedToLatest;
export const updateConsumerResponse = fixtures.updateAiCatalogItemConsumer;

export { aiCatalogAgentVariants, aiCatalogFlowVariants };

let agentCache = cloneDeep(agentResponse);
let flowCache = cloneDeep(flowResponse);

export function resetAiCatalogCache() {
  agentCache = cloneDeep(agentResponse);
  flowCache = cloneDeep(flowResponse);
}

const STATIC_OPERATION_HANDLERS = mapStaticOperationHandlers(fixtures);

// A variant selects the starting shape; otherwise serve the cache the mutation swaps.
STATIC_OPERATION_HANDLERS.aiCatalogAgent = () => getActiveVariant('aiCatalogAgent') ?? agentCache;
STATIC_OPERATION_HANDLERS.aiCatalogFlow = () => getActiveVariant('aiCatalogFlow') ?? flowCache;

const MUTATION_OPERATION_HANDLERS = {
  createAiCatalogFlow: () => cloneDeep(createFlowResponse),
  updateAiCatalogFlow: ({ variables: { input } }) => {
    const response = cloneDeep(updateFlowResponse);
    const { item } = response.data.aiCatalogFlowUpdate;
    const current = flowCache.data.aiCatalogItem;
    const { name, description, definition } = input;
    const unchanged =
      name === current.name &&
      description === current.description &&
      definition === current.latestVersion.definition.trim();

    // The mutation recording uses a separate DB record. Apollo must see the same item ID.
    item.id = current.id;
    item.latestVersion.id = current.latestVersion.id;
    if (unchanged) {
      item.name = current.name;
      item.description = current.description;
      item.updatedAt = current.updatedAt;
      item.latestVersion = cloneDeep(current.latestVersion);
    } else {
      Object.assign(current, {
        name: item.name,
        description: item.description,
        updatedAt: item.updatedAt,
        latestVersion: item.latestVersion,
      });
    }

    return response;
  },
  deleteAiCatalogFlow: () => cloneDeep(fixtures.deleteAiCatalogFlow),
  createAiCatalogItemConsumer: () => cloneDeep(createConsumerResponse),
  createAiCatalogItemConsumerBulk: () => cloneDeep(fixtures.createAiCatalogItemConsumerBulk),
  deleteAiCatalogItemConsumer: () => {
    // Keep the same item and versions when the project configuration is removed.
    flowCache.data.aiCatalogItem.configurationForProject =
      flowNotEnabledResponse.data.aiCatalogItem.configurationForProject;
    return cloneDeep(fixtures.deleteAiCatalogItemConsumer);
  },
  reportAiCatalogItem: () => cloneDeep(fixtures.reportAiCatalogItem),
  updateAiCatalogItemConsumer: () => {
    // Swap query caches to "pinned to latest" so refetch returns updated state
    agentCache = cloneDeep(agentPinnedToLatestResponse);
    flowCache = cloneDeep(flowPinnedToLatestResponse);

    return cloneDeep(updateConsumerResponse);
  },
};

const OPERATION_HANDLERS = {
  ...STATIC_OPERATION_HANDLERS,
  ...MUTATION_OPERATION_HANDLERS,
};

export function handleAiCatalogOperation({ operationName, variables }) {
  const handler = OPERATION_HANDLERS[operationName];

  if (!handler) {
    return null;
  }

  const payload = handler({ operationName, variables });

  return HttpResponse.json(payload);
}

export const aiCatalogRestEndpoints = [];

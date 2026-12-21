import { isPlainObject } from 'lodash-es';
import { CLAUDE_BOUNDARY_ALL, CLAUDE_BOUNDARY_LABELS } from '../constants';

export const CLAUDE_INTEGRATION_STORAGE_KEY = 'ai_claude_integration';

const readStoredIntegrations = () => {
  try {
    const stored = JSON.parse(localStorage.getItem(CLAUDE_INTEGRATION_STORAGE_KEY));

    return isPlainObject(stored) ? stored : {};
  } catch {
    return {};
  }
};

// Nothing stored means all groups and projects, the default of the backend setting:
// https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273659
// A stored value that is not text is passed on as unknown instead of falling back to that default.
const readBoundary = (integration) => {
  if (integration?.boundary === undefined) return CLAUDE_BOUNDARY_ALL;

  return typeof integration.boundary === 'string' ? integration.boundary : null;
};

// Keeps each group's state in the browser so the pages can be built before the backend exists.
// @todo Use the connector's GraphQL field and mutation instead once they exist:
//   https://gitlab.com/gitlab-org/gitlab/-/work_items/635722
export const resolvers = {
  Query: {
    claudeIntegration: (_, { fullPath }) => {
      const integration = readStoredIntegrations()[fullPath];

      return {
        __typename: 'ClaudeIntegration',
        id: fullPath,
        enabled: integration?.enabled === true,
        boundary: readBoundary(integration),
      };
    },
  },
  Mutation: {
    claudeIntegrationEnable: (_, { groupPath, boundary }) => {
      if (!Object.hasOwn(CLAUDE_BOUNDARY_LABELS, boundary)) {
        return {
          __typename: 'ClaudeIntegrationEnablePayload',
          claudeIntegration: null,
          errors: ['boundary_not_included'],
        };
      }

      localStorage.setItem(
        CLAUDE_INTEGRATION_STORAGE_KEY,
        JSON.stringify({ ...readStoredIntegrations(), [groupPath]: { enabled: true, boundary } }),
      );

      return {
        __typename: 'ClaudeIntegrationEnablePayload',
        claudeIntegration: {
          __typename: 'ClaudeIntegration',
          id: groupPath,
          enabled: true,
          boundary,
        },
        errors: [],
      };
    },
  },
};

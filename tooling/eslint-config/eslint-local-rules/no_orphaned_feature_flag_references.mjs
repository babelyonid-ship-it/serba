import { getAllFeatureFlags, convertFeatureFlagToCamelCase } from './utils/feature_flag_utils.mjs';

const FEATURE_FLAG_PATTERNS = ['glFeatures'];

let cachedCamelCaseFlags = null;

function getCamelCaseFlags() {
  if (cachedCamelCaseFlags !== null) {
    return cachedCamelCaseFlags;
  }

  const allFlags = getAllFeatureFlags();
  cachedCamelCaseFlags = new Set();

  allFlags.forEach((snakeCaseFlag) => {
    const camelCaseFlag = convertFeatureFlagToCamelCase(snakeCaseFlag);
    cachedCamelCaseFlags.add(camelCaseFlag);
  });

  return cachedCamelCaseFlags;
}

function extractPropertyName(node) {
  if (node.type === 'Identifier') {
    return node.name;
  }
  if (node.type === 'Literal') {
    return node.value;
  }
  return null;
}

// Matches `glFeatures` and `this.glFeatures`.
function isFeatureFlagObject(node) {
  if (node?.type === 'Identifier') {
    return FEATURE_FLAG_PATTERNS.includes(node.name);
  }

  return (
    node?.type === 'MemberExpression' &&
    !node.computed &&
    node.object.type === 'ThisExpression' &&
    FEATURE_FLAG_PATTERNS.includes(extractPropertyName(node.property))
  );
}

// Matches `const { flag } = this.glFeatures`, `({ flag } = glFeatures)`
// and the nested `const { glFeatures: { flag } } = this`.
function isDestructuredFromFeatureFlags(pattern) {
  const { parent } = pattern;

  switch (parent.type) {
    case 'VariableDeclarator':
      return parent.id === pattern && isFeatureFlagObject(parent.init);
    case 'AssignmentExpression':
      return parent.left === pattern && isFeatureFlagObject(parent.right);
    // A pattern with a default, such as `{ glFeatures: { flag } = {} }`.
    case 'AssignmentPattern':
      return (
        parent.left === pattern &&
        (isFeatureFlagObject(parent.right) || isDestructuredFromFeatureFlags(parent))
      );
    case 'Property':
      return (
        parent.value === pattern &&
        parent.parent.type === 'ObjectPattern' &&
        !parent.computed &&
        FEATURE_FLAG_PATTERNS.includes(extractPropertyName(parent.key))
      );
    default:
      return false;
  }
}

export const noOrphanedFeatureFlagReferences = {
  meta: {
    type: 'problem',
    docs: {
      description:
        'Ensures that feature flag references in frontend code correspond to defined feature flags and are not orphaned after a feature flag is removed',
      recommended: true,
    },
    messages: {
      orphanedFlag:
        'Feature flag "{{ flagName }}" is not defined. It may have been removed from the backend.',
    },
    schema: [],
  },
  create(context) {
    const validFlags = getCamelCaseFlags();

    function checkFeatureFlagReference(node, featureFlagName) {
      if (!validFlags.has(featureFlagName)) {
        context.report({
          node,
          message:
            'Feature flag "{{ flagName }}" is not defined in any feature flag YAML files. This may be a reference to a removed feature flag.',
          data: {
            flagName: featureFlagName,
          },
        });
      }
    }

    return {
      ObjectPattern(node) {
        if (!isDestructuredFromFeatureFlags(node)) {
          return;
        }

        node.properties.forEach((property) => {
          if (property.type !== 'Property' || property.computed) {
            return;
          }

          const propertyName = extractPropertyName(property.key);
          if (propertyName) {
            checkFeatureFlagReference(property.key, propertyName);
          }
        });
      },

      MemberExpression(node) {
        if (
          node.object?.type === 'Identifier' &&
          FEATURE_FLAG_PATTERNS.includes(node.object.name)
        ) {
          const propertyName = extractPropertyName(node.property);
          if (propertyName) {
            checkFeatureFlagReference(node, propertyName);
          }
        }

        if (
          node.object?.type === 'MemberExpression' &&
          node.object.object?.type === 'ThisExpression' &&
          node.object.property?.type === 'Identifier' &&
          FEATURE_FLAG_PATTERNS.includes(node.object.property.name)
        ) {
          const propertyName = extractPropertyName(node.property);
          if (propertyName) {
            checkFeatureFlagReference(node, propertyName);
          }
        }
      },

      OptionalMemberExpression(node) {
        if (
          node.object?.type === 'Identifier' &&
          FEATURE_FLAG_PATTERNS.includes(node.object.name)
        ) {
          const propertyName = extractPropertyName(node.property);
          if (propertyName) {
            checkFeatureFlagReference(node, propertyName);
          }
        }

        if (
          node.object?.type === 'OptionalMemberExpression' &&
          node.object.object?.type === 'ThisExpression' &&
          node.object.property?.type === 'Identifier' &&
          FEATURE_FLAG_PATTERNS.includes(node.object.property.name)
        ) {
          const propertyName = extractPropertyName(node.property);
          if (propertyName) {
            checkFeatureFlagReference(node, propertyName);
          }
        }
      },
    };
  },
};

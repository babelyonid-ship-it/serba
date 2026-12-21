import { convertToCamelCase } from '@gitlab/frontend-utils';

/**
 * Feature flags the app branches on, by YAML definition name.
 * This list becomes the manifest `features` of the mount contract
 * (https://gitlab.com/groups/gitlab-org/-/work_items/25099).
 */
export const FEATURES = Object.freeze([
  'dependency_firewall_access',
  'dependency_firewall_age_rule',
  'dependency_firewall_package_version',
  'security_policy_eligible_projects_dropdown',
]);

/**
 * Builds the `features` record the entry points provide: every declared flag
 * as a boolean, keyed by YAML name. `hostFlags` uses the host's camelCase keys.
 */
export const buildFeatures = (hostFlags = {}) =>
  Object.freeze(
    Object.fromEntries(
      FEATURES.map((name) => [name, Boolean(hostFlags[convertToCamelCase(name)])]),
    ),
  );

export const DEFAULT_FEATURES = buildFeatures();

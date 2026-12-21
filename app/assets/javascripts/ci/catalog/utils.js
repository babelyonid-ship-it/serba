import { formatDate } from '~/lib/utils/datetime_utility';
import { ISO_SHORT_FORMAT } from '~/vue_shared/constants';
import {
  TAB_NAME,
  VERIFICATION_LEVEL_GITLAB_MAINTAINED,
  getVerificationLevelOptions,
} from './constants';

export const TWO_SOURCE_TAB_NAMES = [
  TAB_NAME.organization,
  TAB_NAME.gitlabMaintained,
  TAB_NAME.namespaces,
  TAB_NAME.analytics,
];

export const tabFromQuery = ({ tab } = {}) => (TWO_SOURCE_TAB_NAMES.includes(tab) ? tab : null);

export const verificationLevelFromText = (text) =>
  getVerificationLevelOptions().some((option) => option.text === text) ? text : null;

export const verificationLevelToEnum = (text) => {
  if (!text) return null;

  const level = getVerificationLevelOptions().find((option) => option.text === text);
  return level?.value || null;
};

export const orgVerificationLevel = (text) => {
  const level = getVerificationLevelOptions().find((option) => option.text === text);

  return level && level.value !== VERIFICATION_LEVEL_GITLAB_MAINTAINED ? text : null;
};

export const stringFromQuery = (value) => [value].flat()[0] || null;

export const listFromQuery = (value) =>
  [value]
    .flat()
    .filter(Boolean)
    .flatMap((item) => item.split(','))
    .filter(Boolean);

export const filtersKeyFromQuery = (query) =>
  JSON.stringify([
    stringFromQuery(query.search),
    verificationLevelFromText(stringFromQuery(query.verification_level)),
    listFromQuery(query.topics),
    listFromQuery(query.groups),
  ]);

export const mergeQuery = (query, params) =>
  Object.fromEntries(
    Object.entries({ ...query, ...params }).filter(([, value]) => value != null && value !== ''),
  );

// Bundled resources have no project, so stars, usage, author and topics do not apply.
// Only official components are bundled, so every one is GitLab-maintained.
export const toListResource = (node) => ({
  id: node.id,
  name: node.name,
  description: node.description,
  fullPath: node.fullPath,
  webPath: node.fullPath,
  verificationLevel: VERIFICATION_LEVEL_GITLAB_MAINTAINED,
  icon: null,
  versions: {
    nodes: node.latestReleasedAt
      ? [
          {
            name: node.latestVersionName,
            path: null,
            releasedAt: node.latestReleasedAt,
            author: null,
            components: node.versions?.nodes[0]?.components || { nodes: [] },
          },
        ]
      : [],
  },
});

export const toVersionItem = (version) => ({
  value: version.id,
  text: version.name,
  releasedAt: version.releasedAt ? formatDate(version.releasedAt, ISO_SHORT_FORMAT) : null,
});

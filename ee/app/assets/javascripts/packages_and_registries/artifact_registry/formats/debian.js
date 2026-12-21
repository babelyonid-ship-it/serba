import { DOCS_URL } from '~/constants';
import { s__ } from '~/locale';
import {
  ACTIONS_FIELD,
  PACKAGE_NAME_FIELD,
  REPOSITORY_KIND_HOSTED,
  VERSION_LIST_FAMILY_PACKAGES,
  VERSIONS_FIELD,
} from './shared';

export const REPOSITORY_FORMAT_DEBIAN = 'DEBIAN';

export default {
  label: s__('ArtifactRegistry|Debian'),
  family: VERSION_LIST_FAMILY_PACKAGES,
  hasFiles: false,
  kinds: [REPOSITORY_KIND_HOSTED],
  logo: null,
  pathSegment: 'debian',
  // Debian signs with both keys during a rotation, so the swap also ends it.
  signingKey: { settingsField: 'debianSettings', keyPath: 'key.asc', swapEndsRotation: true },
  helpPath: `${DOCS_URL}/artifact-central/formats/debian/`,
  artifactFields: {
    [REPOSITORY_KIND_HOSTED]: [PACKAGE_NAME_FIELD, VERSIONS_FIELD, { ...ACTIONS_FIELD }],
  },
};

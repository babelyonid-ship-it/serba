import { DOCS_URL } from '~/constants';
import { s__ } from '~/locale';
import {
  ACTIONS_FIELD,
  PACKAGE_NAME_FIELD,
  REPOSITORY_KIND_HOSTED,
  VERSION_LIST_FAMILY_PACKAGES,
  VERSIONS_FIELD,
} from './shared';

export const REPOSITORY_FORMAT_RPM = 'RPM';
export const SETUP_TOOL_DNF5 = 'dnf5';
export const SETUP_TOOL_DNF4 = 'dnf4';

export const RPM_SOURCE_BUILD_TOOLS = [
  { value: SETUP_TOOL_DNF5, text: s__('ArtifactRegistry|dnf5') },
  { value: SETUP_TOOL_DNF4, text: s__('ArtifactRegistry|dnf4') },
];

export default {
  label: s__('ArtifactRegistry|RPM'),
  family: VERSION_LIST_FAMILY_PACKAGES,
  hasFiles: false,
  kinds: [REPOSITORY_KIND_HOSTED],
  logo: null,
  pathSegment: 'rpm',
  signingKey: { settingsField: 'rpmSettings', keyPath: 'repodata/repomd.xml.key' },
  helpPath: `${DOCS_URL}/artifact-central/formats/rpm/`,
  artifactFields: {
    [REPOSITORY_KIND_HOSTED]: [PACKAGE_NAME_FIELD, VERSIONS_FIELD, { ...ACTIONS_FIELD }],
  },
};

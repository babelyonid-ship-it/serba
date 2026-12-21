import createMockApollo from 'helpers/mock_apollo_helper';
import {
  BASE_PATH,
  ORGANIZATION_GID,
  mockRpmSigningKey,
  mockRpmSigningKeysResponse,
} from 'ee_jest/packages_and_registries/artifact_registry/mock_data';
import getRpmSigningKeysQuery from '../../graphql/queries/get_rpm_signing_keys.query.graphql';
import { createRouter } from '../../router';
import SigningKeyRotationDrawer from './signing_key_rotation_drawer.vue';

export default {
  component: SigningKeyRotationDrawer,
  title:
    'ee/packages_and_registries/artifact_registry/repositories/detail/signing_key_rotation_drawer',
};

const CURRENT_KEY = mockRpmSigningKey();

const OTHER_KEYS = [
  mockRpmSigningKey({
    id: '01937b2e-0000-7000-8000-000000000902',
    name: 'release-key-2027',
    fingerprint: '9C2E41B70D3A5F68E1C472B9A6D013F58B27C4E0',
    default: false,
  }),
  mockRpmSigningKey({
    id: '01937b2e-0000-7000-8000-000000000903',
    name: 'legacy-key',
    fingerprint: 'FEDCBA9876543210FEDCBA9876543210FEDCBA98',
    default: false,
  }),
];

const createTemplate = (nodes) => () => ({
  components: { SigningKeyRotationDrawer },
  router: createRouter(BASE_PATH),
  apolloProvider: createMockApollo([
    [getRpmSigningKeysQuery, () => Promise.resolve(mockRpmSigningKeysResponse({ nodes }))],
  ]),
  provide: { organizationGid: ORGANIZATION_GID },
  data() {
    return {
      repository: { name: 'rpm-releases', format: 'RPM' },
      currentKeyId: CURRENT_KEY.id,
    };
  },
  template:
    '<signing-key-rotation-drawer open :repository="repository" :current-key-id="currentKeyId" />',
});

export const Default = createTemplate([CURRENT_KEY, ...OTHER_KEYS]);

export const NoOtherKey = createTemplate([CURRENT_KEY]);

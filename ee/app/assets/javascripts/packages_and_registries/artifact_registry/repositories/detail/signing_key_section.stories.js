import SigningKeySection from './signing_key_section.vue';

export default {
  component: SigningKeySection,
  title: 'ee/packages_and_registries/artifact_registry/repositories/detail/signing_key_section',
};

const KEY_URL =
  'https://artifact-registry.example.com/acme/rpm/my-repository/repodata/repomd.xml.key';
const FINGERPRINT = '978E4558B3AB8B882ABC96A6F0EBA7F48E1FD8F0';
const SECONDARY_FINGERPRINT = '60019DEE178AF12A5D68DD933B3BAD9997821172';
const PUBLIC_KEY =
  '-----BEGIN PGP PUBLIC KEY BLOCK-----\n\nmQINBGrelease\n-----END PGP PUBLIC KEY BLOCK-----\n';
const SECONDARY_PUBLIC_KEY =
  '-----BEGIN PGP PUBLIC KEY BLOCK-----\n\nmQINBGlegacy\n-----END PGP PUBLIC KEY BLOCK-----\n';

const oneKey = {
  signingKeyId: 'key-1',
  signingKeyFingerprint: FINGERPRINT,
  signingKey: { id: 'key-1', publicKey: PUBLIC_KEY },
  secondarySigningKeyId: null,
  secondarySigningKeyFingerprint: null,
  secondarySigningKey: null,
};

const rotation = {
  ...oneKey,
  secondarySigningKeyId: 'key-2',
  secondarySigningKeyFingerprint: SECONDARY_FINGERPRINT,
  secondarySigningKey: { id: 'key-2', publicKey: SECONDARY_PUBLIC_KEY },
};

const Template =
  (settings, keyUrl = KEY_URL) =>
  () => ({
    components: { SigningKeySection },
    data() {
      return { settings, keyUrl };
    },
    template: '<signing-key-section :settings="settings" :key-url="keyUrl" />',
  });

export const OneKey = Template(oneKey);

export const Rotation = Template(rotation);

export const WithoutKeyUrl = Template(rotation, null);

export const WithoutPublicKeys = Template({
  ...rotation,
  signingKey: null,
  secondarySigningKey: null,
});

export const SecondaryWithoutFingerprint = Template({
  ...rotation,
  secondarySigningKeyFingerprint: null,
});

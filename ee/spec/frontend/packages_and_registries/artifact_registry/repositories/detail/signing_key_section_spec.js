import { mountExtended } from 'helpers/vue_test_utils_helper';
import SigningKeySection from 'ee/packages_and_registries/artifact_registry/repositories/detail/signing_key_section.vue';
import ClipboardButton from '~/vue_shared/components/clipboard_button.vue';

const KEY_URL =
  'https://artifact-registry.example.com/acme/rpm/rpm-internal/repodata/repomd.xml.key';
const PRIMARY_FINGERPRINT = '978E4558B3AB8B882ABC96A6F0EBA7F48E1FD8F0';
const SECONDARY_FINGERPRINT = '60019DEE178AF12A5D68DD933B3BAD9997821172';
const PRIMARY_PUBLIC_KEY =
  '-----BEGIN PGP PUBLIC KEY BLOCK-----\n\nmQINBGprimary\n-----END PGP PUBLIC KEY BLOCK-----\n';
const SECONDARY_PUBLIC_KEY =
  '-----BEGIN PGP PUBLIC KEY BLOCK-----\n\nmQINBGsecondary\n-----END PGP PUBLIC KEY BLOCK-----\n';

const settings = (overrides = {}) => ({
  signingKeyId: 'key-1',
  signingKeyFingerprint: PRIMARY_FINGERPRINT,
  secondarySigningKeyId: null,
  secondarySigningKeyFingerprint: null,
  ...overrides,
});

describe('ArtifactRegistrySigningKeySection', () => {
  let wrapper;

  const createComponent = (props = {}) => {
    wrapper = mountExtended(SigningKeySection, {
      propsData: { settings: settings(), keyUrl: KEY_URL, ...props },
    });
  };

  const findRow = (name) => wrapper.findByTestId(`repository-signing-key-${name}`);
  const rowText = (name) => findRow(name).text().replace(/\s+/g, ' ');
  const findValue = (name) => findRow(name).find('[data-testid="repository-signing-key-value"]');
  const findCopy = (name) => findRow(name).findComponent(ClipboardButton);
  const findPublicKeys = () => wrapper.findByTestId('repository-signing-key-public-keys');
  const findCopyPublicKeys = () =>
    wrapper.findComponentByTestId('repository-signing-key-copy-public-keys');
  const findRotationNote = () => wrapper.findByTestId('repository-signing-key-rotation-note');
  const findRotationBadge = () =>
    wrapper.findComponentByTestId('repository-signing-key-rotation-badge');

  describe('with one key', () => {
    beforeEach(() => {
      createComponent();
    });

    it('shows the fingerprint in monospace, with a copy button', () => {
      expect(rowText('current')).toBe(`Signing key fingerprint: ${PRIMARY_FINGERPRINT}`);
      expect(findValue('current').text()).toBe(PRIMARY_FINGERPRINT);
      expect(findValue('current').classes()).toContain('gl-font-monospace');
      expect(findCopy('current').props()).toMatchObject({
        text: PRIMARY_FINGERPRINT,
        title: 'Copy signing key fingerprint',
      });
    });

    it('shows the key URL in the label font, with a copy button', () => {
      expect(rowText('url')).toBe(`Key URL: ${KEY_URL}`);
      expect(findValue('url').classes()).not.toContain('gl-font-monospace');
      expect(findCopy('url').props()).toMatchObject({ text: KEY_URL, title: 'Copy key URL' });
    });

    it('shows no secondary key, no rotation badge and no rotation note', () => {
      expect(findRow('secondary').exists()).toBe(false);
      expect(findRotationBadge().exists()).toBe(false);
      expect(findRotationNote().exists()).toBe(false);
    });
  });

  describe('during a key rotation', () => {
    beforeEach(() => {
      createComponent({
        settings: settings({
          secondarySigningKeyId: 'key-2',
          secondarySigningKeyFingerprint: SECONDARY_FINGERPRINT,
        }),
      });
    });

    it('shows the secondary fingerprint with its own copy button', () => {
      expect(rowText('secondary')).toBe(
        `Secondary signing key fingerprint: ${SECONDARY_FINGERPRINT}`,
      );
      expect(findValue('secondary').text()).toBe(SECONDARY_FINGERPRINT);
      expect(findValue('secondary').classes()).toContain('gl-font-monospace');
      expect(findCopy('secondary').props()).toMatchObject({
        text: SECONDARY_FINGERPRINT,
        title: 'Copy secondary signing key fingerprint',
      });
    });

    it('marks the rotation in progress with an info badge', () => {
      expect(findRotationBadge().text()).toBe('Rotation in progress');
      expect(findRotationBadge().props('variant')).toBe('info');
    });

    it('says the URL serves both keys', () => {
      expect(findRotationNote().text()).toBe(
        'During a rotation, the key URL serves both keys. Import it again to trust both.',
      );
    });
  });

  describe('with a secondary key ID but no secondary fingerprint', () => {
    beforeEach(() => {
      createComponent({ settings: settings({ secondarySigningKeyId: 'key-2' }) });
    });

    it('shows neither a secondary row, the rotation badge nor the rotation note', () => {
      expect(findRow('secondary').exists()).toBe(false);
      expect(findRotationBadge().exists()).toBe(false);
      expect(findRotationNote().exists()).toBe(false);
    });
  });

  describe('copying the public keys', () => {
    const primaryKey = { id: 'key-1', publicKey: PRIMARY_PUBLIC_KEY };
    const secondaryKey = { id: 'key-2', publicKey: SECONDARY_PUBLIC_KEY };
    const rotation = {
      secondarySigningKeyId: 'key-2',
      secondarySigningKeyFingerprint: SECONDARY_FINGERPRINT,
    };

    it.each`
      case                                                  | overrides
      ${'Debian settings, which carry no key'}              | ${{}}
      ${'a primary key Artifact Registry did not return'}   | ${{ signingKey: null }}
      ${'a primary key cached under another ID'}            | ${{ signingKey: { ...primaryKey, id: 'key-0' } }}
      ${'a secondary key without a primary key'}            | ${{ ...rotation, signingKey: null, secondarySigningKey: secondaryKey }}
      ${'a rotation whose secondary key could not be read'} | ${{ ...rotation, signingKey: primaryKey, secondarySigningKey: null }}
      ${'a secondary key cached under another ID'}          | ${{ ...rotation, signingKey: primaryKey, secondarySigningKey: { ...secondaryKey, id: 'key-9' } }}
    `('offers no copy for $case', ({ overrides }) => {
      createComponent({ settings: settings(overrides) });

      expect(findPublicKeys().exists()).toBe(false);
      expect(findCopyPublicKeys().exists()).toBe(false);
    });

    it('copies the primary key alone outside a rotation', () => {
      createComponent({ settings: settings({ signingKey: primaryKey }) });

      expect(findPublicKeys().text()).toBe('Public key');
      expect(findCopyPublicKeys().props()).toMatchObject({
        text: PRIMARY_PUBLIC_KEY,
        title: 'Copy public key',
        category: 'tertiary',
        size: 'small',
      });
    });

    it('copies the primary block, then the secondary block, during a rotation', () => {
      createComponent({
        settings: settings({
          ...rotation,
          signingKey: primaryKey,
          secondarySigningKey: secondaryKey,
        }),
      });

      expect(findPublicKeys().text()).toBe('Public keys');
      expect(findCopyPublicKeys().props()).toMatchObject({
        text: `${PRIMARY_PUBLIC_KEY}${SECONDARY_PUBLIC_KEY}`,
        title: 'Copy public keys',
      });
    });

    it('copies both keys for a secondary key ID without a fingerprint, as the key URL serves them', () => {
      createComponent({
        settings: settings({
          secondarySigningKeyId: 'key-2',
          signingKey: primaryKey,
          secondarySigningKey: secondaryKey,
        }),
      });

      expect(findCopyPublicKeys().props('text')).toBe(
        `${PRIMARY_PUBLIC_KEY}${SECONDARY_PUBLIC_KEY}`,
      );
    });

    it('ends each block with a newline Artifact Registry left out', () => {
      createComponent({
        settings: settings({
          ...rotation,
          signingKey: { ...primaryKey, publicKey: PRIMARY_PUBLIC_KEY.trimEnd() },
          secondarySigningKey: { ...secondaryKey, publicKey: SECONDARY_PUBLIC_KEY.trimEnd() },
        }),
      });

      expect(findCopyPublicKeys().props('text')).toBe(
        `${PRIMARY_PUBLIC_KEY}${SECONDARY_PUBLIC_KEY}`,
      );
    });

    it('keeps the key URL copy beside it', () => {
      createComponent({ settings: settings({ signingKey: primaryKey }) });

      expect(findCopy('url').props('text')).toBe(KEY_URL);
    });
  });

  describe('without a key URL', () => {
    beforeEach(() => {
      createComponent({
        keyUrl: null,
        settings: settings({
          secondarySigningKeyId: 'key-2',
          secondarySigningKeyFingerprint: SECONDARY_FINGERPRINT,
        }),
      });
    });

    it('shows the fingerprints and the rotation badge, but no key URL or rotation note', () => {
      expect(findRow('current').exists()).toBe(true);
      expect(findRow('url').exists()).toBe(false);
      expect(findRotationBadge().exists()).toBe(true);
      expect(findRotationNote().exists()).toBe(false);
    });
  });
});

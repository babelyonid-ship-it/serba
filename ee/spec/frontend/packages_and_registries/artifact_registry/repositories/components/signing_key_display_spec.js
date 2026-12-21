import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import ClipboardButton from '~/vue_shared/components/clipboard_button.vue';
import SigningKeyDisplay from 'ee/packages_and_registries/artifact_registry/repositories/components/signing_key_display.vue';

const FINGERPRINT = '0123456789ABCDEF0123456789ABCDEF01234567';

describe('ArtifactRegistrySigningKeyDisplay', () => {
  let wrapper;

  const createComponent = (props = {}) => {
    wrapper = shallowMountExtended(SigningKeyDisplay, {
      propsData: { fingerprint: FINGERPRINT, ...props },
    });
  };

  const findName = () => wrapper.findByTestId('signing-key-name');
  const findDefaultBadge = () => wrapper.findByTestId('signing-key-default-badge');
  const findFingerprint = () => wrapper.findByTestId('signing-key-fingerprint');
  const findCopyButton = () => wrapper.findComponent(ClipboardButton);

  describe('with a name', () => {
    beforeEach(() => {
      createComponent({ name: 'release-key' });
    });

    it('shows the name and the full fingerprint', () => {
      expect(findName().text()).toBe('release-key');
      expect(findFingerprint().text()).toBe(FINGERPRINT);
    });

    it('copies the fingerprint, naming the key', () => {
      expect(findCopyButton().props()).toMatchObject({
        text: FINGERPRINT,
        title: 'Copy fingerprint of release-key',
      });
    });

    it('shows no default badge', () => {
      expect(findDefaultBadge().exists()).toBe(false);
    });
  });

  describe('when the key is the default', () => {
    beforeEach(() => {
      createComponent({ name: 'release-key', isDefault: true });
    });

    it('badges it as the default', () => {
      expect(findDefaultBadge().text()).toBe('Default');
    });
  });

  describe('without a fingerprint', () => {
    beforeEach(() => {
      createComponent({ name: 'release-key', fingerprint: null });
    });

    it('shows the name with no fingerprint or copy button', () => {
      expect(findName().text()).toBe('release-key');
      expect(findFingerprint().exists()).toBe(false);
      expect(findCopyButton().exists()).toBe(false);
    });
  });

  describe('without a name', () => {
    beforeEach(() => {
      createComponent();
    });

    it('shows only the fingerprint, with a generic copy title', () => {
      expect(findName().exists()).toBe(false);
      expect(findFingerprint().text()).toBe(FINGERPRINT);
      expect(findCopyButton().props('title')).toBe('Copy fingerprint');
    });
  });
});

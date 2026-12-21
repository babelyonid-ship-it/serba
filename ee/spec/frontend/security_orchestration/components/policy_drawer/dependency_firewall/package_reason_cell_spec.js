import { GlIcon } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import PackageReasonCell from 'ee/security_orchestration/components/policy_drawer/dependency_firewall/package_reason_cell.vue';

describe('PackageReasonCell', () => {
  let wrapper;

  const createComponent = ({ propsData = {} } = {}) => {
    wrapper = mountExtended(PackageReasonCell, {
      propsData: { name: 'lodash', version: '4.17.20', ...propsData },
    });
  };

  const findReason = () => wrapper.findByTestId('package-reason');
  const findReferenceLink = () => wrapper.findByTestId('package-reference-link');

  describe('with a reason and a reference link', () => {
    beforeEach(() => {
      createComponent({
        propsData: { reason: 'Known CVE', referenceLink: 'https://example.com/advisory' },
      });
    });

    it('renders the reason', () => {
      expect(findReason().text()).toBe('Known CVE');
      expect(findReason().classes()).not.toContain('gl-text-subtle');
    });

    it('opens the reference link through the external redirect page in a new tab', () => {
      expect(findReferenceLink().attributes()).toMatchObject({
        href: '/-/external_redirect?url=https%3A%2F%2Fexample.com%2Fadvisory',
        target: '_blank',
        rel: 'noopener noreferrer',
        'aria-label': 'Reference link for lodash 4.17.20',
      });
    });

    it('renders an external link icon inside the reference link', () => {
      expect(findReferenceLink().findComponent(GlIcon).props()).toMatchObject({
        name: 'external-link',
        size: 14,
      });
    });
  });

  describe('with a version range in the reference link label', () => {
    beforeEach(() => {
      createComponent({
        propsData: {
          name: 'left-pad',
          version: '>=1.0.0 <2.0.0',
          referenceLink: 'https://example.com/advisory',
        },
      });
    });

    it('keeps the version range unescaped', () => {
      expect(findReferenceLink().attributes('aria-label')).toBe(
        'Reference link for left-pad >=1.0.0 <2.0.0',
      );
    });
  });

  describe('without a reason or a reference link', () => {
    beforeEach(() => {
      createComponent({ propsData: { reason: null, referenceLink: null } });
    });

    it('renders None in subtle text', () => {
      expect(findReason().text()).toBe('None');
      expect(findReason().classes()).toContain('gl-text-subtle');
    });

    it('does not render a reference link', () => {
      expect(findReferenceLink().exists()).toBe(false);
    });
  });
});

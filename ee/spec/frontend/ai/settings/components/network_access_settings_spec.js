import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import NetworkAccessSettings from 'ee/ai/settings/components/network_access_settings.vue';
import DomainListCard from 'ee/ai/settings/components/domain_list_card.vue';
import { DATA_PRIVACY_HEADINGS_DEFAULT } from 'ee/ai/settings/constants';

describe('NetworkAccessSettings', () => {
  let wrapper;

  const createComponent = ({ props = {}, headings } = {}) => {
    wrapper = shallowMountExtended(NetworkAccessSettings, {
      propsData: {
        includeRecommendedAllowedDomains: true,
        allowAllUnixSockets: false,
        allowProjectExtension: true,
        ...props,
      },
      provide: headings
        ? { dataPrivacyHeadings: { ...DATA_PRIVACY_HEADINGS_DEFAULT, ...headings } }
        : {},
    });
  };

  const findAllowlistCard = () => wrapper.findComponentByTestId('allowlist-card');
  const findDenylistCard = () => wrapper.findComponentByTestId('denylist-card');
  const findDomainListCards = () => wrapper.findAllComponents(DomainListCard);

  beforeEach(() => {
    createComponent();
  });

  describe('section headings', () => {
    it('renders "Network access" heading', () => {
      expect(wrapper.text()).toContain('Network access');
    });

    it('renders "Allowed domains" subheading', () => {
      expect(wrapper.text()).toContain('Allowed domains');
    });

    it('renders "Blocked domains" subheading', () => {
      expect(wrapper.text()).toContain('Blocked domains');
    });

    it('renders denylist description text', () => {
      expect(wrapper.text()).toContain(
        'Domains in the denylist are always blocked, even if they appear in the allowlist.',
      );
    });

    it('renders h3 heading with gl-heading-4 class', () => {
      const heading = wrapper.find('h3');
      expect(heading.exists()).toBe(true);
      expect(heading.classes()).toContain('gl-heading-4');
    });

    it('renders h4 subheadings with gl-heading-5 class', () => {
      const subheadings = wrapper.findAll('h4');
      expect(subheadings).toHaveLength(2);
      expect(subheadings.at(0).classes()).toContain('gl-heading-5');
      expect(subheadings.at(1).classes()).toContain('gl-heading-5');
    });

    it('renders the heading at the provided level and keeps subheadings one level below', () => {
      createComponent({
        headings: { networkAccessHeadingTag: 'h2', networkAccessHeadingClass: 'gl-heading-1' },
      });

      expect(wrapper.find('h2').classes()).toContain('gl-heading-1');
      expect(wrapper.findAll('h3')).toHaveLength(2);
      expect(findDomainListCards().wrappers.map((c) => c.props('titleTag'))).toEqual(['h4', 'h4']);
    });

    it('renders the domain list titles as headings by default', () => {
      expect(wrapper.findAll('h4').wrappers.map((h) => h.text())).toEqual([
        'Allowed domains',
        'Blocked domains',
      ]);
    });

    it('renders the domain list titles as labels with labelDomainLists', () => {
      createComponent({ headings: { labelDomainLists: true } });

      expect(wrapper.findAll('h4')).toHaveLength(0);
      expect(wrapper.findAll('p.gl-font-bold').wrappers.map((p) => p.text())).toEqual([
        'Allowed domains',
        'Blocked domains',
      ]);
    });

    it('renders the list card titles one level below the h4 domain list headings by default', () => {
      expect(findDomainListCards().wrappers.map((c) => c.props('titleTag'))).toEqual(['h5', 'h5']);
    });

    it.each([
      ['h2', 'h3'],
      ['h3', 'h4'],
    ])(
      'renders the list card titles one level below a %s heading with labelDomainLists',
      (headingTag, titleTag) => {
        createComponent({
          headings: { networkAccessHeadingTag: headingTag, labelDomainLists: true },
        });

        expect(findDomainListCards().wrappers.map((c) => c.props('titleTag'))).toEqual([
          titleTag,
          titleTag,
        ]);
      },
    );
  });

  describe('DomainListCard instances', () => {
    it('renders two DomainListCard components', () => {
      expect(findDomainListCards()).toHaveLength(2);
    });

    it('passes domainType="ALLOWED" to the allowlist card', () => {
      expect(findAllowlistCard().props('domainType')).toBe('ALLOWED');
    });

    it('passes domainType="DENIED" to the denylist card', () => {
      expect(findDenylistCard().props('domainType')).toBe('DENIED');
    });

    it('passes correct title to allowlist card', () => {
      expect(findAllowlistCard().props('title')).toBe('Allowlist');
    });

    it('passes correct title to denylist card', () => {
      expect(findDenylistCard().props('title')).toBe('Denylist');
    });

    it('passes correct emptyStateText to allowlist card', () => {
      expect(findAllowlistCard().props('emptyStateText')).toBe('No allowlist entries.');
    });

    it('passes correct emptyStateText to denylist card', () => {
      expect(findDenylistCard().props('emptyStateText')).toBe('No denylist entries.');
    });

    it('passes correct errorText to allowlist card', () => {
      expect(findAllowlistCard().props('errorText')).toBe('Failed to load allowlist domains.');
    });

    it('passes correct errorText to denylist card', () => {
      expect(findDenylistCard().props('errorText')).toBe('Failed to load denylist domains.');
    });
  });

  describe('groupFullPath prop', () => {
    it('does not pass groupFullPath by default', () => {
      expect(findAllowlistCard().props('groupFullPath')).toBeNull();
      expect(findDenylistCard().props('groupFullPath')).toBeNull();
    });

    describe('when groupFullPath is provided', () => {
      beforeEach(() => {
        createComponent({ props: { groupFullPath: 'my-group' } });
      });

      it('passes groupFullPath to both cards', () => {
        expect(findAllowlistCard().props('groupFullPath')).toBe('my-group');
        expect(findDenylistCard().props('groupFullPath')).toBe('my-group');
      });
    });
  });
});

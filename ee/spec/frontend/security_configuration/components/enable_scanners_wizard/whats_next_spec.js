import { GlCard, GlLink } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import WhatsNext from 'ee/security_configuration/components/enable_scanners_wizard/whats_next.vue';
import { ROUTE_ENABLE_TRIAGE_AND_REMEDIATION } from 'ee/security_configuration/components/enable_scanners_wizard/constants';

describe('EnableScannersWhatsNext', () => {
  let wrapper;

  const createComponent = ({
    canReadSecrets = true,
    canReadSecurityPolicies = true,
    triageAndRemediationProfilesUi = true,
    props = {},
  } = {}) => {
    wrapper = shallowMountExtended(WhatsNext, {
      propsData: props,
      provide: {
        groupFullPath: 'my-group/sub-group',
        canReadSecrets,
        canReadSecurityPolicies,
        glFeatures: { triageAndRemediationProfilesUi },
      },
      stubs: { GlCard },
    });
  };

  const findCard = (testId) => wrapper.findByTestId(testId);
  const findCardLink = (testId) => findCard(testId).findComponent(GlLink);
  const findCardIllustrationSrc = (testId) => findCard(testId).find('img').element.src;
  const findCardTestIds = () =>
    wrapper.findAllComponents(GlCard).wrappers.map((card) => card.attributes('data-testid'));
  const findSection = () => wrapper.find('section');
  const findGrid = () => wrapper.find('.gl-grid');

  describe('triage wizard cards', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders the heading and intro', () => {
      expect(wrapper.find('h2').text()).toBe("What's next?");
      expect(wrapper.find('p').text()).toBe('A few things worth doing while the rollout finishes.');
    });

    it('renders the coverage, report and secrets cards', () => {
      expect(findCardTestIds()).toEqual([
        'scanner-coverage-card',
        'vulnerability-report-card',
        'secrets-manager-card',
      ]);
    });

    describe('scanner coverage card', () => {
      it('renders its title and text', () => {
        expect(findCard('scanner-coverage-card').find('h3').text()).toBe('Check scanner coverage');
        expect(findCard('scanner-coverage-card').text()).toContain(
          "Each capability acts on its scanner's findings, so it has nothing to work on where that scanner isn't running.",
        );
      });

      it("links to the group's Scanners tab", () => {
        expect(findCardLink('scanner-coverage-card').text()).toBe('Review scanner coverage');
        expect(findCardLink('scanner-coverage-card').attributes('href')).toBe(
          '/groups/my-group/sub-group/-/security/configuration?tab=scanners',
        );
      });
    });

    describe('vulnerability report card', () => {
      it('renders its title and text', () => {
        expect(findCard('vulnerability-report-card').find('h3').text()).toBe(
          "Check what's left by hand",
        );
        expect(findCard('vulnerability-report-card').text()).toContain(
          'Anything below a severity floor, or waiting on an on-demand capability, can be run from the vulnerability report.',
        );
      });

      it("links to the group's vulnerability report", () => {
        expect(findCardLink('vulnerability-report-card').text()).toBe('Open vulnerability report');
        expect(findCardLink('vulnerability-report-card').attributes('href')).toBe(
          '/groups/my-group/sub-group/-/security/vulnerabilities',
        );
      });
    });

    describe('secrets manager card', () => {
      it('renders its title and text', () => {
        expect(findCard('secrets-manager-card').find('h3').text()).toBe(
          'Secure your sensitive information',
        );
        expect(findCard('secrets-manager-card').text()).toContain(
          'Use Secrets Manager to store your sensitive credentials, and then safely use them in your processes.',
        );
      });

      it("links to the group's secrets manager", () => {
        expect(findCardLink('secrets-manager-card').text()).toBe('Go to Secrets Manager');
        expect(findCardLink('secrets-manager-card').attributes('href')).toBe(
          '/groups/my-group/sub-group/-/secrets',
        );
      });

      it('hides the card without access to secrets', () => {
        createComponent({ canReadSecrets: false });

        expect(findCardTestIds()).toEqual(['scanner-coverage-card', 'vulnerability-report-card']);
      });
    });
  });

  describe('scanner wizard cards', () => {
    beforeEach(() => {
      createComponent({ props: { scannerWizard: true } });
    });

    it('renders the heading and intro', () => {
      expect(wrapper.find('h2').text()).toBe("What's next?");
      expect(wrapper.find('p').text()).toBe(
        'Increase your coverage further while scanning gets underway.',
      );
    });

    it('renders the triage, policies and secrets cards', () => {
      expect(findCardTestIds()).toEqual([
        'triage-wizard-card',
        'policies-card',
        'secrets-manager-card',
      ]);
    });

    describe('triage wizard card', () => {
      it('renders its title, text and illustration', () => {
        expect(findCard('triage-wizard-card').find('h3').text()).toBe(
          'Automate triage and remediation',
        );
        expect(findCard('triage-wizard-card').text()).toContain(
          'Let GitLab Duo dismiss false positives and open merge requests that fix the vulnerabilities these scanners find.',
        );
        expect(findCardIllustrationSrc('triage-wizard-card')).toContain('tanuki-ai-sm');
      });

      it('links to the triage wizard', () => {
        expect(findCardLink('triage-wizard-card').text()).toBe('Set up triage and remediation');
        expect(findCardLink('triage-wizard-card').props('to')).toEqual({
          name: ROUTE_ENABLE_TRIAGE_AND_REMEDIATION,
        });
      });

      it('hides the card with the triage flag off', () => {
        createComponent({ props: { scannerWizard: true }, triageAndRemediationProfilesUi: false });

        expect(findCardTestIds()).toEqual(['policies-card', 'secrets-manager-card']);
      });
    });

    describe('policies card', () => {
      it('renders its title, text and illustration', () => {
        expect(findCard('policies-card').find('h3').text()).toBe('Set policies');
        expect(findCard('policies-card').text()).toContain(
          'Require scans in every pipeline and block merge requests that introduce critical vulnerabilities.',
        );
        expect(findCardIllustrationSrc('policies-card')).toContain('scan-alert-sm');
      });

      it("links to the group's security policies", () => {
        expect(findCardLink('policies-card').text()).toBe('Configure policies');
        expect(findCardLink('policies-card').attributes('href')).toBe(
          '/groups/my-group/sub-group/-/security/policies',
        );
      });

      it('hides the card without access to policies', () => {
        createComponent({ props: { scannerWizard: true }, canReadSecurityPolicies: false });

        expect(findCardTestIds()).toEqual(['triage-wizard-card', 'secrets-manager-card']);
      });
    });

    describe('secrets manager card', () => {
      it('renders its title, text and illustration', () => {
        expect(findCard('secrets-manager-card').find('h3').text()).toBe(
          'Store secrets in Secrets Manager',
        );
        expect(findCard('secrets-manager-card').text()).toContain(
          'Move CI/CD secrets out of variables and code, so there are fewer secrets to detect in the first place.',
        );
        expect(findCardIllustrationSrc('secrets-manager-card')).toContain('variables-sm');
      });

      it("links to the group's secrets manager", () => {
        expect(findCardLink('secrets-manager-card').text()).toBe('Go to Secrets Manager');
        expect(findCardLink('secrets-manager-card').attributes('href')).toBe(
          '/groups/my-group/sub-group/-/secrets',
        );
      });

      it('hides the card without access to secrets', () => {
        createComponent({ props: { scannerWizard: true }, canReadSecrets: false });

        expect(findCardTestIds()).toEqual(['triage-wizard-card', 'policies-card']);
      });
    });

    it('hides the section with no cards to show', () => {
      createComponent({
        props: { scannerWizard: true },
        canReadSecrets: false,
        canReadSecurityPolicies: false,
        triageAndRemediationProfilesUi: false,
      });

      expect(findSection().exists()).toBe(false);
    });
  });

  describe('layout', () => {
    it.each`
      scenario                 | scannerWizard | canReadSecrets | canReadSecurityPolicies | cards | sectionClass            | gridClass
      ${'three triage cards'}  | ${false}      | ${true}        | ${true}                 | ${3}  | ${null}                 | ${'@md/panel:gl-grid-cols-3'}
      ${'two triage cards'}    | ${false}      | ${false}       | ${true}                 | ${2}  | ${'@md/panel:gl-w-2/3'} | ${'@md/panel:gl-grid-cols-2'}
      ${'three scanner cards'} | ${true}       | ${true}        | ${true}                 | ${3}  | ${null}                 | ${'@md/panel:gl-grid-cols-3'}
      ${'two scanner cards'}   | ${true}       | ${true}        | ${false}                | ${2}  | ${'@md/panel:gl-w-2/3'} | ${'@md/panel:gl-grid-cols-2'}
      ${'one scanner card'}    | ${true}       | ${false}       | ${false}                | ${1}  | ${'@md/panel:gl-w-1/3'} | ${null}
    `(
      'sets the grid for $scenario',
      ({
        scannerWizard,
        canReadSecrets,
        canReadSecurityPolicies,
        cards,
        sectionClass,
        gridClass,
      }) => {
        createComponent({ canReadSecrets, canReadSecurityPolicies, props: { scannerWizard } });
        const sectionClasses = findSection().classes();
        const gridClasses = findGrid().classes();

        expect(wrapper.findAllComponents(GlCard)).toHaveLength(cards);
        expect(sectionClasses.filter((name) => name.includes('gl-w-'))).toEqual(
          sectionClass ? [sectionClass] : [],
        );
        expect(sectionClasses.includes('@md/panel:gl-mx-auto')).toBe(cards < 3);
        expect(gridClasses.filter((name) => name.includes('gl-grid-cols-'))).toEqual(
          gridClass ? [gridClass] : [],
        );
      },
    );
  });
});

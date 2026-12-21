import { GlButton, GlSprintf } from '@gitlab/ui';
import { nextTick } from 'vue';
import PageHeading from '~/vue_shared/components/page_heading.vue';
import CspBanner from 'ee/security_orchestration/components/policies/banners/csp_banner.vue';
import DeprecatedCustomScanBanner from 'ee/security_orchestration/components/policies/banners/deprecated_custom_scan_banner.vue';
import ExceedingActionsBanner from 'ee/security_orchestration/components/policies/banners/exceeding_actions_banner.vue';
import ExceedingScheduledRulesBanner from 'ee/security_orchestration/components/policies/banners/exceeding_scheduled_rules_banner.vue';
import InvalidPoliciesBanner from 'ee/security_orchestration/components/policies/banners/invalid_policies_banner.vue';
import InvalidPolicyYamlBanner from 'ee/security_orchestration/components/policies/banners/invalid_policy_yaml_banner.vue';
import MalwareRolloutBanner from 'ee/security_orchestration/components/policies/banners/malware_rollout_banner.vue';
import MissingPolicyYamlBanner from 'ee/security_orchestration/components/policies/banners/missing_policy_yaml_banner.vue';
import ListHeader from 'ee/security_orchestration/components/policies/list_header.vue';
import ProjectModal from 'ee/security_orchestration/components/policies/project_modal.vue';
import { NAMESPACE_TYPES } from 'ee/security_orchestration/constants';
import { NEW_POLICY_BUTTON_TEXT } from 'ee/security_orchestration/components/constants';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';

describe('List Header Component', () => {
  let wrapper;

  const documentationPath = '/path/to/docs';
  const newPolicyPath = '/path/to/new/policy/page';
  const projectLinkSuccessText = 'Project was linked successfully.';

  const findCspBadge = () => wrapper.findByTestId('csp-badge');
  const findErrorAlert = () => wrapper.findByTestId('error-alert');
  const findScanNewPolicyModal = () => wrapper.findComponent(ProjectModal);
  const findHeader = () => wrapper.findByRole('heading');
  const findMoreInformationLink = () => wrapper.findByTestId('more-information-link');
  const findEditPolicyProjectButton = () =>
    wrapper.findComponentByTestId('edit-project-policy-button');
  const findViewPolicyProjectButton = () => wrapper.findByTestId('view-project-policy-button');
  const findNewPolicyButton = () => wrapper.findByTestId('new-policy-button');
  const findPageDescription = () => wrapper.findByTestId('page-heading-description');
  const findCspBanner = () => wrapper.findComponent(CspBanner);
  const findInvalidPoliciesBanner = () => wrapper.findComponent(InvalidPoliciesBanner);
  const findExceedingActionsBanner = () => wrapper.findComponent(ExceedingActionsBanner);
  const findDeprecatedCustomScanBanner = () => wrapper.findComponent(DeprecatedCustomScanBanner);
  const findExceedingScheduledRulesBanner = () =>
    wrapper.findComponent(ExceedingScheduledRulesBanner);
  const findInvalidPolicyYamlBanner = () => wrapper.findComponent(InvalidPolicyYamlBanner);
  const findMalwareRolloutBanner = () => wrapper.findComponent(MalwareRolloutBanner);
  const findMissingPolicyYamlBanner = () => wrapper.findComponent(MissingPolicyYamlBanner);

  const linkSecurityPoliciesProject = async () => {
    findScanNewPolicyModal().vm.$emit('project-updated', {
      text: projectLinkSuccessText,
      variant: 'success',
    });
    await nextTick();
  };

  const createWrapper = ({ props = {}, provide = {} } = {}) => {
    wrapper = shallowMountExtended(ListHeader, {
      propsData: {
        hasExceedingScheduledLimitPolicies: false,
        hasExceedingActionLimitPolicies: false,
        hasDeprecatedCustomScanPolicies: false,
        hasInvalidPolicies: false,
        disableScanPolicyUpdate: false,
        disableSecurityPolicyProject: false,
        ...props,
      },
      provide: {
        documentationPath,
        newPolicyPath,
        assignedPolicyProject: null,
        namespaceType: NAMESPACE_TYPES.PROJECT,
        designatedAsCsp: false,
        ...provide,
      },
      stubs: {
        GlButton,
        GlSprintf,
        PageHeading,
      },
    });
  };

  describe('project owner', () => {
    beforeEach(() => {
      createWrapper();
    });

    it('displays "New policy" button with correct text and link', () => {
      expect(findNewPolicyButton().exists()).toBe(true);
      expect(findNewPolicyButton().text()).toBe(NEW_POLICY_BUTTON_TEXT);
      expect(findNewPolicyButton().attributes('href')).toBe(newPolicyPath);
      expect(findExceedingScheduledRulesBanner().exists()).toBe(false);
    });

    it.each`
      status        | component                       | findFn                         | exists
      ${'does'}     | ${'edit policy project button'} | ${findEditPolicyProjectButton} | ${true}
      ${'does not'} | ${'view policy project button'} | ${findViewPolicyProjectButton} | ${false}
      ${'does not'} | ${'alert component'}            | ${findErrorAlert}              | ${false}
      ${'does'}     | ${'header'}                     | ${findHeader}                  | ${true}
      ${'does not'} | ${'invalid policies banner'}    | ${findInvalidPoliciesBanner}   | ${false}
      ${'does not'} | ${'invalid policy yaml banner'} | ${findInvalidPolicyYamlBanner} | ${false}
      ${'does not'} | ${'missing policy yaml banner'} | ${findMissingPolicyYamlBanner} | ${false}
      ${'does'}     | ${'malware rollout banner'}     | ${findMalwareRolloutBanner}    | ${true}
      ${'does not'} | ${'csp banner'}                 | ${findCspBanner}               | ${false}
      ${'does not'} | ${'csp badge'}                  | ${findCspBadge}                | ${false}
    `('$status display the $component', ({ findFn, exists }) => {
      expect(findFn().exists()).toBe(exists);
    });

    it('mounts the scan new policy modal', () => {
      expect(findScanNewPolicyModal().exists()).toBe(true);
    });

    describe('when the action button is clicked', () => {
      beforeEach(async () => {
        await findEditPolicyProjectButton().vm.$emit('click');
      });

      it('displays scan new policy modal', () => {
        expect(findScanNewPolicyModal().props().visible).toBe(true);
      });
    });

    describe('linking security policies project', () => {
      beforeEach(async () => {
        await linkSecurityPoliciesProject();
      });

      describe('when scan new modal policy emits event', () => {
        it('displays the alert component', () => {
          expect(findErrorAlert().text()).toBe(projectLinkSuccessText);
          expect(wrapper.emitted('update-policy-list')).toStrictEqual([
            [
              {
                hasPolicyProject: undefined,
                shouldUpdatePolicyList: true,
              },
            ],
          ]);
        });
      });

      describe('when scan new modal policy is processing a new link', () => {
        beforeEach(async () => {
          findScanNewPolicyModal().vm.$emit('updating-project');

          await nextTick();
        });

        it('hides the previous alert', () => {
          expect(findErrorAlert().exists()).toBe(false);
        });
      });
    });
  });

  describe('description', () => {
    it.each`
      namespaceType              | designatedAsCsp | expectedText
      ${NAMESPACE_TYPES.GROUP}   | ${false}        | ${'Enforce security policies for all projects in this group.'}
      ${NAMESPACE_TYPES.GROUP}   | ${true}         | ${'Enforce security policies for all groups within your instance.'}
      ${NAMESPACE_TYPES.PROJECT} | ${false}        | ${'Enforce security policies for this project.'}
    `(
      'displays the description for $namespaceType and designatedAsCsp as $designatedAsCsp',
      ({ designatedAsCsp, expectedText, namespaceType }) => {
        createWrapper({ provide: { designatedAsCsp, namespaceType } });
        expect(findPageDescription().text()).toMatchInterpolatedText(expectedText);
        expect(findMoreInformationLink().attributes('href')).toBe(documentationPath);
      },
    );
  });

  describe('alerts', () => {
    describe('when there are deprecated scans', () => {
      beforeEach(() => {
        createWrapper({ props: { hasDeprecatedCustomScanPolicies: true } });
      });

      it('displays the "deprecated-custom-scan-banner"', () => {
        expect(findDeprecatedCustomScanBanner().exists()).toBe(true);
      });
    });

    describe('when there are invalid policies', () => {
      beforeEach(() => {
        createWrapper({ props: { hasInvalidPolicies: true } });
      });

      it('displays the invalid policies banner', () => {
        expect(findInvalidPoliciesBanner().exists()).toBe(true);
      });
    });

    it('always displays the malware rollout banner', () => {
      createWrapper();
      expect(findMalwareRolloutBanner().exists()).toBe(true);
    });
  });

  describe('invalid policy yaml banner', () => {
    const policyYamlPath = '/path/to/policy.yml';

    describe('when assignedPolicyProject is null', () => {
      beforeEach(() => {
        createWrapper({ provide: { assignedPolicyProject: null } });
      });

      it('does not display the banner', () => {
        expect(findInvalidPolicyYamlBanner().exists()).toBe(false);
      });
    });

    describe('when policyYamlHasSyntaxErrors is false', () => {
      beforeEach(() => {
        createWrapper({
          provide: {
            assignedPolicyProject: {
              id: '1',
              policyYamlHasSyntaxErrors: false,
              policyYamlPath,
            },
          },
        });
      });

      it('does not display the banner', () => {
        expect(findInvalidPolicyYamlBanner().exists()).toBe(false);
      });
    });

    describe('when policyYamlHasSyntaxErrors is undefined', () => {
      beforeEach(() => {
        createWrapper({
          provide: {
            assignedPolicyProject: {
              id: '1',
              policyYamlPath,
            },
          },
        });
      });

      it('does not display the banner', () => {
        expect(findInvalidPolicyYamlBanner().exists()).toBe(false);
      });
    });

    describe('when policyYamlHasSyntaxErrors is true', () => {
      beforeEach(() => {
        createWrapper({
          provide: {
            assignedPolicyProject: {
              id: '1',
              policyYamlHasSyntaxErrors: true,
              policyYamlPath,
            },
          },
        });
      });

      it('displays the banner', () => {
        expect(findInvalidPolicyYamlBanner().exists()).toBe(true);
      });
    });
  });

  describe('missing policy yaml banner', () => {
    const policyYamlPath = '/path/to/policy.yml';

    describe('when assignedPolicyProject is null', () => {
      beforeEach(() => {
        createWrapper({ provide: { assignedPolicyProject: null } });
      });

      it('does not display the banner', () => {
        expect(findMissingPolicyYamlBanner().exists()).toBe(false);
      });
    });

    describe('when policyYamlMissing is false', () => {
      beforeEach(() => {
        createWrapper({
          provide: {
            assignedPolicyProject: {
              id: '1',
              policyYamlMissing: false,
              policyYamlPath,
            },
          },
        });
      });

      it('does not display the banner', () => {
        expect(findMissingPolicyYamlBanner().exists()).toBe(false);
      });
    });

    describe('when policyYamlMissing is true', () => {
      beforeEach(() => {
        createWrapper({
          provide: {
            assignedPolicyProject: {
              id: '1',
              policyYamlMissing: true,
              policyYamlPath,
            },
          },
        });
      });

      it('displays the banner', () => {
        expect(findMissingPolicyYamlBanner().exists()).toBe(true);
      });
    });
  });

  describe('project user', () => {
    it('does not display "New policy" button', () => {
      createWrapper({
        props: { disableSecurityPolicyProject: true, disableScanPolicyUpdate: true },
        provide: { assignedPolicyProject: { id: '1' } },
      });

      expect(findNewPolicyButton().exists()).toBe(false);
    });

    describe('with a security policy project', () => {
      beforeEach(() => {
        createWrapper({
          props: { disableSecurityPolicyProject: true },
          provide: { assignedPolicyProject: { id: '1' } },
        });
      });

      it.each`
        status        | component                       | findFn                         | exists
        ${'does not'} | ${'edit policy project button'} | ${findEditPolicyProjectButton} | ${false}
        ${'does'}     | ${'view policy project button'} | ${findViewPolicyProjectButton} | ${true}
      `('$status display the $component', ({ findFn, exists }) => {
        expect(findFn().exists()).toBe(exists);
      });

      it('announces that the view policy project link opens in a new tab', () => {
        const button = findViewPolicyProjectButton();

        expect(button.attributes('target')).toBe('_blank');
        expect(button.text()).toContain('View policy project');
        expect(button.text()).toContain('(opens in a new tab)');
      });
    });

    describe('without a security policy project', () => {
      beforeEach(() => {
        createWrapper({
          props: { disableSecurityPolicyProject: true },
        });
      });

      it.each`
        component                       | findFn
        ${'edit policy project button'} | ${findEditPolicyProjectButton}
        ${'view policy project button'} | ${findViewPolicyProjectButton}
      `('does not display the $component', ({ findFn }) => {
        expect(findFn().exists()).toBe(false);
      });
    });
  });

  describe('permission props', () => {
    it.each([true, false])(
      'passes disableSecurityPolicyProject %s to the project modal',
      (value) => {
        createWrapper({ props: { disableSecurityPolicyProject: value } });

        expect(findScanNewPolicyModal().props('disableSecurityPolicyProject')).toBe(value);
      },
    );

    describe('when the permission props are not passed', () => {
      it('hides the write actions', () => {
        createWrapper({
          props: { disableScanPolicyUpdate: undefined, disableSecurityPolicyProject: undefined },
        });

        expect(findNewPolicyButton().exists()).toBe(false);
        expect(findEditPolicyProjectButton().exists()).toBe(false);
      });
    });
  });

  describe('exceeding action count', () => {
    describe('when scan execution policies has exceeding number of actions', () => {
      beforeEach(() => {
        createWrapper({
          props: {
            hasExceedingActionLimitPolicies: true,
          },
        });
      });

      it('renders banner', () => {
        expect(findExceedingActionsBanner().exists()).toBe(true);
      });
    });
  });

  describe('exceeding schedule rules count', () => {
    it('renders a banner if number of scheduled rules is exceeded', () => {
      createWrapper({
        props: {
          hasExceedingScheduledLimitPolicies: true,
        },
      });
      expect(findExceedingScheduledRulesBanner().exists()).toBe(true);
    });
  });

  describe('CSP group', () => {
    it('renders', () => {
      createWrapper({ provide: { designatedAsCsp: true } });
      expect(findCspBanner().exists()).toBe(true);
      expect(findCspBadge().exists()).toBe(true);
    });
  });
});

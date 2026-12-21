import { GlBadge } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import ViolationsSection from 'ee/agent_artifacts/components/violations_section.vue';
import CrudComponent from '~/vue_shared/components/crud_component.vue';

describe('ViolationsSection', () => {
  let wrapper;

  const buildViolation = (overrides = {}) => ({
    id: 'gid://gitlab/ComplianceManagement::Projects::ComplianceViolation/1',
    status: 'DETECTED',
    project: { id: 'gid://gitlab/Project/39', fullPath: 'group/project' },
    complianceControl: {
      id: 'gid://gitlab/ComplianceRequirementsControl/3',
      name: 'delete_tools_require_approval',
    },
    ...overrides,
  });

  const createComponent = (
    violations = [buildViolation()],
    { aiGovernanceViolations = true, policyStorePath = '' } = {},
  ) => {
    wrapper = shallowMountExtended(ViolationsSection, {
      propsData: { violations },
      provide: { glFeatures: { aiGovernanceViolations }, policyStorePath },
      stubs: { CrudComponent },
    });
  };

  const findItems = () => wrapper.findAllByTestId('violation-item');
  const findBadges = () => wrapper.findAllComponents(GlBadge);
  const findButtons = () => wrapper.findAllComponentsByTestId('view-violation-button');
  const findPolicyButtons = () => wrapper.findAllComponentsByTestId('create-policy-button');

  it('renders a collapsible section titled with the number of violations', () => {
    createComponent([
      buildViolation(),
      buildViolation({ id: 'gid://gitlab/ComplianceManagement::Projects::ComplianceViolation/2' }),
    ]);

    const section = wrapper.findComponent(CrudComponent);
    expect(section.props()).toMatchObject({ title: 'Violations', count: 2, isCollapsible: true });
  });

  it('names the violated control and links to the violation', () => {
    createComponent();

    expect(wrapper.findByTestId('violation-control').text()).toBe('Delete tools require approval');
    expect(findButtons().at(0).attributes('href')).toBe(
      '/group/project/-/security/compliance_violations/1',
    );
    expect(findButtons().at(0).text()).toBe('View violation');
  });

  it('falls back to the humanized control name for a control without a title', () => {
    createComponent([buildViolation({ complianceControl: { id: '1', name: 'a_new_control' } })]);

    expect(wrapper.findByTestId('violation-control').text()).toBe('A new control');
  });

  it.each`
    status         | text           | variant
    ${'DETECTED'}  | ${'Detected'}  | ${'danger'}
    ${'IN_REVIEW'} | ${'In review'} | ${'warning'}
    ${'RESOLVED'}  | ${'Resolved'}  | ${'success'}
    ${'DISMISSED'} | ${'Dismissed'} | ${'neutral'}
  `('shows a $variant badge reading $text for the $status status', ({ status, text, variant }) => {
    createComponent([buildViolation({ status })]);

    expect(findBadges().at(0).text()).toBe(text);
    expect(findBadges().at(0).props('variant')).toBe(variant);
  });

  it('renders every violation', () => {
    createComponent([
      buildViolation(),
      buildViolation({
        id: 'gid://gitlab/ComplianceManagement::Projects::ComplianceViolation/2',
        status: 'RESOLVED',
      }),
    ]);

    expect(findItems()).toHaveLength(2);
  });

  it('does not render the button for a violation ID that is not a global ID', () => {
    createComponent([buildViolation({ id: 'not-a-global-id' })]);

    expect(findButtons()).toHaveLength(0);
  });

  it('does not render the button without the project of the violation', () => {
    createComponent([buildViolation({ project: null })]);

    expect(findButtons()).toHaveLength(0);
  });

  describe('Create policy', () => {
    const policyStorePath = '/groups/group/-/security/policy_store';

    it('links to the policy store the page provides', () => {
      createComponent([buildViolation()], { policyStorePath });

      expect(findPolicyButtons().at(0).attributes('href')).toBe(policyStorePath);
      expect(findPolicyButtons().at(0).text()).toBe('Create policy');
    });

    it.each`
      description                                     | options
      ${'when the user cannot open the policy store'} | ${{}}
      ${'with the violations flag off'}               | ${{ policyStorePath, aiGovernanceViolations: false }}
    `('is not shown $description', ({ options }) => {
      createComponent([buildViolation()], options);

      expect(findPolicyButtons()).toHaveLength(0);
    });
  });
});

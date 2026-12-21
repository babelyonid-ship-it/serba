import { lastRequestVariables, snapshotRequests } from '@gitlab/frontend-tests/integration';
import { screen } from '@testing-library/vue';
import eligibleProjects from 'test_fixtures/graphql/security_policies/integration/get_spp_eligible_projects.query.graphql.json';
import linkedGroupsProjects from 'test_fixtures/graphql/security_policies/integration/get_spp_linked_groups_projects.query.graphql.json';
import { EXCEPT_PROJECTS } from 'ee/security_orchestration/components/policy_editor/scope/constants';
import { setFeatureFlags } from '../test_support/harness';
import {
  getText,
  waitAndClick,
  waitForAssertion,
  waitForElement,
} from '../test_support/dom_helpers';
import { GROUP_PATH, mountPolicyEditor, POLICY_PROJECT_PATH } from '../test_setup';

const findExceptionTypeToggle = () =>
  document.querySelector('[data-testid="exception-type"] button');
const findListboxItem = (value) => document.querySelector(`[data-testid="listbox-item-${value}"]`);
const findProjectsToggle = () => screen.queryByRole('button', { name: 'Select projects' });

const [eligibleProject] = eligibleProjects.data.project.securityPolicyEligibleProjects.nodes;
const [linkedProject] =
  linkedGroupsProjects.data.project.securityPolicyProjectLinkedGroups.nodes[0].projects.nodes;

// The flag is read only at group level with an assigned policy project, which the editor
// dataset provides.
const mountGroupEditor = async () => {
  mountPolicyEditor({ fullPath: GROUP_PATH, policy: null });

  await waitForElement(findExceptionTypeToggle);
};

// "Except projects" is the default scope's first choice that lists projects.
const chooseExceptProjectsScope = async () => {
  await waitAndClick(findExceptionTypeToggle);
  await waitAndClick(() => findListboxItem(EXCEPT_PROJECTS));
};

describe('securityPolicyEligibleProjectsDropdown feature flag', () => {
  describe.each`
    enabled  | requested                       | skipped                         | listed
    ${true}  | ${'getSppEligibleProjects'}     | ${'getSppLinkedGroupsProjects'} | ${eligibleProject}
    ${false} | ${'getSppLinkedGroupsProjects'} | ${'getSppEligibleProjects'}     | ${linkedProject}
  `('when the flag is $enabled', ({ enabled, requested, skipped, listed }) => {
    setupBeforeEach(async () => {
      setFeatureFlags({ securityPolicyEligibleProjectsDropdown: enabled });
      await mountGroupEditor();
    });

    it(`lists the scope's projects with ${requested}, not ${skipped}`, async () => {
      await chooseExceptProjectsScope();

      await waitForAssertion(() => {
        expect(lastRequestVariables(requested)).toMatchObject({ fullPath: POLICY_PROJECT_PATH });
      });

      expect(snapshotRequests()[skipped]).toBeUndefined();

      await waitAndClick(findProjectsToggle);

      await waitForAssertion(() => {
        expect(getText(findListboxItem(listed.id))).toContain(listed.name);
      });
    });
  });
});

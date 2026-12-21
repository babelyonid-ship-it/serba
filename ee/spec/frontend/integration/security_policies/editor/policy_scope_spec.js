import { uniqBy } from 'lodash-es';
import { parse } from 'yaml';
import { lastRequestVariables, setQueryVariant } from '@gitlab/frontend-tests/integration';
import { screen } from '@testing-library/vue';
import complianceFrameworks from 'test_fixtures/graphql/security_policies/integration/get_compliance_frameworks_for_dropdown.query.graphql.json';
import groupProjects from 'test_fixtures/graphql/security_policies/integration/get_group_projects_policy_scopes.query.graphql.json';
import linkedGroups from 'test_fixtures/graphql/security_policies/integration/get_spp_linked_groups_policy_scopes.query.graphql.json';
import childProjects from 'test_fixtures/graphql/security_policies/integration/get_spp_linked_p_groups_children_projects.query.graphql.json';
import linkedGroupsProjects from 'test_fixtures/graphql/security_policies/integration/get_spp_linked_groups_projects.query.graphql.json';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import {
  APPROVAL_POLICY_TYPE,
  PIPELINE_EXECUTION_POLICY_TYPE,
  SCAN_EXECUTION_POLICY_TYPE,
} from 'ee/security_orchestration/components/constants';
import { getText, waitForAssertion, waitForElement } from '../test_support/dom_helpers';
import getGroupProjects from '../fixture_variants/get_group_projects';
import getSppLinkedGroups from '../fixture_variants/get_spp_linked_groups';
import getSppLinkedProjectsGroups from '../fixture_variants/get_spp_linked_projects_groups';
import { GROUP_PATH, POLICY_PROJECT_PATH, PROJECT_PATH, mountPolicyEditor } from '../test_setup';

// Records pinned by the 'with policies scoped by every scope kind' context of
// ee/spec/frontend/fixtures/security_policies_integration.rb.
const FRAMEWORKS = complianceFrameworks.data.namespace.complianceFrameworks.nodes;
const ROOT_PROJECTS = groupProjects.data.group.projects.nodes;
const LINKED_PROJECTS =
  linkedGroupsProjects.data.project.securityPolicyProjectLinkedGroups.nodes[0].projects.nodes;
// One entry per project: the scoped group's node lists subgroup A's project too.
const CHILD_PROJECTS = uniqBy(
  childProjects.data.groups.nodes.flatMap(({ projects }) => projects.nodes),
  'id',
);
const [LINKED_GROUP] = linkedGroups.data.project.securityPolicyProjectLinkedGroups.nodes;
const SUBGROUP_A = LINKED_GROUP.descendantGroups.nodes.find(
  ({ name }) => name === 'Scoped subgroup A',
);

const POLICY_TYPES = [
  SCAN_EXECUTION_POLICY_TYPE,
  APPROVAL_POLICY_TYPE,
  PIPELINE_EXECUTION_POLICY_TYPE,
];

const findPreview = () => screen.queryByTestId('rule-editor-preview-content');
const findScopeTypeListbox = () => screen.queryByTestId('project-scope-type');
const findExceptionTypeListbox = () => screen.queryByTestId('exception-type');
const findProjectScopeText = () => screen.queryByTestId('policy-scope-project-text');
const findListboxItem = (value) => screen.queryByTestId(`listbox-item-${value}`);

// The preview nests the policy under its type: `<type>: [policy]`.
const previewScope = () => {
  const [[policy]] = Object.values(parse(findPreview().textContent));
  return policy.policy_scope;
};

const idsOf = (nodes) => nodes.map(({ id }) => getIdFromGraphQLId(id)).sort((a, b) => a - b);
const scopeIds = (items = []) => items.map(({ id }) => id).sort((a, b) => a - b);

// Opens the listbox the item belongs to, so the pick goes through its toggle like a user's.
const pick = async (value) => {
  const item = await waitForElement(() => findListboxItem(value));
  const toggle = item.closest('.gl-new-dropdown').querySelector('.gl-new-dropdown-toggle');

  if (toggle.getAttribute('aria-expanded') !== 'true') {
    toggle.click();
  }

  item.click();
};

const pickAll = async (nodes) => {
  for (const { id } of nodes) {
    // Each pick re-renders the list the next one is in, so they run in order.
    // eslint-disable-next-line no-await-in-loop
    await pick(id);
  }
};

const chooseScopeType = async (value) => {
  await waitForElement(findScopeTypeListbox);
  await pick(value);
};

const chooseProjectException = () => pick('except_projects');

const waitForScope = (assertion) =>
  waitForAssertion(() => {
    assertion(previewScope());
  });

describe('Security policy editor policy scope', () => {
  describe.each(POLICY_TYPES)(
    'on a project that is not a security policy project, %s editor',
    (policyType) => {
      setupBeforeEach(async () => {
        mountPolicyEditor({ fullPath: PROJECT_PATH, policyType, policy: null });
        await waitForElement(findProjectScopeText);
      });

      it('applies the policy to the current project without a scope selector', () => {
        expect(getText(findProjectScopeText())).toBe('Apply this policy to current project.');
        expect(findScopeTypeListbox()).toBe(null);
        expect(lastRequestVariables('getSppLinkedProjectsGroups')).toEqual({
          fullPath: PROJECT_PATH,
        });
      });
    },
  );

  describe('in a group', () => {
    beforeEach(() => {
      setQueryVariant(getSppLinkedGroups).policyScopes();
    });

    describe('with the default scope', () => {
      setupBeforeEach(async () => {
        mountPolicyEditor({ fullPath: GROUP_PATH, policy: null });
        await waitForElement(findScopeTypeListbox);
      });

      it('starts at all projects in the group with no exceptions', async () => {
        expect(getText(findScopeTypeListbox())).toContain('all projects in this group');
        expect(getText(findExceptionTypeListbox())).toContain('without project exceptions');

        await waitForScope((scope) => {
          expect(scope).toEqual({ projects: { excluding: [] } });
        });
      });
    });

    describe.each([APPROVAL_POLICY_TYPE, PIPELINE_EXECUTION_POLICY_TYPE])(
      '%s editor',
      (policyType) => {
        setupBeforeEach(async () => {
          mountPolicyEditor({ fullPath: GROUP_PATH, policyType, policy: null });
          await waitForElement(findScopeTypeListbox);
        });

        it('writes the specific projects picked', async () => {
          await chooseScopeType('specific_projects');
          await pickAll(LINKED_PROJECTS);

          await waitForScope((scope) => {
            expect(scopeIds(scope.projects.including)).toEqual(idsOf(LINKED_PROJECTS));
          });
        });
      },
    );

    describe('with linked groups', () => {
      // Subgroup A's project and the scoped group's own project, one exception from each.
      const PICKED_GROUPS = [LINKED_GROUP, SUBGROUP_A];

      const scopeToPickedGroups = async () => {
        await chooseScopeType('all_projects_in_linked_groups');
        await pickAll(PICKED_GROUPS);
      };

      setupBeforeEach(async () => {
        mountPolicyEditor({ fullPath: GROUP_PATH, policy: null });
        await waitForElement(findScopeTypeListbox);
      });

      it('writes the groups picked', async () => {
        await scopeToPickedGroups();

        await waitForScope((scope) => {
          expect(scopeIds(scope.groups.including)).toEqual(idsOf(PICKED_GROUPS));
          expect(scope.projects.excluding).toEqual([]);
        });
        expect(lastRequestVariables('getSppLinkedGroups')).toMatchObject({
          fullPath: POLICY_PROJECT_PATH,
        });
      });

      it('also writes the projects picked as exceptions', async () => {
        await scopeToPickedGroups();
        await chooseProjectException();
        await pickAll(CHILD_PROJECTS);

        await waitForScope((scope) => {
          expect(scopeIds(scope.groups.including)).toEqual(idsOf(PICKED_GROUPS));
          expect(scopeIds(scope.projects.excluding)).toEqual(idsOf(CHILD_PROJECTS));
        });
      });
    });
  });

  describe.each`
    context                                             | fullPath        | projects           | projectsOperation               | projectsPath
    ${'in a group'}                                     | ${GROUP_PATH}   | ${LINKED_PROJECTS} | ${'getSppLinkedGroupsProjects'} | ${POLICY_PROJECT_PATH}
    ${'on a project that is a security policy project'} | ${PROJECT_PATH} | ${ROOT_PROJECTS}   | ${'getGroupProjects'}           | ${GROUP_PATH}
  `(
    '$context, scan execution editor',
    ({ fullPath, projects, projectsOperation, projectsPath }) => {
      beforeEach(() => {
        setQueryVariant(getSppLinkedProjectsGroups).linked();
        setQueryVariant(getGroupProjects).policyScopes();
      });

      setupBeforeEach(async () => {
        mountPolicyEditor({ fullPath, policy: null });
        await waitForElement(findScopeTypeListbox);
      });

      it('writes the specific projects picked', async () => {
        await chooseScopeType('specific_projects');
        await pickAll(projects);

        await waitForScope((scope) => {
          expect(scopeIds(scope.projects.including)).toEqual(idsOf(projects));
        });
        expect(lastRequestVariables(projectsOperation)).toMatchObject({ fullPath: projectsPath });
      });

      it('writes the projects picked as exceptions', async () => {
        await chooseProjectException();
        await pickAll(projects);

        await waitForScope((scope) => {
          expect(scopeIds(scope.projects.excluding)).toEqual(idsOf(projects));
        });
      });

      it('writes the compliance frameworks picked', async () => {
        await chooseScopeType('projects_with_framework');
        await pickAll(FRAMEWORKS);

        await waitForScope((scope) => {
          expect(scopeIds(scope.compliance_frameworks)).toEqual(idsOf(FRAMEWORKS));
        });
        expect(lastRequestVariables('getComplianceFrameworksForDropdown')).toMatchObject({
          fullPath: GROUP_PATH,
        });
      });
    },
  );
});

import {
  lastRequestVariables,
  setQueryVariant,
  snapshotRequests,
} from '@gitlab/frontend-tests/integration';
import { screen } from '@testing-library/vue';
import { getText, waitForAssertion } from '../test_support/dom_helpers';
import projectSecurityPolicies from '../fixture_variants/project_security_policies';
import groupSecurityPolicies from '../fixture_variants/group_security_policies';
import getGroupProjectsCount from '../fixture_variants/get_group_projects_count';
import getSppLinkedProjectsGroups from '../fixture_variants/get_spp_linked_projects_groups';
import { GROUP_PATH, PROJECT_PATH, findPolicyRows, mountPoliciesList } from '../test_setup';

// Names pinned by the 'with policies scoped by every scope kind' context of
// ee/spec/frontend/fixtures/security_policies_integration.rb.
const FRAMEWORKS = 'Scoped to compliance frameworks';
const SPECIFIC_PROJECTS = 'Scoped to specific projects';
const ALL_BUT_ONE = 'Scoped to all projects except one';
const LINKED_GROUPS = 'Scoped to linked groups';
const INCLUDED_AND_EXCLUDED = 'Scoped to included and excluded projects';
const SCOPED_POLICIES = [
  FRAMEWORKS,
  SPECIFIC_PROJECTS,
  ALL_BUT_ONE,
  LINKED_GROUPS,
  INCLUDED_AND_EXCLUDED,
];
const UNSCOPED_POLICY = 'Run DAST in every pipeline';

const findRow = (name) =>
  findPolicyRows().find(
    (row) => getText(row.querySelector('[data-testid="policy-name-cell"]')) === name,
  );

const scopeCellText = (name) =>
  getText(findRow(name).querySelector('[data-testid="policy-scope-cell"]'));

const findDrawerScope = () => screen.queryByTestId('policy-scope');

const waitForRows = (names) =>
  waitForAssertion(() => {
    names.forEach((name) => expect(findRow(name)).toBeDefined());
  });

const openDrawer = async (name) => {
  findRow(name).click();

  await waitForAssertion(() => {
    expect(findDrawerScope()).not.toBe(null);
  });
};

const expectTextToInclude = (text, fragments, absent = []) => {
  fragments.forEach((fragment) => expect(text).toContain(fragment));
  absent.forEach((fragment) => expect(text).not.toContain(fragment));
};

describe('Security policies list policy scope', () => {
  describe('on a project that is not a security policy project', () => {
    setupBeforeEach(async () => {
      setQueryVariant(projectSecurityPolicies).policyScopes();
      setQueryVariant(getSppLinkedProjectsGroups).policyScopes();
      mountPoliciesList({ fullPath: PROJECT_PATH });
      await waitForRows(SCOPED_POLICIES);
    });

    it('reads "This project" for every scoped policy', async () => {
      // Without linked items the cell reads the same before and after they arrive.
      await waitForAssertion(() => {
        expect(lastRequestVariables('getSppLinkedProjectsGroups')).toEqual({
          fullPath: PROJECT_PATH,
        });
      });

      SCOPED_POLICIES.forEach((name) => expect(scopeCellText(name)).toBe('This project'));
      expect(lastRequestVariables('projectSecurityPolicies')).toMatchObject({
        fullPath: PROJECT_PATH,
        relationship: 'INHERITED',
      });
    });

    it('says the drawer applies the policy to the current project', async () => {
      await openDrawer(SPECIFIC_PROJECTS);

      await waitForAssertion(() => {
        expect(getText(findDrawerScope())).toContain('This policy is applied to current project.');
      });
    });
  });

  // The group's projects count and the project's linked items are recorded for the scoped
  // namespace too: another record under the same path makes Apollo refetch the policies.
  describe.each`
    context                                             | fullPath        | operation                    | scopedVariants                                    | isSpp    | exceptionHeader                                  | unscopedText
    ${'on a project that is a security policy project'} | ${PROJECT_PATH} | ${'projectSecurityPolicies'} | ${[projectSecurityPolicies]}                      | ${true}  | ${'All projects linked to this project except:'} | ${'All projects linked to security policy project.'}
    ${'in a group'}                                     | ${GROUP_PATH}   | ${'securityPolicies'}        | ${[groupSecurityPolicies, getGroupProjectsCount]} | ${false} | ${'All projects in this group except:'}          | ${'Default mode'}
  `('$context', ({ fullPath, operation, scopedVariants, isSpp, exceptionHeader, unscopedText }) => {
    beforeEach(() => {
      if (isSpp) {
        setQueryVariant(getSppLinkedProjectsGroups).linked();
      }
    });

    const expectLinkedItemsRequest = () => {
      if (isSpp) {
        expect(lastRequestVariables('getSppLinkedProjectsGroups')).toEqual({ fullPath });
      } else {
        expect(snapshotRequests().getSppLinkedProjectsGroups).toBeUndefined();
      }
    };

    describe('with an unscoped policy', () => {
      setupBeforeEach(async () => {
        mountPoliciesList({ fullPath });
        await waitForRows([UNSCOPED_POLICY]);
      });

      it('reads the default scope', async () => {
        // On a project the cell changes once the linked items arrive, after the rows.
        await waitForAssertion(() => {
          expect(scopeCellText(UNSCOPED_POLICY)).toContain(unscopedText);
        });
        expect(lastRequestVariables(operation)).toMatchObject({
          fullPath,
          relationship: 'INHERITED',
        });
        expectLinkedItemsRequest();
      });
    });

    describe('with policies scoped by every scope kind', () => {
      setupBeforeEach(async () => {
        scopedVariants.forEach((variants) => setQueryVariant(variants).policyScopes());
        if (isSpp) {
          setQueryVariant(getSppLinkedProjectsGroups).policyScopesLinked();
        }
        mountPoliciesList({ fullPath });
        await waitForRows(SCOPED_POLICIES);
      });

      it('reads each policy scope in its scope cell', async () => {
        await waitForAssertion(() => {
          expectTextToInclude(scopeCellText(FRAMEWORKS), ['GDPR', 'SOX']);
        });
        expectTextToInclude(scopeCellText(SPECIFIC_PROJECTS), [
          '2 projects:',
          'Scoped project A',
          'Scoped project B',
        ]);
        expectTextToInclude(scopeCellText(ALL_BUT_ONE), [exceptionHeader, 'Scoped project B']);
        expect(scopeCellText(LINKED_GROUPS)).toBe('All projects in linked groups (2 groups)');
        expectTextToInclude(
          scopeCellText(INCLUDED_AND_EXCLUDED),
          ['1 project:', 'Scoped project A'],
          ['Scoped project B'],
        );
        expect(lastRequestVariables(operation)).toMatchObject({
          fullPath,
          relationship: 'INHERITED',
        });
        expectLinkedItemsRequest();
      });

      it.each`
        name                     | present                                                           | absent
        ${FRAMEWORKS}            | ${['GDPR', 'SOX']}                                                | ${[]}
        ${SPECIFIC_PROJECTS}     | ${['2 projects:', 'Scoped project A', 'Scoped project B']}        | ${[]}
        ${ALL_BUT_ONE}           | ${[exceptionHeader, 'Scoped project B']}                          | ${['Scoped project A']}
        ${LINKED_GROUPS}         | ${['Scoped subgroup A', 'Scoped subgroup B', 'Scoped project B']} | ${[]}
        ${INCLUDED_AND_EXCLUDED} | ${['1 project:', 'Scoped project A']}                             | ${['Scoped project B']}
      `('shows the scope of "$name" in its drawer', async ({ name, present, absent }) => {
        await openDrawer(name);

        await waitForAssertion(() => {
          expectTextToInclude(getText(findDrawerScope()), present, absent);
        });
      });
    });
  });
});

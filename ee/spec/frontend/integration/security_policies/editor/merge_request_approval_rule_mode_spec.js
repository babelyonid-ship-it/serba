import { parse } from 'yaml';
import projectMembers from 'test_fixtures/graphql/security_policies/integration/search_project_members.query.graphql.json';
import groupUsers from 'test_fixtures/graphql/security_policies/integration/group_users_search.query.graphql.json';
import namespaceGroups from 'test_fixtures/graphql/security_policies/integration/get_namespace_groups.query.graphql.json';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import { APPROVAL_POLICY_TYPE } from 'ee/security_orchestration/components/constants';
import {
  getText,
  waitAndClick,
  waitAndSetValue,
  waitForAssertion,
  waitForElement,
} from '../test_support/dom_helpers';
import { GROUP_PATH, mountPolicyEditor, PROJECT_PATH } from '../test_setup';

const [{ user: PROJECT_USER }] = projectMembers.data.project.projectMembers.nodes;
const [{ user: GROUP_USER }] = groupUsers.data.namespace.users.nodes;
const [GROUP] = namespaceGroups.data.groups.nodes;

const USERS = {
  [PROJECT_PATH]: PROJECT_USER,
  [GROUP_PATH]: GROUP_USER,
};

const findPreview = () => document.querySelector('[data-testid="rule-editor-preview-content"]');
const previewPolicy = () => parse(findPreview().textContent).approval_policy[0];

const findDisabledSectionOverlay = () =>
  document.querySelector('[data-testid="disabled-section-overlay"]');
const settingsTitles = () =>
  [...document.querySelectorAll('.gl-accordion-item-header')].map((header) => getText(header));

const findScanTypeToggle = () => document.querySelector('#scanType button');
const findScanTypeOption = (value) =>
  document.querySelector(`#scanType [data-testid="listbox-item-${value}"]`);

const findApproverAction = () => document.querySelector('[data-testid="action-0"]');
const findApprovalsInput = () =>
  findApproverAction().querySelector('[data-testid="approvals-required-input"]');

// Each approver row repeats the type listbox; a second row offers the same values.
const findTypeListbox = (row) =>
  findApproverAction().querySelectorAll('[data-testid="available-types"]')[row];
const findTypeToggle = (row) => findTypeListbox(row)?.querySelector('button');
const findTypeOption = (row, value) =>
  findTypeListbox(row)?.querySelector(`[data-testid="listbox-item-${value}"]`);

const findApproverItems = (row) =>
  findApproverAction().querySelectorAll('[data-testid="approver-items"]')[row];
const findApproverItemsToggle = (row) => findApproverItems(row)?.querySelector('button');
const findApproverOption = (row, graphqlId) =>
  findApproverItems(row)?.querySelector(`[data-testid="listbox-item-${graphqlId}"]`);

const pickApprover = async ({ row, graphqlId }) => {
  await waitAndClick(() => findApproverItemsToggle(row));
  await waitAndClick(() => findApproverOption(row, graphqlId));
};

const mountCreatePage = async (fullPath) => {
  mountPolicyEditor({ policy: null, policyType: APPROVAL_POLICY_TYPE, fullPath });

  await waitForElement(findPreview);
  await waitForElement(findApproverAction);
};

// The approver list loads after a 250ms search debounce, so the boot waits for it: a test-phase
// wait that spans the debounce is projected over the CI slow line.
const mountWithApproverType = async ({ fullPath, type, graphqlId }) => {
  await mountCreatePage(fullPath);
  await waitAndClick(() => findTypeToggle(0));
  await waitAndClick(() => findTypeOption(0, type));
  await waitForElement(() => findApproverOption(0, graphqlId));
};

const SCAN_FINDING_SCANNERS = [
  {
    type: 'sast',
    vulnerabilities_allowed: 0,
    severity_levels: ['critical', 'high'],
    vulnerability_states: ['new_needs_triage'],
    vulnerability_attributes: { false_positive: false },
  },
  {
    type: 'secret_detection',
    vulnerabilities_allowed: 0,
    severity_levels: ['critical', 'high'],
    vulnerability_states: ['new_needs_triage'],
  },
  {
    type: 'dependency_scanning',
    vulnerabilities_allowed: 0,
    vulnerability_attributes: {
      false_positive: false,
      fix_available: true,
      known_exploited: true,
      epss_score: { operator: 'greater_than', value: 0.1 },
      enrichment_data_unavailable: { action: 'block' },
    },
    is_malicious: true,
  },
];

const policyWithRules = (rules) => ({
  name: '',
  description: '',
  enabled: true,
  enforcement_type: 'warn',
  rules,
  actions: [
    { type: 'require_approval', approvals_required: 1 },
    { type: 'send_bot_message', enabled: true },
  ],
  approval_settings: {
    block_branch_modification: true,
    prevent_pushing_and_force_pushing: true,
    prevent_approval_by_author: true,
    prevent_approval_by_commit_author: true,
    remove_approvals_with_new_commit: true,
    prevent_editing_approval_rules: false,
    require_password_to_approve: false,
  },
  fallback_behavior: { fail: 'closed' },
});

describe('Merge request approval policy rule mode', () => {
  describe('rule type', () => {
    setupBeforeEach(() => mountCreatePage(PROJECT_PATH));

    it('writes the chosen rule type to the preview', async () => {
      await waitAndClick(findScanTypeToggle);
      await waitAndClick(() => findScanTypeOption('scan_finding'));

      await waitForAssertion(() => {
        expect(previewPolicy()).toEqual(
          policyWithRules([
            {
              type: 'scan_finding',
              scanners: SCAN_FINDING_SCANNERS,
              vulnerabilities_allowed: 0,
              severity_levels: [],
              vulnerability_states: [],
              branch_type: 'protected',
            },
          ]),
        );
      });
      expect(findDisabledSectionOverlay()).toBeNull();

      await waitAndClick(findScanTypeToggle);
      await waitAndClick(() => findScanTypeOption('any_merge_request'));

      await waitForAssertion(() => {
        expect(previewPolicy()).toEqual(
          policyWithRules([
            { type: 'any_merge_request', branch_type: 'protected', commits: 'any' },
          ]),
        );
      });
      expect(findDisabledSectionOverlay()).toBeNull();
      expect(settingsTitles()).toEqual([
        'Protected branch settings',
        'Merge request approval settings',
        'Project-wide settings',
      ]);
    });
  });

  describe.each([PROJECT_PATH, GROUP_PATH])('individual user approvers at %s', (fullPath) => {
    const user = USERS[fullPath];

    setupBeforeEach(() => mountWithApproverType({ fullPath, type: 'user', graphqlId: user.id }));

    it('writes the picked user and the required approvals to the action', async () => {
      await pickApprover({ row: 0, graphqlId: user.id });
      await waitAndSetValue(findApprovalsInput, '2');

      await waitForAssertion(() => {
        expect(previewPolicy().actions[0]).toEqual({
          type: 'require_approval',
          approvals_required: 2,
          user_approvers_ids: [getIdFromGraphQLId(user.id)],
        });
      });
    });
  });

  describe('group approvers at group level', () => {
    setupBeforeEach(() =>
      mountWithApproverType({ fullPath: GROUP_PATH, type: 'group', graphqlId: GROUP.id }),
    );

    it('writes the picked group to the action', async () => {
      await pickApprover({ row: 0, graphqlId: GROUP.id });

      await waitForAssertion(() => {
        expect(previewPolicy().actions[0]).toEqual({
          type: 'require_approval',
          approvals_required: 1,
          group_approvers_ids: [getIdFromGraphQLId(GROUP.id)],
        });
      });
    });
  });
});

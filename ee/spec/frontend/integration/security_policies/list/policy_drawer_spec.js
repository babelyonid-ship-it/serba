import {
  capturedRequests,
  lastRequestVariables,
  setQueryVariant,
  snapshotRequests,
} from '@gitlab/frontend-tests/integration';
import { screen } from '@testing-library/vue';
import projectAllPolicyTypes from 'test_fixtures/graphql/security_policies/integration/project_security_policies_all_policy_types.query.graphql.json';
import groupAllPolicyTypes from 'test_fixtures/graphql/security_policies/integration/group_security_policies_all_policy_types.query.graphql.json';
import projectApprovalDetails from 'test_fixtures/graphql/security_policies/integration/project_security_policy_details.query.graphql.json';
import groupApprovalDetails from 'test_fixtures/graphql/security_policies/integration/group_security_policy_details.query.graphql.json';
import projectPipelineExecutionDetails from 'test_fixtures/graphql/security_policies/integration/project_security_policy_details_pipeline_execution.query.graphql.json';
import groupPipelineExecutionDetails from 'test_fixtures/graphql/security_policies/integration/group_security_policy_details_pipeline_execution.query.graphql.json';
import { setFeatureFlags } from '../test_support/harness';
import { getText, waitForAssertion, waitForElement } from '../test_support/dom_helpers';
import projectSecurityPolicies from '../fixture_variants/project_security_policies';
import groupSecurityPolicies from '../fixture_variants/group_security_policies';
import projectSecurityPolicyDetails from '../fixture_variants/project_security_policy_details';
import groupSecurityPolicyDetails from '../fixture_variants/group_security_policy_details';
import { GROUP_PATH, PROJECT_PATH, findPolicyRows, mountPoliciesList } from '../test_setup';

// Names pinned by the `with one policy of each type` context of ee/spec/frontend/fixtures/security_policies_integration.rb.
const SCAN_EXECUTION = 'Run DAST in every pipeline';
const APPROVAL = 'critical vulnerability CS approvals';
const PIPELINE_EXECUTION = 'Inject compliance pipeline';
const PIPELINE_EXECUTION_SCHEDULE = 'Nightly compliance pipeline';
const VULNERABILITY_MANAGEMENT = 'Resolve no longer detected vulnerabilities';
const DEPENDENCY_FIREWALL = 'block copyleft licenses';

// The app's own grouping order, which the shared `updatedAt` leaves untouched.
const TYPE_LABELS_WITHOUT_DEPENDENCY_FIREWALL = [
  'Scan execution',
  'Merge request approval',
  'Pipeline execution',
  'Scheduled pipeline execution',
  'Vulnerability management',
];

const findDrawer = () => screen.queryByTestId('policyDrawer');
const findInDrawer = (selector) => findDrawer()?.querySelector(selector) ?? null;
const findDrawerTitle = () => findInDrawer('.gl-drawer-title');
const findDrawerType = () => findInDrawer('[data-testid="policy-type"] [data-testid="content"]');
const findDrawerSource = () => findInDrawer('[data-testid="policy-source"]');
const findDrawerSummary = () => findInDrawer('[data-testid="policy-summary"]');
const findEditButton = () => findInDrawer('[data-testid="edit-button"]');
const findCiFileLink = () => findInDrawer('[data-testid="policy-summary"] [data-testid="file"] a');

const cellTexts = (testId) =>
  findPolicyRows().map((row) => getText(row.querySelector(`[data-testid="${testId}"]`)));

const expectTypeColumnToShow = (labels) =>
  waitForAssertion(() => {
    expect(cellTexts('policy-type-cell')).toEqual(labels);
  });

// The approval row's name cell also holds the malware-blocking indicator text.
const findRowFor = (name) =>
  findPolicyRows().find((row) =>
    getText(row.querySelector('[data-testid="policy-name-cell"]')).startsWith(name),
  ) ?? null;

const openDrawerFor = async (name) => {
  const row = await waitForElement(() => findRowFor(name));
  row.click();

  await waitForAssertion(() => {
    expect(getText(findDrawerTitle())).toBe(name);
  });
};

const requestedTypesSince = (baseline, operation) =>
  (capturedRequests[operation] ?? [])
    .slice(baseline[operation] ?? 0)
    .map(({ variables }) => variables.type);

const policyNode = (fixture, name) =>
  fixture.data.namespace.securityPolicies.nodes.find((node) => node.name === name);

describe.each`
  fullPath        | namespace    | listVariants               | detailsVariants                 | detailsOperation                  | allPolicyTypes           | approvalDetails           | pipelineExecutionDetails
  ${PROJECT_PATH} | ${'project'} | ${projectSecurityPolicies} | ${projectSecurityPolicyDetails} | ${'projectSecurityPolicyDetails'} | ${projectAllPolicyTypes} | ${projectApprovalDetails} | ${projectPipelineExecutionDetails}
  ${GROUP_PATH}   | ${'group'}   | ${groupSecurityPolicies}   | ${groupSecurityPolicyDetails}   | ${'securityPolicyDetails'}        | ${groupAllPolicyTypes}   | ${groupApprovalDetails}   | ${groupPipelineExecutionDetails}
`(
  'Security policy drawer for a $namespace',
  ({
    fullPath,
    namespace,
    listVariants,
    detailsVariants,
    detailsOperation,
    allPolicyTypes,
    approvalDetails,
    pipelineExecutionDetails,
  }) => {
    beforeEach(() => {
      setQueryVariant(listVariants).allPolicyTypes();
    });

    describe('with dependencyFirewallAccess enabled', () => {
      beforeEach(() => {
        setFeatureFlags({ dependencyFirewallAccess: true });
      });

      it.each`
        name                           | typeLabel
        ${SCAN_EXECUTION}              | ${'Scan execution'}
        ${APPROVAL}                    | ${'Merge request approval'}
        ${PIPELINE_EXECUTION}          | ${'Pipeline execution'}
        ${PIPELINE_EXECUTION_SCHEDULE} | ${'Scheduled pipeline execution'}
        ${VULNERABILITY_MANAGEMENT}    | ${'Vulnerability management'}
        ${DEPENDENCY_FIREWALL}         | ${'Dependency firewall'}
      `(
        'opens the $typeLabel policy with its name, type and source',
        async ({ name, typeLabel }) => {
          mountPoliciesList({ fullPath });

          await openDrawerFor(name);

          expect(getText(findDrawerType())).toBe(typeLabel);
          expect(getText(findDrawerSource())).toBe(`This is a ${namespace}-level policy`);
        },
      );

      it('loads the approvers of an approval policy from the details query', async () => {
        const [{ users }] = policyNode(approvalDetails, APPROVAL).policyAttributes.actionApprovers;

        mountPoliciesList({ fullPath });

        await openDrawerFor(APPROVAL);

        await waitForAssertion(() => {
          expect(getText(findDrawerSummary())).toContain(users[0].name);
        });
        expect(getText(findDrawerSummary())).not.toContain('Loading approvers...');
        expect(lastRequestVariables(detailsOperation)).toEqual({
          fullPath,
          type: 'APPROVAL_POLICY',
          relationship: 'DIRECT',
        });
      });

      describe('with the pipeline execution details recording', () => {
        beforeEach(() => {
          setQueryVariant(detailsVariants).pipelineExecution();
        });

        it('links the CI file of a pipeline execution policy from the details query', async () => {
          const { policyBlobFilePath } = policyNode(
            pipelineExecutionDetails,
            PIPELINE_EXECUTION,
          ).policyAttributes;

          mountPoliciesList({ fullPath });

          await openDrawerFor(PIPELINE_EXECUTION);

          await waitForAssertion(() => {
            expect(findCiFileLink()?.getAttribute('href')).toBe(policyBlobFilePath);
          });
          expect(lastRequestVariables(detailsOperation)).toEqual({
            fullPath,
            type: 'PIPELINE_EXECUTION_POLICY',
            relationship: 'DIRECT',
          });
        });
      });

      it('requests details for a scheduled pipeline execution policy', async () => {
        mountPoliciesList({ fullPath });

        await openDrawerFor(PIPELINE_EXECUTION_SCHEDULE);

        await waitForAssertion(() => {
          expect(lastRequestVariables(detailsOperation)).toEqual({
            fullPath,
            type: 'PIPELINE_EXECUTION_SCHEDULE_POLICY',
            relationship: 'DIRECT',
          });
        });
      });

      it.each([SCAN_EXECUTION, VULNERABILITY_MANAGEMENT, DEPENDENCY_FIREWALL])(
        'requests no details for "%s"',
        async (name) => {
          mountPoliciesList({ fullPath });
          await waitForElement(() => findRowFor(name));
          const baseline = snapshotRequests();

          await openDrawerFor(name);

          expect(getText(findDrawerType())).not.toBe('');

          // A stray request is recorded asynchronously, so wait for a request that is
          // expected before asserting it was the only one.
          await openDrawerFor(APPROVAL);
          await waitForAssertion(() => {
            expect(requestedTypesSince(baseline, detailsOperation)).toContain('APPROVAL_POLICY');
          });
          expect(requestedTypesSince(baseline, detailsOperation)).toEqual(['APPROVAL_POLICY']);
        },
      );

      it("links the edit button to the policy's edit path from the list response", async () => {
        mountPoliciesList({ fullPath });

        await openDrawerFor(PIPELINE_EXECUTION);

        expect(findEditButton().getAttribute('href')).toBe(
          policyNode(allPolicyTypes, PIPELINE_EXECUTION).editPath,
        );
      });

      it('lists the dependency firewall policy with the other five', async () => {
        mountPoliciesList({ fullPath });

        await expectTypeColumnToShow([
          ...TYPE_LABELS_WITHOUT_DEPENDENCY_FIREWALL,
          'Dependency firewall',
        ]);
      });
    });

    describe('with dependencyFirewallAccess disabled', () => {
      beforeEach(() => {
        setFeatureFlags({ dependencyFirewallAccess: false });
      });

      it('leaves the dependency firewall policy out of the list', async () => {
        mountPoliciesList({ fullPath });

        await expectTypeColumnToShow(TYPE_LABELS_WITHOUT_DEPENDENCY_FIREWALL);
        expect(findRowFor(DEPENDENCY_FIREWALL)).toBe(null);
      });
    });
  },
);

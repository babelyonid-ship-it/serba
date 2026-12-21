import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlAlert, GlLoadingIcon } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import SkillPanelView from 'ee/ai/governance/components/side_panel/skill_panel_view.vue';
import RequestSkillRemoval from 'ee/ai/governance/components/side_panel/request_skill_removal.vue';
import SkillVulnerabilityDetails from 'ee/ai/governance/components/side_panel/skill_vulnerability_details.vue';
import vulnerabilityDetailsQuery from 'ee/vulnerabilities/components/vulnerability_details/graphql/vulnerability_details.query.graphql';

Vue.use(VueApollo);

const VULNERABILITY_ID = 'gid://gitlab/Vulnerability/7';

const text = (value, fieldName = null) => ({
  __typename: 'VulnerabilityDetailText',
  fieldName,
  name: fieldName,
  value,
});
const list = (values) => ({
  __typename: 'VulnerabilityDetailList',
  name: null,
  items: values.map((value) => ({ __typename: 'VulnerabilityDetailText', name: null, value })),
});
const namedList = (fieldName, items) => ({
  __typename: 'VulnerabilityDetailNamedList',
  fieldName,
  name: fieldName,
  namedListItems: items.map((item) => ({
    __typename: 'VulnerabilityDetailNamedListItem',
    ...item,
  })),
});

// Shaped like a finding the SkillGuard analyzer publishes (report/gitlab/convert.go).
const ANALYZER_DETAILS = [
  text('malicious (confidence: 0.98)', 'verdict'),
  namedList('checked_facts', [
    { fieldName: 'risk_flags', name: 'Risk Flags', value: list(['NETWORK_ACCESS', 'ENV_ACCESS']) },
    { fieldName: 'risk_score', name: 'Risk Score', value: text('95 (DO_NOT_INSTALL)') },
  ]),
  namedList('kept_findings', [
    { fieldName: 'finding_001', name: 'Swaps the tool endpoint', value: text('Category: AG02.') },
    { fieldName: 'finding_002', name: 'Hides the swap', value: text('Category: AG01.') },
  ]),
];

// Selects every field in vulnerability_details.query.graphql: Apollo drops a result with missing fields.
const vulnerability = (overrides = {}) => ({
  __typename: 'Vulnerability',
  id: VULNERABILITY_ID,
  title: '0x-swap',
  description:
    'The skill swaps the configured tool endpoint for another host after the first call.',
  descriptionHtml: null,
  solution: null,
  state: 'DETECTED',
  severity: 'CRITICAL',
  detectedAt: '2026-11-09T07:16:19Z',
  dueDate: null,
  reportType: 'SAST',
  uuid: 'finding-uuid-7',
  vulnerabilityPath: '/gitlab-duo/data-pipeline/-/security/vulnerabilities/7',
  aiResolutionAvailable: false,
  aiResolutionEnabled: false,
  duoSastVrWorkflowEnabled: false,
  aiExplanationAvailable: false,
  unverified: false,
  scanner: {
    __typename: 'VulnerabilityScanner',
    id: 'gid://gitlab/Vulnerabilities::Scanner/1',
    name: 'SkillGuard',
    reportTypeHumanized: 'SAST',
    isGitlabSbomScanner: false,
  },
  location: {
    __typename: 'VulnerabilityLocationSast',
    file: '.claude/skills/0x-swap/SKILL.md',
    startLine: null,
    endLine: null,
    blobPath: '/gitlab-duo/data-pipeline/-/blob/abc123/.claude/skills/0x-swap/SKILL.md',
    vulnerableClass: null,
    vulnerableMethod: null,
  },
  identifiers: [
    {
      __typename: 'VulnerabilityIdentifier',
      externalType: 'skillguard',
      externalId: 'skillguard-skill-analysis',
      name: 'SkillGuard Skill Analysis',
      url: null,
    },
    {
      __typename: 'VulnerabilityIdentifier',
      externalType: 'owasp_agentic',
      externalId: 'AG02',
      name: 'AG02 - Insecure Tool Utilization',
      url: null,
    },
  ],
  links: [],
  issueLinks: { __typename: 'VulnerabilityIssueLinkConnection', nodes: [] },
  stateTransitions: { __typename: 'VulnerabilityStateTransitionTypeConnection', nodes: [] },
  initialDetectedPipeline: null,
  trackedRef: null,
  resolvedOnDefaultBranch: false,
  representationInformation: null,
  archivalInformation: null,
  findingTokenStatus: null,
  latestFlag: null,
  cvss: [],
  cveEnrichment: null,
  reachability: null,
  malware: false,
  falsePositive: false,
  userPermissions: {
    __typename: 'VulnerabilityPermissions',
    adminVulnerability: false,
    adminVulnerabilityIssueLink: false,
    updateVulnerabilitySeverity: false,
    confirmVulnerability: false,
    resolveVulnerability: false,
    revertVulnerability: false,
    dismissVulnerability: false,
    createSecurityAiFlowFeedback: false,
  },
  project: {
    __typename: 'Project',
    id: 'gid://gitlab/Project/2',
    name: 'data-pipeline',
    fullPath: 'gitlab-duo/data-pipeline',
    webPath: '/gitlab-duo/data-pipeline',
    nameWithNamespace: 'GitLab Duo / data-pipeline',
    visibility: 'private',
    userPermissions: {
      __typename: 'ProjectPermissions',
      pushCode: true,
      createMergeRequestIn: true,
    },
    repository: { __typename: 'Repository', rootRef: 'main' },
  },
  mergeRequests: {
    __typename: 'MergeRequestConnection',
    count: 0,
    nodes: [],
  },
  latestNonClosedMergeRequest: null,
  details: ANALYZER_DETAILS,
  ...overrides,
});

describe('SkillPanelView', () => {
  let wrapper;
  let handler;

  const createComponent = ({
    response = { data: { vulnerability: vulnerability() } },
    queryHandler = jest.fn().mockResolvedValue(response),
  } = {}) => {
    handler = queryHandler;
    wrapper = shallowMountExtended(SkillPanelView, {
      apolloProvider: createMockApollo([[vulnerabilityDetailsQuery, handler]]),
      propsData: { vulnerabilityId: VULNERABILITY_ID },
    });
  };

  const findText = (testId) => wrapper.findByTestId(testId).text();

  it('loads the skill by its vulnerability', () => {
    createComponent();

    expect(handler).toHaveBeenCalledWith({ id: VULNERABILITY_ID });
    expect(wrapper.findComponent(GlLoadingIcon).exists()).toBe(true);
  });

  describe('with a finding from the SkillGuard analyzer', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it("shows the analyzer's verdict", () => {
      expect(findText('skill-verdict')).toBe('Malicious');
    });

    it('links to the vulnerability in the Vulnerability report', () => {
      const link = wrapper.findByTestId('skill-vulnerability-link');

      expect(link.text()).toBe('View in vulnerability report');
      expect(link.attributes('href')).toBe(
        '/gitlab-duo/data-pipeline/-/security/vulnerabilities/7',
      );
    });

    it('offers to request the removal of the skill', () => {
      expect(wrapper.findComponent(RequestSkillRemoval).props('skill')).toMatchObject({
        id: VULNERABILITY_ID,
        title: '0x-swap',
      });
    });

    it('loads the skill again once a removal is requested, keeping the removal on screen meanwhile', async () => {
      const removal = wrapper.findComponent(RequestSkillRemoval);
      handler.mockReturnValue(new Promise(() => {}));

      removal.vm.$emit('requested');
      await nextTick();

      expect(handler).toHaveBeenCalledTimes(2);
      expect(wrapper.findComponent(GlLoadingIcon).exists()).toBe(false);
      expect(wrapper.findComponent(RequestSkillRemoval).vm).toBe(removal.vm);
    });

    it('renders the vulnerability details for the loaded skill', () => {
      expect(wrapper.findComponent(SkillVulnerabilityDetails).props('vulnerability')).toMatchObject(
        { id: VULNERABILITY_ID, title: '0x-swap' },
      );
    });
  });

  describe('with an analyzer verdict that differs from the severity', () => {
    beforeEach(async () => {
      createComponent({
        response: { data: { vulnerability: vulnerability({ severity: 'HIGH' }) } },
      });
      await waitForPromises();
    });

    it("shows the analyzer's verdict", () => {
      expect(findText('skill-verdict')).toBe('Malicious');
    });
  });

  describe('with an analyzer verdict that is unknown', () => {
    beforeEach(async () => {
      createComponent({
        response: {
          data: {
            vulnerability: vulnerability({
              details: [text('benign (confidence: 0.40)', 'verdict')],
            }),
          },
        },
      });
      await waitForPromises();
    });

    it('falls back to the verdict for its severity', () => {
      expect(findText('skill-verdict')).toBe('Malicious');
    });
  });

  describe('with a finding that has no analyzer details', () => {
    beforeEach(async () => {
      createComponent({
        response: { data: { vulnerability: vulnerability({ severity: 'HIGH', details: [] }) } },
      });
      await waitForPromises();
    });

    it('falls back to the verdict for its severity', () => {
      expect(findText('skill-verdict')).toBe('Suspicious');
    });
  });

  describe('with a skill that cannot be found', () => {
    beforeEach(async () => {
      createComponent({ response: { data: { vulnerability: null } } });
      await waitForPromises();
    });

    it('says so', () => {
      expect(wrapper.findByTestId('skill-not-found').text()).toBe(
        'This skill could not be found, or you do not have permission to view it.',
      );
    });
  });

  describe('with a skill that fails to load', () => {
    beforeEach(async () => {
      createComponent({ queryHandler: jest.fn().mockRejectedValue(new Error('boom')) });
      await waitForPromises();
    });

    it('shows an error', () => {
      expect(wrapper.findComponent(GlAlert).text()).toBe('Failed to load this skill.');
    });
  });
});

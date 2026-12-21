import { waitFor, screen, within } from '@testing-library/vue';
import { lastRequestVariables, snapshotRequests } from 'ee_jest/integration/core/operation_helpers';
import {
  chooseFilteredSearchSuggestion,
  findFilteredSearchSuggestion,
  getText,
  requestVariablesSince,
  setInputValue,
  waitAndClick,
  waitForApolloRequestsToSettle,
  waitForElement,
} from 'ee_jest/integration/helpers/test_helpers';
import {
  activateVariant,
  setFeatureFlags,
  setQueryVariant,
} from 'ee_jest/integration/helpers/setup_utils';
import { agentFlowVariants } from 'ee_jest/integration/session_details/handlers';
import { AGENT_PLATFORM_SIDE_PANEL_PAGE } from 'ee/ai/duo_agents_platform/constants';
import {
  buildChatConfiguration,
  findChatToggle,
  findSessionsToggle,
  mountAISidebar,
  setupDuoChatTest,
  teardownDuoChatTest,
} from './test_support/test_setup';
import {
  getSessionProjects,
  getUserAgentFlowInbox,
  installDuoAIPanelHandlers,
  sessionsMergeRequestVariants,
} from './test_support/api_handlers';
// Imported here rather than from `api_handlers.js` so a stale fixture takes down this
// spec alone, not every suite that loads the Duo panel handlers.
import userAgentFlowInboxVariants from './fixture_variants/get_user_agent_flow_inbox';

const findAgentSessionInbox = () => screen.queryByTestId('agent-session-inbox');
const findFilteredSearch = () => screen.queryByTestId('agent-sessions-search-container');
const findFilteredSearchInput = () => screen.queryByTestId('filtered-search-term-input');
const findActiveFilteredSearchInput = () =>
  screen.queryByTestId('filtered-search-token-segment-input');
const findSelectedProjectTagline = () => screen.queryByTestId('project-tagline');
const findBackButton = () => screen.queryByTestId('content-container-back-button');
const findScopeHint = () => screen.queryByTestId('scope-hint');

// `GlTab` keeps every pane mounted and hides the inactive ones, so an unscoped
// document-wide query would find rows on a tab the user cannot see. Going through
// the accessibility tree scopes each finder to the pane that is actually showing.
const inVisibleTabPanel = (testId) =>
  screen.queryAllByRole('tabpanel')[0]?.querySelector(`[data-testid="${testId}"]`) ?? null;

const findNeedsDecisionFlowList = () => inVisibleTabPanel('needs-decision-flow-list');
const findAllFlowList = () => inVisibleTabPanel('all-flow-list');
const findDecisionEmptyState = () => inVisibleTabPanel('needs-decision-empty-state');
// The All tab supplies no `empty-state` slot, so it keeps rendering `all-flow-list` and
// lets that component show the shared copy. Only the decision tab gets its own div.
const allTabRows = () => findAllFlowList()?.querySelectorAll('li') ?? [];

const { needsDecisionThreads, allThreads } = getUserAgentFlowInbox;
describe('AgentSessionInbox integration', () => {
  beforeEach(() => {
    setupDuoChatTest();
    installDuoAIPanelHandlers();
    setFeatureFlags({ sessionsPanelMergeRequestFilter: true });
  });

  afterEach(() => {
    teardownDuoChatTest();
  });

  const openSessions = async () => {
    mountAISidebar({
      chatConfiguration: buildChatConfiguration(),
      namespace: AGENT_PLATFORM_SIDE_PANEL_PAGE,
    });

    await waitForElement(findChatToggle);
    findChatToggle().click();
    const sessionsToggle = await waitForElement(findSessionsToggle);
    sessionsToggle.click();
  };

  const navigateToInbox = async () => {
    await openSessions();

    await waitFor(() => {
      expect(findAgentSessionInbox()).not.toBeNull();
    });
  };

  // Matched loosely so the tab-count badge landing on these titles later does not break them.
  const findAllTab = () => screen.getByRole('tab', { name: /^All/ });
  const switchToAllTab = () => findAllTab().click();
  const findDecisionTab = () => screen.getByRole('tab', { name: /^Needs a decision/ });
  const switchToDecisionTab = () => findDecisionTab().click();

  it('renders the inbox with its tabs', async () => {
    await navigateToInbox();

    expect(findDecisionTab()).toBeVisible();
    expect(findAllTab()).toBeVisible();
  });

  it('opens on the All tab', async () => {
    await navigateToInbox();

    await waitFor(() => {
      expect(findAllFlowList()).not.toBeNull();
    });

    expect(findAllTab().getAttribute('aria-selected')).toBe('true');
    expect(findNeedsDecisionFlowList()).toBeNull();
  });

  it('lists the needsDecision alias rows after switching to the Needs a decision tab', async () => {
    await navigateToInbox();

    // The list only mounts once the query resolves with at least one row, so waiting
    // for it is also the signal that the loading gate cleared.
    await waitFor(() => {
      expect(findAllFlowList()).not.toBeNull();
    });

    switchToDecisionTab();

    await waitFor(() => {
      const list = findNeedsDecisionFlowList();
      expect(list).not.toBeNull();
      expect(list.querySelectorAll('li')).toHaveLength(needsDecisionThreads().length);
    });
  });

  it('lists the all alias rows on the tab it opens on', async () => {
    await navigateToInbox();

    await waitFor(() => {
      const list = findAllFlowList();
      expect(list).not.toBeNull();
      expect(list.querySelectorAll('li')).toHaveLength(allThreads().length);
    });
  });

  // The two aliases are 20 rows each but not the same 20, because the running sessions
  // sort ahead of every awaiting one. Discriminating on status rather than on the row
  // title, because `title` falls back to the workflow definition and so is identical on
  // every seeded row.
  it('gives each tab its own alias rather than one shared list', async () => {
    await navigateToInbox();

    await waitFor(() => {
      expect(findAllFlowList()).not.toBeNull();
    });
    const allRows = findAllFlowList().textContent;

    switchToDecisionTab();
    await waitFor(() => {
      expect(findNeedsDecisionFlowList()).not.toBeNull();
    });
    const decisionRows = findNeedsDecisionFlowList().textContent;
    // Switching tabs takes the All pane out of the accessibility tree, so this also
    // pins the finders to the visible pane rather than to every mounted one.
    expect(findAllFlowList()).toBeNull();

    // `running` is not an awaiting-input status, so it can only reach the screen from
    // the `all` alias. Both halves are asserted: present on one tab, absent on the other.
    const runningOnlyInAll =
      allThreads().some(({ humanStatus }) => humanStatus === 'running') &&
      !needsDecisionThreads().some(({ humanStatus }) => humanStatus === 'running');
    expect(runningOnlyInAll).toBe(true);

    expect(allRows).toContain('Running');
    expect(decisionRows).not.toContain('Running');
  });

  describe('empty states', () => {
    describe('when nothing needs a decision', () => {
      beforeEach(async () => {
        setQueryVariant(userAgentFlowInboxVariants).decisionEmpty();

        await navigateToInbox();

        switchToDecisionTab();

        await waitFor(() => {
          expect(findDecisionEmptyState()).not.toBeNull();
        });
      });

      it('shows the decision tab its own empty state while the All tab still has rows', async () => {
        // The decision tab does not delegate to the shared list empty state, whose copy
        // reads as a search result and is wrong for a fixed-meaning tab.
        expect(findDecisionEmptyState().textContent).toContain('Nothing needs you right now');
        expect(findNeedsDecisionFlowList()).toBeNull();

        // `all` is untouched by this variant, so the other tab must still list rows.
        switchToAllTab();
        await waitFor(() => {
          expect(findAllFlowList()).not.toBeNull();
        });
        expect(allTabRows().length).toBeGreaterThan(0);
      });

      it('offers a button that moves the user to the All tab', async () => {
        screen.getByRole('button', { name: /View all sessions/ }).click();

        await waitFor(() => {
          expect(screen.getByRole('tab', { name: /^All/ }).getAttribute('aria-selected')).toBe(
            'true',
          );
        });
      });
    });

    describe('when neither alias returns a row', () => {
      beforeEach(async () => {
        setQueryVariant(userAgentFlowInboxVariants).bothEmpty();

        await navigateToInbox();

        await waitFor(() => {
          expect(findAllFlowList()).not.toBeNull();
        });
      });

      it('shows the All tab the shared empty copy', () => {
        expect(findAllFlowList().textContent).toContain('No agent sessions yet');
        expect(allTabRows()).toHaveLength(0);
      });
    });
  });

  it('counts the needsDecision alias on the tab heading', async () => {
    await navigateToInbox();

    // The needsDecision alias returns a full page with a further page, so the badge reads
    // the overflow form: the connection has no count field, so it counts loaded edges, not a total.
    const needsDecisionBadge = await screen.findByTestId('needs-decision-tab-badge');

    expect(needsDecisionBadge.textContent.trim()).toBe(`${needsDecisionThreads().length}+`);
  });

  describe('CLI sessions', () => {
    const RUN_TITLE = 'Headless duo run waiting for input';
    const CLI_TITLE = 'CLI session started from the terminal';

    beforeEach(() => {
      setQueryVariant(userAgentFlowInboxVariants).withCliSession();
    });

    it('lists every CLI session on "All", and only the headless run on "Needs a decision"', async () => {
      await navigateToInbox();

      await waitFor(() => {
        expect(findAllFlowList()).not.toBeNull();
      });
      const allText = findAllFlowList().textContent;

      switchToDecisionTab();

      await waitFor(() => {
        expect(findNeedsDecisionFlowList()).not.toBeNull();
      });
      const decisionText = findNeedsDecisionFlowList().textContent;

      expect(allText).toContain(RUN_TITLE);
      expect(allText).toContain(CLI_TITLE);
      expect(decisionText).toContain(RUN_TITLE);
      expect(decisionText).not.toContain(CLI_TITLE);
    });

    it('badges `Needs a decision` with the overflow count while more pages remain', async () => {
      await navigateToInbox();

      const badge = await screen.findByTestId('needs-decision-tab-badge');

      expect(badge.textContent.trim()).toBe('20+');
    });
  });

  describe('IDE sessions', () => {
    const IDE_TITLE = 'IDE session started from the editor';

    beforeEach(() => {
      setQueryVariant(userAgentFlowInboxVariants).withIdeSession();
    });

    it('lists the IDE session on "All" as a read-only IDE row, and leaves it off "Needs a decision"', async () => {
      await navigateToInbox();

      await waitFor(() => {
        expect(findAllFlowList()).not.toBeNull();
      });
      const allText = findAllFlowList().textContent;
      const ideLabel = within(findAllFlowList()).queryByText('IDE');

      expect(allText).toContain(IDE_TITLE);
      expect(ideLabel).not.toBeNull();
      expect(allText).toContain('Read-only on the web');
      expect(
        lastRequestVariables('getUserAgentFlowInbox').needsDecisionExcludeSourceTypes,
      ).toContain('IDE_EXTENSION');
    });
  });

  const openFilterSuggestions = async () => {
    const idleInput = await waitForElement(findFilteredSearchInput);
    idleInput.focus();
    idleInput.click();
    await waitForElement(findActiveFilteredSearchInput);
  };

  const filterByProject = async (project) => {
    await openFilterSuggestions();

    await chooseFilteredSearchSuggestion('Project');
    await chooseFilteredSearchSuggestion(project.nameWithNamespace);
    await waitAndClick(() => screen.queryByTestId('search-button'));

    await waitForElement(findSelectedProjectTagline);
  };

  describe('when the merge request filter is chosen without a project', () => {
    const findRequiresProject = () => screen.queryByTestId('merge-request-requires-project');

    beforeEach(async () => {
      await navigateToInbox();
      await openFilterSuggestions();
      await chooseFilteredSearchSuggestion('Merge request');
      await waitForElement(findRequiresProject);
    });

    it('explains that a project is needed', () => {
      expect(getText(findRequiresProject())).toBe('Select a project to filter by merge request.');
    });

    describe('and the user searches anyway', () => {
      let baselineRequests;

      beforeEach(async () => {
        baselineRequests = snapshotRequests();
        setInputValue(await waitForElement(findActiveFilteredSearchInput), '!1');
        await waitAndClick(() => screen.queryByTestId('search-button'));
        await waitForElement(findScopeHint);
        await waitForApolloRequestsToSettle();
      });

      it('repeats the explanation under the search bar', () => {
        expect(getText(findScopeHint())).toBe('Select a project to filter by merge request.');
      });

      it('does not filter by the merge request', () => {
        expect(requestVariablesSince(baselineRequests, 'getUserAgentFlowInbox')).not.toContainEqual(
          expect.objectContaining({ mergeRequestIid: expect.anything() }),
        );
      });
    });
  });

  describe('when a project filter is selected', () => {
    let project;

    beforeEach(async () => {
      [project] = getSessionProjects.projects();

      await navigateToInbox();
      await filterByProject(project);
    });

    it('names the selected project and links to it', () => {
      const link = within(findSelectedProjectTagline()).getByRole('link');

      expect(getText(findSelectedProjectTagline())).toContain('Showing sessions in');
      expect(getText(link).replace(/\u200e/g, '')).toBe(project.nameWithNamespace);
      expect(link.getAttribute('href')).toBe(project.webPath);
    });

    it('filters the inbox by the selected project', async () => {
      await waitFor(() => {
        expect(lastRequestVariables('getUserAgentFlowInbox').projectId).toBe(project.id);
      });
    });

    describe('and a merge request is chosen from the list', () => {
      beforeEach(async () => {
        await openFilterSuggestions();
        await chooseFilteredSearchSuggestion('Merge request');
        await chooseFilteredSearchSuggestion('!7 Add a README');
        await waitAndClick(() => screen.queryByTestId('search-button'));
      });

      it('filters the inbox by the merge request in that project', async () => {
        await waitFor(() => {
          expect(lastRequestVariables('getUserAgentFlowInbox')).toMatchObject({
            projectId: project.id,
            mergeRequestIid: '7',
          });
        });
      });
    });

    describe.each(['!', '#'])('and a merge request reference with "%s" is searched', (prefix) => {
      beforeEach(async () => {
        await openFilterSuggestions();
        await chooseFilteredSearchSuggestion('Merge request');
        setInputValue(await waitForElement(findActiveFilteredSearchInput), `${prefix}7`);
        await waitAndClick(() => screen.queryByTestId('search-button'));
      });

      it('filters the inbox by the merge request in that project', async () => {
        await waitFor(() => {
          expect(lastRequestVariables('getUserAgentFlowInbox')).toMatchObject({
            projectId: project.id,
            mergeRequestIid: '7',
          });
        });
      });
    });

    describe('and a merge request that does not exist is searched', () => {
      beforeEach(async () => {
        setQueryVariant(sessionsMergeRequestVariants).missing();
        await openFilterSuggestions();
        await chooseFilteredSearchSuggestion('Merge request');
        setInputValue(await waitForElement(findActiveFilteredSearchInput), '!8');
        await waitAndClick(() => screen.queryByTestId('search-button'));
        await waitForElement(findScopeHint);
      });

      it('says the merge request cannot be found', () => {
        expect(getText(findScopeHint())).toBe("Merge request !8 can't be found in this project.");
      });

      it('looks the merge request up in the selected project', () => {
        expect(lastRequestVariables('getSessionsMergeRequest')).toEqual({
          projectPath: project.fullPath,
          iid: '8',
        });
      });
    });

    describe('and a merge request value that is not a number is searched', () => {
      let baselineRequests;

      beforeEach(async () => {
        baselineRequests = snapshotRequests();
        await openFilterSuggestions();
        await chooseFilteredSearchSuggestion('Merge request');
        setInputValue(await waitForElement(findActiveFilteredSearchInput), 'xyz');
        await waitAndClick(() => screen.queryByTestId('search-button'));
        await waitForElement(findScopeHint);
        await waitForApolloRequestsToSettle();
      });

      it('asks for a number', () => {
        expect(getText(findScopeHint())).toBe('Enter a number for a merge request, like 123.');
      });

      it('lists no sessions', () => {
        expect(allTabRows()).toHaveLength(0);
      });

      it('does not filter by the merge request', () => {
        expect(requestVariablesSince(baselineRequests, 'getUserAgentFlowInbox')).not.toContainEqual(
          expect.objectContaining({ mergeRequestIid: expect.anything() }),
        );
      });
    });
  });

  describe('when a project and merge request are chosen before searching', () => {
    let project;

    beforeEach(async () => {
      [project] = getSessionProjects.projects();

      await navigateToInbox();
      await openFilterSuggestions();

      await chooseFilteredSearchSuggestion('Project');
      await chooseFilteredSearchSuggestion(project.nameWithNamespace);
      await chooseFilteredSearchSuggestion('Merge request');
      await chooseFilteredSearchSuggestion('!7 Add a README');
      await waitAndClick(() => screen.queryByTestId('search-button'));
    });

    it('filters the inbox by the merge request in that project', async () => {
      await waitFor(() => {
        expect(lastRequestVariables('getUserAgentFlowInbox')).toMatchObject({
          projectId: project.id,
          mergeRequestIid: '7',
        });
      });
    });
  });

  describe('with the panel merge request filter disabled', () => {
    beforeEach(async () => {
      setFeatureFlags({ sessionsPanelMergeRequestFilter: false });

      await navigateToInbox();
      await openFilterSuggestions();
      await waitForElement(() => findFilteredSearchSuggestion('Project'));
    });

    it('does not offer the merge request filter', () => {
      expect(findFilteredSearchSuggestion('Merge request')).toBeNull();
    });
  });

  it('renders the AgentFlowFilteredSearch bar, proving the import resolves', async () => {
    await navigateToInbox();

    // The testid sits on <filtered-search-bar>, which AgentFlowFilteredSearch gates on
    // `hasInitialWorkflows`. So this also proves the inbox flipped that flag from the
    // `all` alias's edges, not just that the module graph resolved.
    await waitFor(() => {
      expect(findFilteredSearch()).not.toBeNull();
    });
  });

  describe('when the user returns to the list from a session', () => {
    const openFirstSessionOf = async (findList) => {
      const list = await waitForElement(findList);
      within(list).queryAllByTestId('item-title')[0].closest('a').click();

      await waitFor(() => {
        expect(findAgentSessionInbox()).toBeNull();
      });
    };

    const goBackToInbox = async () => {
      await waitAndClick(findBackButton);

      await waitFor(() => {
        expect(findAgentSessionInbox()).not.toBeNull();
      });
    };

    beforeEach(() => {
      activateVariant(agentFlowVariants.query, 'BASE');
    });

    describe('when on the `Needs a decision` tab', () => {
      beforeEach(async () => {
        await navigateToInbox();
        switchToDecisionTab();
        await openFirstSessionOf(findNeedsDecisionFlowList);
        await goBackToInbox();
        await waitForElement(findNeedsDecisionFlowList);
      });

      it('keeps the active tab', () => {
        expect(findDecisionTab().getAttribute('aria-selected')).toBe('true');
        expect(findAllTab().getAttribute('aria-selected')).toBe('false');
      });
    });

    describe('with a project filter', () => {
      let project;

      beforeEach(async () => {
        [project] = getSessionProjects.projects();
        await navigateToInbox();
        await filterByProject(project);
        await openFirstSessionOf(findAllFlowList);
        await goBackToInbox();
        await waitForElement(findSelectedProjectTagline);
      });

      it('keeps the project filter in the search bar', () => {
        expect(getText(findSelectedProjectTagline()).replace(/\u200e/g, '')).toContain(
          project.nameWithNamespace,
        );
      });
    });
  });
});
